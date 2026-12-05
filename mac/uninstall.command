#!/bin/bash
# Removes Claude Account Switcher.app. Your accounts are NOT touched: the active one stays in
# ~/Library/Application Support/Claude and saved ones in .../Claude.acct-<name>.
rm -rf "$HOME/Applications/Claude Account Switcher.app" "/Applications/Claude Account Switcher.app"
echo "Claude Account Switcher removed. Your Claude accounts were left as they are."
