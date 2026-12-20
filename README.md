# Updater tool for Portable 64 bit AutoHotkey.exe files
It updates those renamed copies of AutoHotkey.exe.

![screenshot of updater tool](https://i.imgur.com/h53NvHU.png)

From the on-board help...

WHAT THIS TOOL DOES

This tool scans the folders listed in SCAN_ROOTS (see code)  for portable 
AutoHotkey v2 64-bit EXEs that are older than the latest release on GitHub, 
then offers to replace them in-place, preserving each file's original name.  
The tool does reach out to GitHub, but it does not send any information 
from your computer.

HOW PORTABLE AHK WORKS

When a renamed copy of AutoHotkey.exe sits in the same folder as a .ahk file
with a matching name (e.g. MyScript.exe + MyScript.ahk), launching the .exe
causes AutoHotkey to find and run the .ahk file at runtime — no compilation
needed. This tool keeps those launcher EXEs up to date.

WHAT THIS TOOL WILL NOT UPDATE

  - Compiled scripts — AHK scripts compiled to EXE have a custom
    FileDescription set by the compiler and will not be detected.
  - AutoHotkey v1 EXEs — identified by a version string starting with '1.'
    and are skipped automatically.
  - 32-bit AHK EXEs — only 64-bit builds (AutoHotkey64) are updated.
  - EXEs already at the latest version — only older builds are listed.

ADDING MORE FOLDERS TO SCAN

Edit the SCAN_ROOTS array near the top of the script to add or remove paths.

NOTES

  - There is no undo. 
  - If the EXE running this tool is itself in the list, it can't be replaced
    while it runs. It is replaced a moment after you close this tool.
  - If you've compiled some ahk code, and used `"AutoHotkey`" in the file name 
  then the file will erroneously get replaced. 
  - A temp file of the GitHub repo is created on your system.  This makes the 
  updates a bit faster.

MORE INFORMATION

For details on AutoHotkey's portability feature, see the official docs:
https://www.autohotkey.com/docs/v2/Program.htm#portability"
