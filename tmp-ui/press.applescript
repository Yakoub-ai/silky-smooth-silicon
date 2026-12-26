-- press <process> <button title>: clicks the first button with that title, in any window
on run argv
  set procName to item 1 of argv
  set wanted to item 2 of argv
  tell application "System Events" to tell process procName
    if procName is "SilkySmoothSilicon" then set frontmost to true
    delay 0.5
    repeat with w in windows
      repeat with e in (entire contents of w)
        try
          if role of e is in {"AXButton", "AXCheckBox"} then
            set t to ""
            try
              set t to t & "|" & (name of e as text)
            end try
            try
              set t to t & "|" & (description of e as text)
            end try
            if t contains wanted then
              click e
              return "clicked " & wanted
            end if
          end if
        end try
      end repeat
    end repeat
  end tell
  return "NOT FOUND " & wanted
end run
