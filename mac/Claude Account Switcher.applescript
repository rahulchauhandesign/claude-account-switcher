-- Claude Account Switcher for macOS: the one-click window.
-- install.command compiles this into "Claude Account Switcher.app" with claude-switch.sh inside.

property appTitle : "Claude Account Switcher"
property addItem : "+  Add another account"
property removeItem : "−  Remove a saved account"

on sh(args)
	set tool to quoted form of (POSIX path of (path to me) & "Contents/Resources/claude-switch.sh")
	return do shell script "/bin/bash " & tool & " " & args
end sh

on askName(promptText, defaultText)
	repeat
		set r to display dialog promptText default answer defaultText with title appTitle buttons {"Cancel", "OK"} default button "OK"
		set n to text returned of r
		if n is not "" then
			try
				do shell script "[[ " & quoted form of n & " =~ ^[A-Za-z0-9_-]{1,40}$ ]]"
				return n
			end try
		end if
		display dialog "Use letters, numbers, - and _ only (no spaces)." with title appTitle buttons {"OK"} default button "OK" with icon caution
		set defaultText to n
	end repeat
end askName

on doSwitch(target)
	set msg to "Claude will quit and reopen as \"" & target & "\"."
	set n to (sh("others")) as integer
	if n > 0 then set msg to msg & return & return & n & " Claude Code session(s) are running in a terminal. They stay open and keep the old account until you restart them."
	display dialog msg with title appTitle buttons {"Cancel", "Switch"} default button "Switch"
	set result_ to sh("switch " & quoted form of target)
	display notification result_ with title appTitle
end doSwitch

on run
	try
		set cur to sh("current")
		if cur is "" then
			set cur to askName("You're signed in to Claude with one account now." & return & return & "Give it a short name so you can switch back to it later (e.g. personal, work):", "personal")
			sh("name " & quoted form of cur)
		end if

		set accts to {}
		repeat with a in paragraphs of sh("saved")
			if contents of a is not "" then set end of accts to contents of a
		end repeat

		set choices to accts & {addItem}
		if (count of accts) > 0 then set choices to choices & {removeItem}
		set picked to choose from list choices with title appTitle with prompt "Using now: " & cur & return & "Pick an account to switch to:" OK button name "Switch" cancel button name "Close"
		if picked is false then return
		set picked to item 1 of picked

		if picked is addItem then
			set n to askName("Name for the new account (e.g. work)." & return & return & "Claude will reopen signed out, so you can sign in with it.", "")
			if accts contains n or n is cur then
				display dialog "\"" & n & "\" already exists." with title appTitle buttons {"OK"} default button "OK" with icon caution
				return
			end if
			doSwitch(n)
		else if picked is removeItem then
			set r to choose from list accts with title appTitle with prompt "Remove which saved account?" & return & "Its local Claude data goes to the Trash." OK button name "Remove" cancel button name "Cancel"
			if r is false then return
			display dialog "Remove \"" & (item 1 of r) & "\"? Your chats stay in that Claude account online." with title appTitle buttons {"Cancel", "Remove"} default button "Cancel" with icon caution
			display notification sh("remove " & quoted form of (item 1 of r)) with title appTitle
		else
			doSwitch(picked)
		end if
	on error errMsg number errNum
		if errNum is not -128 then display dialog errMsg with title appTitle buttons {"OK"} default button "OK" with icon stop
	end try
end run
