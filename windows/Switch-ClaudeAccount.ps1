# Claude Account Switcher for Windows
# https://github.com/rahulchauhandesign/claude-account-switcher
#
# Switches the Claude desktop app (and Claude Code's login) between any number of accounts.
# Each account keeps its own copy of the app's data folder, so chats, settings and the
# sign-in stay separate. Nothing leaves your computer: it only renames local folders/files.
#
#   Active account : %APPDATA%\Claude
#   Saved accounts : %APPDATA%\Claude.acct-<name>
#   Claude Code    : ~\.claude\.credentials.json  (+ the "oauthAccount" entry in ~\.claude.json)
#
# Usage:
#   Switch-ClaudeAccount.ps1                  # window with your accounts (one click to switch)
#   Switch-ClaudeAccount.ps1 -To work         # switch straight to "work" (creates it if new)
#   Switch-ClaudeAccount.ps1 -List            # show accounts
#   Switch-ClaudeAccount.ps1 -To work -DryRun # show what would happen

param(
    [string]$To,
    [switch]$List,
    [switch]$DryRun,
    [switch]$Console,
    [switch]$Yes,
    # For testing only: leave the Claude app alone (no closing / reopening).
    [switch]$NoAppControl
)

$ErrorActionPreference = 'Stop'
$Title = 'Claude Account Switcher'

# --- Paths ------------------------------------------------------------------
# CAS_APPDATA / CAS_HOME exist only so the script can be tested in a sandbox folder.
$appData  = if ($env:CAS_APPDATA) { $env:CAS_APPDATA } else { $env:APPDATA }
$homeDir  = if ($env:CAS_HOME)    { $env:CAS_HOME }    else { $env:USERPROFILE }

$activeDir = Join-Path $appData 'Claude'
if (-not $env:CAS_APPDATA -and -not (Test-Path $activeDir)) {
    # Microsoft Store installs can keep the data in the package's private folder instead.
    $pkgDir = Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Packages') -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'LocalCache\Roaming\Claude' } |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($pkgDir) { $activeDir = $pkgDir }
}
$dataParent = Split-Path $activeDir -Parent
$marker     = Join-Path $activeDir '.account-profile.txt'
$credDir    = Join-Path $homeDir '.claude'
$activeCred = Join-Path $credDir '.credentials.json'
$ccConfig   = Join-Path $homeDir '.claude.json'

function Get-SavedDir([string]$n)   { Join-Path $dataParent "Claude.acct-$n" }
function Get-SavedCred([string]$n)  { Join-Path $credDir ".credentials.acct-$n.json" }
function Get-SavedOauth([string]$n) { Join-Path $credDir ".oauthAccount.acct-$n.json" }
function Test-ValidName([string]$n) { $n -match '^[A-Za-z0-9_-]{1,40}$' }

function Get-ActiveName {
    if (Test-Path $marker) { return (Get-Content $marker -Raw).Trim() }
    return $null
}
function Set-ActiveName([string]$n) { [IO.File]::WriteAllText($marker, $n, [Text.Encoding]::ASCII) }

function Get-SavedNames {
    @(Get-ChildItem $dataParent -Directory -Filter 'Claude.acct-*' -ErrorAction SilentlyContinue |
        ForEach-Object { $_.Name.Substring('Claude.acct-'.Length) } | Sort-Object)
}

# --- Claude Code's "oauthAccount" entry in ~\.claude.json ----------------------
# Found with a small scanner instead of ConvertFrom-Json, so the rest of the file is
# left byte-for-byte as it was.
$utf8 = New-Object Text.UTF8Encoding($false)

function Get-JsonObjectSpan([string]$text, [string]$key) {
    $m = [regex]::Match($text, '"' + [regex]::Escape($key) + '"\s*:\s*')
    if (-not $m.Success) { return $null }
    $start = $m.Index + $m.Length
    if ($start -ge $text.Length -or $text[$start] -ne '{') { return $null }
    $depth = 0; $inStr = $false; $esc = $false
    for ($i = $start; $i -lt $text.Length; $i++) {
        $c = $text[$i]
        if ($inStr) {
            if ($esc) { $esc = $false } elseif ($c -eq '\') { $esc = $true } elseif ($c -eq '"') { $inStr = $false }
            continue
        }
        if ($c -eq '"') { $inStr = $true }
        elseif ($c -eq '{') { $depth++ }
        elseif ($c -eq '}') { $depth--; if ($depth -eq 0) { return @{ Start = $start; Length = $i - $start + 1 } } }
    }
    return $null
}

function Save-OauthAccount([string]$n) {
    if (-not (Test-Path $ccConfig)) { return }
    $t = [IO.File]::ReadAllText($ccConfig, $utf8)
    $span = Get-JsonObjectSpan $t 'oauthAccount'
    if ($span) { [IO.File]::WriteAllText((Get-SavedOauth $n), $t.Substring($span.Start, $span.Length), $utf8) }
}

function Restore-OauthAccount([string]$n) {
    $f = Get-SavedOauth $n
    if (-not (Test-Path $f) -or -not (Test-Path $ccConfig)) { return }
    $frag = [IO.File]::ReadAllText($f, $utf8)
    $t = [IO.File]::ReadAllText($ccConfig, $utf8)
    $span = Get-JsonObjectSpan $t 'oauthAccount'
    if ($span) {
        $new = $t.Substring(0, $span.Start) + $frag + $t.Substring($span.Start + $span.Length)
        [IO.File]::WriteAllText($ccConfig, $new, $utf8)
    }
    Remove-Item -LiteralPath $f -Force
}

# --- The Claude app ------------------------------------------------------------
function Test-AppProcess($p) {
    $path = $p.Path
    if (-not $path) { return $false }
    return ($path -like '*\WindowsApps\Claude_*' -or
            $path -like (Join-Path $env:LOCALAPPDATA 'AnthropicClaude\*') -or
            $path -like "$activeDir\*")   # Claude Code that the desktop app runs
}
function Get-AppProcesses   { @(Get-Process -Name 'claude' -ErrorAction SilentlyContinue | Where-Object { Test-AppProcess $_ }) }
function Get-OtherClaudeCode { @(Get-Process -Name 'claude' -ErrorAction SilentlyContinue | Where-Object { -not (Test-AppProcess $_) }) }

function Close-ClaudeApp {
    if ($NoAppControl) { return }
    $procs = Get-AppProcesses
    if (-not $procs) { return }
    $procs | ForEach-Object { try { [void]$_.CloseMainWindow() } catch {} }
    for ($i = 0; $i -lt 16 -and (Get-AppProcesses); $i++) { Start-Sleep -Milliseconds 500 }
    Get-AppProcesses | Stop-Process -Force -ErrorAction SilentlyContinue
    for ($i = 0; $i -lt 30 -and (Get-AppProcesses); $i++) { Start-Sleep -Milliseconds 500 }
}

function Open-ClaudeApp {
    if ($NoAppControl) { return }
    $pkg = Get-AppxPackage -Name 'Claude' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pkg) { Start-Process "shell:AppsFolder\$($pkg.PackageFamilyName)!Claude"; return }
    $squirrel = Join-Path $env:LOCALAPPDATA 'AnthropicClaude'
    $update = Join-Path $squirrel 'Update.exe'
    if (Test-Path $update) { Start-Process $update -ArgumentList '--processStart', 'claude.exe'; return }
    $exe = Join-Path $squirrel 'claude.exe'
    if (Test-Path $exe) { Start-Process $exe }
}

# Rename with retries: files can stay locked for a moment after the app exits.
function Move-WithRetry([string]$from, [string]$dest) {
    for ($i = 1; $i -le 20; $i++) {
        try { Move-Item -LiteralPath $from -Destination $dest -ErrorAction Stop; return }
        catch { if ($i -eq 20) { throw "Could not move '$from' (is Claude still open?). $_" }; Start-Sleep -Milliseconds 500 }
    }
}

# --- Switch --------------------------------------------------------------------
function Invoke-Switch([string]$active, [string]$target) {
    if (-not (Test-ValidName $target)) { throw "Account names can use letters, numbers, - and _ (max 40)." }
    if ($target -eq $active) { return "Already using '$target'." }
    $isNew = (Get-SavedNames) -notcontains $target

    if ($DryRun) {
        $lines = @("Switching: $active -> $target$(if ($isNew) { ' (new account)' })",
            "[dry run] close the Claude app",
            "[dry run] move $activeDir -> $(Get-SavedDir $active)",
            "[dry run] move $activeCred -> $(Get-SavedCred $active)",
            "[dry run] save oauthAccount from $ccConfig")
        if ($isNew) { $lines += "[dry run] start a fresh $activeDir for '$target'" }
        else { $lines += "[dry run] move $(Get-SavedDir $target) -> $activeDir", "[dry run] move $(Get-SavedCred $target) -> $activeCred" }
        $lines += "[dry run] reopen Claude"
        return ($lines -join "`n")
    }

    if (Test-Path (Get-SavedDir $active)) { throw "$(Get-SavedDir $active) already exists; not overwriting it." }

    Close-ClaudeApp
    Move-WithRetry $activeDir (Get-SavedDir $active)
    if (Test-Path $activeCred) { Move-Item -LiteralPath $activeCred -Destination (Get-SavedCred $active) -Force }
    Save-OauthAccount $active

    try {
        if ($isNew) {
            New-Item -ItemType Directory -Path $activeDir | Out-Null
        } else {
            Move-WithRetry (Get-SavedDir $target) $activeDir
            if (Test-Path (Get-SavedCred $target)) { Move-Item -LiteralPath (Get-SavedCred $target) -Destination $activeCred -Force }
            Restore-OauthAccount $target
        }
        Set-ActiveName $target
    } catch {
        # Put the previous account back exactly as it was.
        if (Test-Path $activeDir) {
            if ($isNew) { Remove-Item -LiteralPath $activeDir -Recurse -Force -ErrorAction SilentlyContinue }
            elseif (-not (Test-Path (Get-SavedDir $target))) {
                Move-Item -LiteralPath $activeDir -Destination (Get-SavedDir $target)
                if (Test-Path $activeCred) { Move-Item -LiteralPath $activeCred -Destination (Get-SavedCred $target) -Force }
            }
        }
        if (-not (Test-Path $activeDir)) { Move-Item -LiteralPath (Get-SavedDir $active) -Destination $activeDir }
        if (Test-Path (Get-SavedCred $active)) { Move-Item -LiteralPath (Get-SavedCred $active) -Destination $activeCred -Force }
        Restore-OauthAccount $active
        Open-ClaudeApp
        throw "Switch failed, '$active' was put back. $_"
    }

    Open-ClaudeApp
    if ($isNew) { return "Now using '$target'. Sign in with that account in the Claude window that just opened." }
    return "Now using '$target'."
}

function Remove-Account([string]$n) {
    $dir = Get-SavedDir $n
    if (-not (Test-Path $dir)) { throw "No saved account called '$n'." }
    Add-Type -AssemblyName Microsoft.VisualBasic
    # To the Recycle Bin, so a mistake can be undone.
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($dir, 'OnlyErrorDialogs', 'SendToRecycleBin')
    foreach ($f in (Get-SavedCred $n), (Get-SavedOauth $n)) {
        if (Test-Path $f) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($f, 'OnlyErrorDialogs', 'SendToRecycleBin') }
    }
}

function Get-OtherCodeWarning {
    if ($NoAppControl) { return $null }
    $n = (Get-OtherClaudeCode).Count
    if ($n -gt 0) { return "$n Claude Code session(s) are running outside the app. They are left open and keep the old account until you restart them." }
    return $null
}

# ============================================================================
# Command line
# ============================================================================
$active = Get-ActiveName
$hasData = Test-Path $activeDir

if ($List) {
    Write-Host "Active : $(if ($active) { $active } elseif ($hasData) { '(not named yet)' } else { '(none)' })"
    $s = Get-SavedNames
    Write-Host "Saved  : $(if ($s) { $s -join ', ' } else { '(none)' })"
    Write-Host "Data   : $activeDir"
    return
}

if ($To -or $Console) {
    if (-not $active -and $hasData) {
        if ($DryRun) { $active = 'main' }
        else {
            Write-Host "The account signed in now has no name yet."
            do { $active = Read-Host "Name it (letters, numbers, - and _; e.g. personal)" } until (Test-ValidName $active)
            Set-ActiveName $active
        }
    }
    if (-not $To) {
        $saved = Get-SavedNames
        Write-Host ""; Write-Host "  $Title" -ForegroundColor Cyan
        Write-Host "  Using: $active" -ForegroundColor Green; Write-Host ""
        for ($i = 0; $i -lt $saved.Count; $i++) { Write-Host "  $($i + 1)) $($saved[$i])" }
        Write-Host "  A) Add another account"; Write-Host "  Q) Quit"; Write-Host ""
        $choice = Read-Host "Choose"
        if ($choice -match '^[Qq]?$') { return }
        if ($choice -match '^[Aa]$') {
            do { $To = Read-Host "Name for the new account (e.g. work)" } until ((Test-ValidName $To) -and $To -ne $active -and $saved -notcontains $To)
        } elseif ($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $saved.Count) {
            $To = $saved[[int]$choice - 1]
        } else { Write-Host "Not a valid choice." -ForegroundColor Red; return }
    }
    $warn = Get-OtherCodeWarning
    if ($warn) { Write-Host $warn -ForegroundColor Yellow }
    if (-not $DryRun -and -not $Yes -and -not $NoAppControl -and (Get-AppProcesses)) {
        if ((Read-Host "Claude will close and reopen. Continue? (Y/n)") -match '^[Nn]') { return }
    }
    Write-Host (Invoke-Switch $active $To)
    return
}

# ============================================================================
# Window
# ============================================================================
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()

function Show-Message([string]$text, [string]$icon = 'Information') {
    [void][System.Windows.Forms.MessageBox]::Show($text, $Title, 'OK', $icon)
}
function Ask-Name([string]$prompt, [string]$default = '') {
    while ($true) {
        $n = [Microsoft.VisualBasic.Interaction]::InputBox($prompt, $Title, $default)
        if ($n -eq '') { return $null }
        if (Test-ValidName $n) { return $n }
        Show-Message "Use letters, numbers, - and _ only (no spaces)." 'Warning'
        $default = $n
    }
}

try {
    if (-not $active -and $hasData) {
        $active = Ask-Name "You're signed in to Claude with one account now.`n`nGive it a short name so you can switch back to it later (e.g. personal, work):" 'personal'
        if (-not $active) { return }
        Set-ActiveName $active
    }
    if (-not $hasData) { Show-Message "Claude's data folder wasn't found ($activeDir). Open Claude and sign in once first." 'Warning'; return }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Title; $form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false; $form.MinimizeBox = $false; $form.ClientSize = New-Object System.Drawing.Size(360, 330)
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $ico = Join-Path $PSScriptRoot 'icon.ico'
    if (Test-Path $ico) { $form.Icon = New-Object System.Drawing.Icon($ico) }

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Location = '16,14'; $lbl.Size = '328,22'; $lbl.Text = "Using now:  $active"
    $lbl.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $form.Controls.Add($lbl)

    $hint = New-Object System.Windows.Forms.Label
    $hint.Location = '16,40'; $hint.Size = '328,20'; $hint.Text = 'Double-click an account to switch to it.'
    $hint.ForeColor = [System.Drawing.Color]::DimGray
    $form.Controls.Add($hint)

    $box = New-Object System.Windows.Forms.ListBox
    $box.Location = '16,66'; $box.Size = '328,170'; $box.IntegralHeight = $false
    $form.Controls.Add($box)
    function Refresh-List { $box.Items.Clear(); Get-SavedNames | ForEach-Object { [void]$box.Items.Add($_) }; if ($box.Items.Count) { $box.SelectedIndex = 0 } }
    Refresh-List

    function New-Button($text, $x, $y, $w) {
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $text; $b.Location = New-Object System.Drawing.Point($x, $y); $b.Size = New-Object System.Drawing.Size($w, 32)
        $form.Controls.Add($b); return $b
    }
    $bSwitch = New-Button 'Switch' 16 246 104
    $bAdd    = New-Button 'Add account' 128 246 112
    $bRemove = New-Button 'Remove' 248 246 96
    $bClose  = New-Button 'Close' 248 288 96
    $form.AcceptButton = $bSwitch; $form.CancelButton = $bClose

    $doSwitch = {
        param([string]$target)
        $msg = "Claude will close and reopen as '$target'."
        $warn = Get-OtherCodeWarning
        if ($warn) { $msg += "`n`n$warn" }
        if ([System.Windows.Forms.MessageBox]::Show($msg, $Title, 'OKCancel', 'Information') -ne 'OK') { return }
        $form.Hide()
        try { Show-Message (Invoke-Switch $active $target) } catch { Show-Message "$_" 'Error' }
        $form.Close()
    }

    $bSwitch.Add_Click({ if ($box.SelectedItem) { & $doSwitch ([string]$box.SelectedItem) } else { Show-Message 'Add an account first.' } })
    $box.Add_DoubleClick({ if ($box.SelectedItem) { & $doSwitch ([string]$box.SelectedItem) } })
    $bAdd.Add_Click({
        $n = Ask-Name "Name for the new account (e.g. work).`n`nClaude will reopen signed out, so you can sign in with it." ''
        if (-not $n) { return }
        if ($n -eq $active -or (Get-SavedNames) -contains $n) { Show-Message "'$n' already exists." 'Warning'; return }
        & $doSwitch $n
    })
    $bRemove.Add_Click({
        $n = [string]$box.SelectedItem
        if (-not $n) { return }
        if ([System.Windows.Forms.MessageBox]::Show("Remove the saved account '$n'?`n`nIts Claude data (sign-in, local settings) goes to the Recycle Bin. Your chats stay in your Claude account online.", $Title, 'YesNo', 'Warning') -ne 'Yes') { return }
        try { Remove-Account $n; Refresh-List } catch { Show-Message "$_" 'Error' }
    })
    $bClose.Add_Click({ $form.Close() })

    [void]$form.ShowDialog()
} catch {
    Show-Message "$_" 'Error'
}
