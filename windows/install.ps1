# Installs Claude Account Switcher for the current Windows user (no admin needed).
# Copies the script to %LOCALAPPDATA%\ClaudeAccountSwitcher and adds Desktop + Start menu shortcuts.

$ErrorActionPreference = 'Stop'
$src  = $PSScriptRoot
$dest = Join-Path $env:LOCALAPPDATA 'ClaudeAccountSwitcher'
New-Item -ItemType Directory -Path $dest -Force | Out-Null

foreach ($f in 'Switch-ClaudeAccount.ps1', 'icon.ico', 'uninstall.ps1') {
    $from = Join-Path $src $f
    if (-not (Test-Path $from) -and $f -eq 'icon.ico') { $from = Join-Path $src '..\icons\icon.ico' }
    if (Test-Path $from) { Copy-Item -LiteralPath $from -Destination (Join-Path $dest $f) -Force }
}
# Files downloaded from the internet are marked as blocked; clear that for our own copies.
Get-ChildItem $dest | Unblock-File -ErrorAction SilentlyContinue

$ps   = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$argLine = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $dest 'Switch-ClaudeAccount.ps1') + '"'
$icon = Join-Path $dest 'icon.ico'
$shell = New-Object -ComObject WScript.Shell

$places = @(
    [Environment]::GetFolderPath('Desktop'),                        # follows OneDrive Desktop too
    (Join-Path ([Environment]::GetFolderPath('Programs')) '')       # Start menu
)
foreach ($dir in $places) {
    $lnk = $shell.CreateShortcut((Join-Path $dir 'Claude Account Switcher.lnk'))
    $lnk.TargetPath = $ps
    $lnk.Arguments = $argLine
    $lnk.WorkingDirectory = $dest
    $lnk.Description = 'Switch the Claude app between your accounts'
    if (Test-Path $icon) { $lnk.IconLocation = "$icon,0" }
    $lnk.WindowStyle = 7   # minimised, so no console flashes up
    $lnk.Save()
}

Write-Host ""
Write-Host "Installed. Open 'Claude Account Switcher' from your Desktop or Start menu." -ForegroundColor Green
Write-Host "Files: $dest"
