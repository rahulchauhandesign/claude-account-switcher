#!/bin/bash
# Claude Account Switcher for macOS
# https://github.com/rahulchauhandesign/claude-account-switcher
#
# Switches the Claude desktop app (and Claude Code's login) between any number of accounts.
# Each account keeps its own copy of the app's data folder, so chats, settings and the
# sign-in stay separate. Nothing leaves your Mac: it only renames local folders and keeps
# Claude Code's login in your own Keychain.
#
#   Active account : ~/Library/Application Support/Claude
#   Saved accounts : ~/Library/Application Support/Claude.acct-<name>
#   Claude Code    : Keychain item "Claude Code-credentials" (saved per account as
#                    "Claude Account Switcher: <name>"), plus "oauthAccount" in ~/.claude.json
#
# Usage:
#   claude-switch.sh current            # name of the account in use ("" if not named yet)
#   claude-switch.sh saved              # saved accounts, one per line
#   claude-switch.sh name <name>        # name the account in use (first run)
#   claude-switch.sh switch <name>      # switch (creates <name> if new; you sign in after)
#   claude-switch.sh remove <name>      # move a saved account to the Trash
#   claude-switch.sh others             # number of Claude Code sessions running in terminals
#   claude-switch.sh switch <name> --dry-run

set -euo pipefail

SUPPORT="${CAS_SUPPORT:-$HOME/Library/Application Support}"
HOME_DIR="${CAS_HOME:-$HOME}"
ACTIVE="$SUPPORT/Claude"
MARKER="$ACTIVE/.account-profile.txt"
CRED_DIR="$HOME_DIR/.claude"
CRED_FILE="$CRED_DIR/.credentials.json"
CC_CONFIG="$HOME_DIR/.claude.json"
KC_SERVICE="Claude Code-credentials"
KC_PREFIX="Claude Account Switcher: "
NO_APP="${CAS_NO_APP_CONTROL:-}"   # testing only: don't quit/open the app or touch the Keychain

die() { echo "$*" >&2; exit 1; }
valid() { [[ "$1" =~ ^[A-Za-z0-9_-]{1,40}$ ]]; }
saved_dir()   { echo "$SUPPORT/Claude.acct-$1"; }
saved_cred()  { echo "$CRED_DIR/.credentials.acct-$1.json"; }
saved_oauth() { echo "$CRED_DIR/.oauthAccount.acct-$1.json"; }

current() { [ -f "$MARKER" ] && tr -d '\r\n' < "$MARKER" || true; }

saved() {
  local d
  for d in "$SUPPORT"/Claude.acct-*; do
    [ -d "$d" ] && echo "${d##*/Claude.acct-}"
  done | sort
}

is_saved() { saved | grep -qx -- "$1"; }

# --- Claude Code login in the Keychain -------------------------------------------
kc_read()  { security find-generic-password -s "$1" -w 2>/dev/null || true; }
kc_write() { # service secret
  while security delete-generic-password -s "$1" >/dev/null 2>&1; do :; done
  security add-generic-password -U -a "$USER" -s "$1" -w "$2" >/dev/null
}
kc_delete() { while security delete-generic-password -s "$1" >/dev/null 2>&1; do :; done; }

save_code_login() { # name
  [ -n "$NO_APP" ] && return 0
  local s; s="$(kc_read "$KC_SERVICE")"
  if [ -n "$s" ]; then kc_write "$KC_PREFIX$1" "$s"; kc_delete "$KC_SERVICE"; fi
}
restore_code_login() { # name
  [ -n "$NO_APP" ] && return 0
  local s; s="$(kc_read "$KC_PREFIX$1")"
  if [ -n "$s" ]; then kc_write "$KC_SERVICE" "$s"; kc_delete "$KC_PREFIX$1"; fi
}

# --- "oauthAccount" in ~/.claude.json (JavaScript for Automation ships with macOS) ----
oauth() { # save|restore file
  [ -f "$CC_CONFIG" ] || return 0
  osascript -l JavaScript - "$1" "$CC_CONFIG" "$2" <<'JS' >/dev/null
ObjC.import('Foundation');
function read(p){ const s=$.NSString.stringWithContentsOfFileEncodingError(p,$.NSUTF8StringEncoding,null); return s.isNil()?null:ObjC.unwrap(s); }
function write(p,t){ $(t).writeToFileAtomicallyEncodingError(p,true,$.NSUTF8StringEncoding,null); }
function run(argv){
  const [mode,cfg,frag]=argv; const text=read(cfg); if(text===null) return;
  const data=JSON.parse(text);
  if(mode==='save'){ if(data.oauthAccount) write(frag, JSON.stringify(data.oauthAccount)); return; }
  const f=read(frag); if(f===null) return;
  data.oauthAccount=JSON.parse(f); write(cfg, JSON.stringify(data,null,2));
}
JS
}

# --- The Claude app ------------------------------------------------------------------
app_running() { pgrep -f "/Claude.app/Contents/" >/dev/null 2>&1; }
others() { # Claude Code running outside the app
  local n=0 p
  for p in $(pgrep -x claude 2>/dev/null || true); do
    ps -o command= -p "$p" 2>/dev/null | grep -q -e "/Claude.app/" -e "$ACTIVE/" || n=$((n+1))
  done
  echo "$n"
}
quit_app() {
  [ -n "$NO_APP" ] && return 0
  app_running || return 0
  osascript -e 'tell application "Claude" to quit' >/dev/null 2>&1 || true
  local i; for i in $(seq 1 20); do app_running || break; sleep 0.5; done
  pkill -f "/Claude.app/Contents/" 2>/dev/null || true
  pkill -f "$ACTIVE/" 2>/dev/null || true   # Claude Code started by the app
  for i in $(seq 1 20); do app_running || break; sleep 0.5; done
}
open_app() { [ -n "$NO_APP" ] && return 0; open -a Claude >/dev/null 2>&1 || true; }

# --- Switch --------------------------------------------------------------------------
bring_in() { # target new  (each step must succeed; the caller rolls back otherwise)
  local target="$1" new="$2"
  if [ -n "$new" ]; then
    mkdir "$ACTIVE" || return 1
  else
    mv "$(saved_dir "$target")" "$ACTIVE" || return 1
    if [ -f "$(saved_cred "$target")" ]; then mv -f "$(saved_cred "$target")" "$CRED_FILE" || return 1; fi
    restore_code_login "$target" || return 1
    if [ -f "$(saved_oauth "$target")" ]; then
      oauth restore "$(saved_oauth "$target")" || return 1
      rm -f "$(saved_oauth "$target")"
    fi
  fi
  printf '%s' "$target" > "$MARKER" || return 1
}

switch_to() {
  local target="$1" dry="${2:-}" active new=""
  valid "$target" || die "Account names can use letters, numbers, - and _ (max 40)."
  [ -d "$ACTIVE" ] || die "Claude's data folder wasn't found. Open Claude and sign in once first."
  active="$(current)"
  [ -n "$active" ] || die "Name the account in use first (claude-switch.sh name <name>)."
  [ "$target" = "$active" ] && { echo "Already using '$target'."; return; }
  is_saved "$target" || new=1

  if [ -n "$dry" ]; then
    echo "Switching: $active -> $target${new:+ (new account)}"
    echo "[dry run] quit Claude"
    echo "[dry run] move $ACTIVE -> $(saved_dir "$active")"
    echo "[dry run] save Claude Code's login as '$KC_PREFIX$active'"
    if [ -n "$new" ]; then echo "[dry run] start a fresh $ACTIVE"
    else echo "[dry run] move $(saved_dir "$target") -> $ACTIVE"; echo "[dry run] restore Claude Code's login for '$target'"; fi
    echo "[dry run] open Claude"
    return
  fi

  [ -e "$(saved_dir "$active")" ] && die "$(saved_dir "$active") already exists; not overwriting it."

  quit_app
  mv "$ACTIVE" "$(saved_dir "$active")"
  [ -f "$CRED_FILE" ] && mv -f "$CRED_FILE" "$(saved_cred "$active")"
  save_code_login "$active"
  oauth save "$(saved_oauth "$active")"

  if ! bring_in "$target" "$new"; then
    # Put the previous account back.
    if [ -d "$ACTIVE" ]; then
      if [ -n "$new" ]; then rm -rf "$ACTIVE"
      elif [ ! -e "$(saved_dir "$target")" ]; then
        mv "$ACTIVE" "$(saved_dir "$target")"
        [ -f "$CRED_FILE" ] && mv -f "$CRED_FILE" "$(saved_cred "$target")"
      fi
    fi
    [ -d "$ACTIVE" ] || mv "$(saved_dir "$active")" "$ACTIVE"
    [ -f "$(saved_cred "$active")" ] && mv -f "$(saved_cred "$active")" "$CRED_FILE"
    restore_code_login "$active"
    open_app
    die "Switch failed; '$active' was put back."
  fi

  open_app
  if [ -n "$new" ]; then echo "Now using '$target'. Sign in with that account in the Claude window."
  else echo "Now using '$target'."; fi
}

remove_account() {
  local n="$1" d
  valid "$n" || die "Not a valid name."
  d="$(saved_dir "$n")"
  [ -d "$d" ] || die "No saved account called '$n'."
  # To the Trash, so a mistake can be undone.
  osascript -e "tell application \"Finder\" to delete (POSIX file \"$d\" as alias)" >/dev/null 2>&1 || rm -rf "$d"
  rm -f "$(saved_cred "$n")" "$(saved_oauth "$n")"
  [ -n "$NO_APP" ] || kc_delete "$KC_PREFIX$n"
  echo "Removed '$n'."
}

cmd="${1:-}"; shift || true
case "$cmd" in
  current) current; echo ;;
  saved)   saved ;;
  others)  others ;;
  name)
    n="${1:-}"; valid "$n" || die "Use letters, numbers, - and _ only (no spaces)."
    [ -d "$ACTIVE" ] || die "Claude's data folder wasn't found. Open Claude and sign in once first."
    is_saved "$n" && die "'$n' is already a saved account."
    printf '%s' "$n" > "$MARKER"; echo "Named the current account '$n'." ;;
  switch)  switch_to "${1:-}" "${2:-}" ;;
  remove)  remove_account "${1:-}" ;;
  *) sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
