# Removes Claude Account Switcher's shortcuts and program folder.
# Your accounts are NOT touched: the active one stays in %APPDATA%\Claude and saved ones in
# %APPDATA%\Claude.acct-<name>. Delete those folders yourself if you no longer need them.

$ErrorActionPreference = 'SilentlyContinue'
foreach ($dir in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) {
    Remove-Item -LiteralPath (Join-Path $dir 'Claude Account Switcher.lnk') -Force
}
$dest = Join-Path $env:LOCALAPPDATA 'ClaudeAccountSwitcher'
if ($PSScriptRoot -eq $dest) {
    # Can't delete the folder this script runs from; remove it once we've exited.
    Start-Process cmd.exe -ArgumentList '/c', "timeout /t 2 >nul & rmdir /s /q `"$dest`"" -WindowStyle Hidden
} else {
    Remove-Item -LiteralPath $dest -Recurse -Force
}
Write-Host "Claude Account Switcher removed. Your Claude accounts were left as they are."
