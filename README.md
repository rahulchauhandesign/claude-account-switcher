# Claude Account Switcher

Switch the Claude desktop app between your accounts in one click, on Windows and macOS.
Add as many accounts as you like. Claude Code's login switches with it.

<p align="center"><img src="icons/icon.png" width="128" alt="Claude Account Switcher icon"></p>

- **One click:** open the switcher, double-click an account, and Claude reopens signed in as that account.
- **Unlimited accounts:** personal, work, a client's team plan… each keeps its own sign-in and settings.
- **Claude Code too:** the Claude Code login (and the account it shows) switches along with the app.
- **Local only:** nothing is sent anywhere. It renames folders on your own computer and, on a Mac, keeps logins in your own Keychain.
- **Safe:** if anything goes wrong mid-switch, the previous account is put back. Removed accounts go to the Recycle Bin / Trash.

## Install

### Windows 10 / 11

1. Download this repository (green **Code** button → **Download ZIP**) and unzip it.
2. Open the `windows` folder and double-click **`install.cmd`**.
   If Windows SmartScreen asks, choose **More info → Run anyway**.
3. Open **Claude Account Switcher** from your Desktop or Start menu.

Works with Claude from the Microsoft Store and from claude.ai/download. No admin rights needed.

### macOS

1. Download and unzip this repository.
2. Open the `mac` folder, **right-click `install.command` → Open** (the first time macOS asks you to confirm).
3. Open **Claude Account Switcher** from Launchpad or Spotlight. Drag it to your Dock for one-click access.

The first time it saves a Claude Code login, macOS asks to allow Keychain access. Choose **Always Allow**.

## Use

1. **First run:** it asks you to name the account you're signed in with now (for example `personal`).
2. **Add account:** give the new account a name. Claude reopens signed out; sign in with the other account.
3. **Switch:** pick an account and click **Switch** (or double-click it). Claude closes and reopens as that account.

Command line, if you prefer:

```powershell
# Windows
Switch-ClaudeAccount.ps1 -List
Switch-ClaudeAccount.ps1 -To work
Switch-ClaudeAccount.ps1 -To work -DryRun
```

```bash
# macOS
claude-switch.sh saved
claude-switch.sh switch work
claude-switch.sh switch work --dry-run
```

## How it works

Claude keeps everything for the signed-in account in one folder. The switcher keeps one folder per account and renames them:

| | Windows | macOS |
|---|---|---|
| Account in use | `%APPDATA%\Claude` | `~/Library/Application Support/Claude` |
| Saved accounts | `%APPDATA%\Claude.acct-<name>` | `~/Library/Application Support/Claude.acct-<name>` |
| Claude Code login | `~\.claude\.credentials.json` | Keychain item `Claude Code-credentials` |
| Claude Code account info | `"oauthAccount"` in `~\.claude.json` | same |

When you switch, it:

1. Closes the Claude app (and the Claude Code it runs inside the app).
2. Moves the current account's folder and Claude Code login aside under its name.
3. Moves the chosen account's folder and login into place (or starts a fresh folder for a new account).
4. Reopens Claude.

Only the `oauthAccount` entry of `~/.claude.json` changes, so your Claude Code projects, MCP servers and settings stay shared across accounts.

## Good to know

- **Claude Code in a terminal** isn't closed. It keeps the old account until you restart it; the switcher warns you when one is running.
- **Chats live in your Claude account online**, so removing a saved account here doesn't delete any chats.
- **Uninstall:** run `windows\uninstall.cmd` or `mac/uninstall.command`. Your account folders are left as they are.
- Use it with accounts you own or are allowed to use, and follow Anthropic's terms for each account.
- The macOS version follows the same steps as the Windows one but has had less real-world testing. Please open an issue if something doesn't work on your Mac.

## Files

```
windows/  Switch-ClaudeAccount.ps1  install.cmd  uninstall.cmd  icon.ico
mac/      claude-switch.sh  Claude Account Switcher.applescript  install.command  uninstall.command  icon.icns
icons/    icon.png  make_icon.py
```

## Licence

MIT. Made by [Rahul Chauhan](https://rahulworks.com).

Not affiliated with or endorsed by Anthropic. Claude is a trademark of Anthropic.
