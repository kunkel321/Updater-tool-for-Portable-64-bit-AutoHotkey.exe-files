#Requires AutoHotkey v2.0
#SingleInstance Force
; ──────────────────────────────────────────────────────────────────────────────
; Tool:             AhkPortableUpdater.ahk
; Author:           kunkel321 / Claude (Anthropic)
; Version date:     12-15-2026 
; https://www.autohotkey.com/boards/viewtopic.php?f=83&t=140370
; ── Help dialog ───────────────────────────────────────────────────────────────
ShowHelp() {
    helpText :=
    (
"AHK Portable Updater — Help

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
  • Compiled scripts — AHK scripts compiled to EXE have a custom
    FileDescription set by the compiler and will not be detected.
  • AutoHotkey v1 EXEs — identified by a version string starting with '1.'
    and are skipped automatically.
  • 32-bit AHK EXEs — only 64-bit builds (AutoHotkey64) are updated.
  • EXEs already at the latest version — only older builds are listed.

ADDING MORE FOLDERS TO SCAN
Edit the SCAN_ROOTS array near the top of the script to add or remove paths.

NOTES
  • There is no undo. 
  • If the EXE running this tool is itself in the list, it can't be replaced
    while it runs. It is replaced a moment after you close this tool.
  • If you've compiled some ahk code, and used `"AutoHotkey`" in the file name 
  then the file will erroneously get replaced. 
  • A temp file of the GitHub repo is created on your system.  This makes the 
  updates a bit faster.

MORE INFORMATION
For details on AutoHotkey's portability feature, see the official docs:
https://www.autohotkey.com/docs/v2/Program.htm#portability"
    )

    hGui := Gui("+AlwaysOnTop", "AHK Portable Updater — Help")
    hGui.SetFont("s10", "Segoe UI")
    hGui.MarginX := 16
    hGui.MarginY := 12
    hGui.AddEdit("xm w560 r22 ReadOnly VScroll", helpText)
    link := hGui.AddLink("xm y+8 w560",
        'Docs: <a href="https://www.autohotkey.com/docs/v2/Program.htm#portability">'
        'autohotkey.com/docs/v2/Program.htm#portability</a>')
    CloseBtn := hGui.AddButton("xm y+10 w80 Default", "Close")
    CloseBtn.OnEvent("Click", (*) => hGui.Destroy())
    CloseBtn.Focus() ; Focus button so that message text is not selected.
    hGui.Show("AutoSize")
}

; ── Configuration ─────────────────────────────────────────────────────────────
; Root folders to scan (add as many as you like).
; The script will recurse into all subfolders.
SCAN_ROOTS := [
    ;"C:\Users\" A_UserName "\Documents",
    "C:\Users\" A_UserName "\Desktop",
    "D:\AutoHotkey",
    "D:\AutoHotkey\MasterScript\AutoCorrect2",
    ;"C:\Users\steve\OneDrive\Documents\GitHub\AutoCorrect2"
    ;"D:\otherUser\AutoCorrect2-main"
]

; Temp folder for downloaded ZIP/EXE
TEMP_DIR := A_Temp "\AhkUpdater"

; ── Globals ───────────────────────────────────────────────────────────────────
global g_LatestVer   := ""
global g_ExeUrl      := ""
global g_TempExe     := TEMP_DIR "\AutoHotkey64.exe"
global g_Found       := []          ; array of {path, ver, check}
global g_MainGui     := ""
global g_StatusBar   := ""
global g_ListView    := ""
global g_ListViewY   := 0
global g_BtnUpdate   := ""
global g_BtnAll      := ""
global g_BtnNone     := ""
global g_BtnCancel   := ""
global g_BtnHelp     := ""
global g_DeferredCopies := []       ; {src, dest} copied after this script exits

OnExit(RunDeferredCopies)

Main()

; ══════════════════════════════════════════════════════════════════════════════
Main() {
    ; 1. Check for latest release via GitHub API
    ShowStatus("Checking GitHub for latest AutoHotkey release…")
    if !FetchLatestRelease()
        return

    ; 2. Scan for matching EXEs (show progress GUI while scanning)
    ShowScanProgress()

    if g_Found.Length = 0 {
        MsgBox "No portable AutoHotkey 64-bit EXEs found that are older than v" g_LatestVer ".",
               "AHK Portable Updater", "Iconi"
        return
    }

    ; 3. Show checklist GUI
    ShowChecklistGui()
}

; ── GitHub API ─────────────────────────────────────────────────────────────────
FetchLatestRelease() {
    global g_LatestVer, g_ExeUrl
    apiUrl := "https://api.github.com/repos/AutoHotkey/AutoHotkey/releases/latest"
    try {
        http := ComObject("MSXML2.XMLHTTP")
        http.Open("GET", apiUrl, false)
        http.SetRequestHeader("User-Agent", "AhkPortableUpdater/1.0")
        http.Send()
        if http.Status != 200 {
            MsgBox "GitHub API returned HTTP " http.Status ". Cannot check for updates.",
                   "AHK Portable Updater", "Iconx"
            return false
        }
        json := http.ResponseText
    } catch as e {
        MsgBox "Network error: " e.Message, "AHK Portable Updater", "Iconx"
        return false
    }

    ; Parse tag_name using InStr (more reliable than RegEx with MSXML responses)
    ; JSON contains: "tag_name":"v2.0.21"
    tagPos := InStr(json, '"tag_name"')
    if !tagPos {
        MsgBox "Could not find tag_name in GitHub response.", "AHK Portable Updater", "Iconx"
        return false
    }
    q1 := InStr(json, '"',, tagPos + 10)   ; opening quote of value
    q2 := InStr(json, '"',, q1 + 1)        ; closing quote
    raw := SubStr(json, q1 + 1, q2 - q1 - 1)
    g_LatestVer := (SubStr(raw, 1, 1) = "v") ? SubStr(raw, 2) : raw  ; "2.0.21"

    if !g_LatestVer {
        MsgBox "Parsed tag_name was empty.", "AHK Portable Updater", "Iconx"
        return false
    }

    ; Find browser_download_url for the plain ZIP (not _setup, not _UX)
    ; Strategy: find each occurrence of "browser_download_url", then grab the
    ; URL value by locating "https:" after it and reading until the closing quote.
    searchFrom := 1
    loop {
        keyPos := InStr(json, '"browser_download_url"',, searchFrom)
        if !keyPos
            break
        ; Find "https:" starting after the key
        urlStart := InStr(json, "https:",, keyPos)
        if !urlStart
            break
        ; Find the closing quote after the URL
        urlEnd := InStr(json, '"',, urlStart)
        if !urlEnd
            break
        candidate := SubStr(json, urlStart, urlEnd - urlStart)
        ; Accept only the plain zip (not installer, not UX)
        if InStr(candidate, ".zip")
            && !InStr(candidate, "_setup")
            && !InStr(candidate, "_UX") {
            g_ExeUrl := candidate
            return true
        }
        searchFrom := urlEnd + 1
    }

    MsgBox "Could not locate the ZIP download URL in the GitHub response.",
           "AHK Portable Updater", "Iconx"
    return false
}

; ── Scan progress GUI ─────────────────────────────────────────────────────────
ShowScanProgress() {
    global g_Found, g_LatestVer

    ; Count total EXE files across all roots first (for progress bar max)
    total := 0
    for root in SCAN_ROOTS {
        if DirExist(root) {
            loop files, root "\*.exe", "R"
                total++
        }
    }
    if total = 0
        total := 1   ; avoid divide-by-zero

    ; Build a small progress GUI
    pg := Gui("+AlwaysOnTop -SysMenu", "AHK Portable Updater — Scanning")
    pg.SetFont("s10", "Segoe UI")
    pg.MarginX := 16
    pg.MarginY := 12
    pg.AddText("w380", "Scanning for portable AutoHotkey 64-bit EXEs…")
    bar := pg.AddProgress("xm y+8 w380 h18 Range0-" total)
    lblStatus := pg.AddText("xm y+6 w380", "Starting…")
    pg.Show("AutoSize")

    ; Scan each root, updating the bar per file examined
    scanned := 0
    for root in SCAN_ROOTS {
        if !DirExist(root)
            continue
        loop files, root "\*.exe", "R" {
            path := A_LoopFileFullPath
            scanned++
            bar.Value := scanned
            lblStatus.Text := "Checking: " A_LoopFileName
            ; Read version info and filter
            desc := ReadExeVersionField(path, "FileDescription")
            if SubStr(desc, 1, 9) != "AutoHotke" || InStr(desc, "32-bit")
                continue
            ver := ReadExeVersionField(path, "ProductVersion")
            if !ver || SubStr(ver, 1, 2) = "1."
                continue
            if VerCompare(ver, g_LatestVer) >= 0
                continue
            g_Found.Push({path: path, ver: ver, check: true})
        }
    }
    pg.Destroy()
}

; ── Folder scan ───────────────────────────────────────────────────────────────
ScanFolder(root) {
    global g_Found
    if !DirExist(root)
        return
    loop files, root "\*.exe", "R" {
        path := A_LoopFileFullPath
        desc := ReadExeVersionField(path, "FileDescription")
        ; Match only "AutoHotkey" descriptions that are 64-bit
        ; Typical values: "AutoHotkey", "AutoHotkey64"
        if SubStr(desc, 1, 9) != "AutoHotke" || InStr(desc, "32-bit")
            continue
        ; Skip v1 (version string starts with 1.)
        ver := ReadExeVersionField(path, "ProductVersion")
        if !ver || SubStr(ver, 1, 2) = "1."
            continue
        ; Only include if older than latest
        if VerCompare(ver, g_LatestVer) >= 0
            continue
        g_Found.Push({path: path, ver: ver, check: true})
    }
}

; ── Checklist GUI ─────────────────────────────────────────────────────────────
ShowChecklistGui() {
    global g_MainGui, g_StatusBar, g_LatestVer, g_Found, g_ListView
    global g_BtnUpdate, g_BtnAll, g_BtnNone, g_BtnCancel, g_BtnHelp, g_ListViewY
    g_MainGui := Gui("+Resize", "AHK Portable Updater")
    g_MainGui.SetFont("s10", "Segoe UI")
    g_MainGui.MarginX := 16
    g_MainGui.MarginY := 12
    g_MainGui.OnEvent("Size", GuiResize)
    g_MainGui.OnEvent("Close", (*) => ExitApp())   ; exit so any deferred self-update runs
    ; Enforce minimum window width so buttons are never clipped
    OnMessage(0x0024, WM_GETMINMAXINFO)

    selfNote := ""
    for item in g_Found
        if item.path = A_AhkPath
            selfNote := "  • This tool's own EXE is in the list; it is replaced when you close the tool.`n"
    g_MainGui.AddText("xm w620",
        "  • Latest AutoHotkey release from Github: v" g_LatestVer
        "`n  • Scan found " g_Found.Length " portable EXE(s) to update.`n"
        selfNote
        "  • Uncheck any files you do NOT want to replace, then click 'Update Checked'.`n")

    ; ListView  ──────────────────────────────────────────────────────────────
    lv := g_MainGui.AddListView(
        "xm y+4 w620 h300 Checked Grid NoSortHdr",
        ["", "Version", "File path"])
    lv.ModifyCol(1, 20)        ; checkbox spacer
    lv.ModifyCol(2, 110)
    lv.ModifyCol(3, 480)

    g_ListView := lv
    lv.GetPos(,&lvY)
    g_ListViewY := lvY

    for i, item in g_Found {
        lv.Add("Check", "", item.ver, item.path)
    }

    ; Buttons — order: Update | Check All | Uncheck All | Help | Cancel/Done
    ; Use explicit y so GuiResize can reposition them below the ListView.
    g_BtnUpdate := g_MainGui.AddButton("xm y+20 w120 Default", "Update Checked")
    g_BtnUpdate.OnEvent("Click", (*) => DoUpdate(lv))

    g_BtnAll    := g_MainGui.AddButton("x+8 w100", "Check All")
    g_BtnAll.OnEvent("Click", (*) => SetAllChecks(lv, true))

    g_BtnNone   := g_MainGui.AddButton("x+8 w100", "Uncheck All")
    g_BtnNone.OnEvent("Click", (*) => SetAllChecks(lv, false))

    g_BtnHelp   := g_MainGui.AddButton("x+8 w80", "Help")
    g_BtnHelp.OnEvent("Click", (*) => ShowHelp())

    g_BtnCancel := g_MainGui.AddButton("x+8 w80", "Cancel")
    g_BtnCancel.OnEvent("Click", (*) => ExitApp())   ; exit so any deferred self-update runs

    g_StatusBar := g_MainGui.AddStatusBar()
    g_StatusBar.SetText(" Ready.")

    g_MainGui.Show("w716")
}

SetAllChecks(lv, state) {
    loop lv.GetCount()
        lv.Modify(A_Index, state ? "Check" : "-Check")
}

; ── Resize handler: stretch ListView both ways, reposition buttons ────────────
GuiResize(thisGui, minMax, width, height) {
    global g_ListView, g_BtnUpdate, g_BtnAll, g_BtnNone, g_BtnCancel, g_BtnHelp
    global g_ListViewY, g_StatusBar
    if minMax = -1 || g_ListView = ""  ; minimized or not ready
        return

    btnH      := 30    ; button height
    btnGap    := 8     ; gap between buttons
    marginX   := 20    ; left/right margin
    aboveBtn  := 10    ; gap between ListView bottom and buttons
    belowBtn  := 10    ; gap between buttons and status bar

    ; Measure status bar height dynamically (varies by DPI/theme)
    sbRect := Buffer(16, 0)
    DllCall("GetClientRect", "Ptr", g_StatusBar.Hwnd, "Ptr", sbRect)
    statusH := NumGet(sbRect, 12, "Int")  ; RECT.bottom = height
    if statusH < 18
        statusH := 18   ; sanity floor

    ; btnY: where the button row sits — measured from top of client area
    btnY := height - statusH - belowBtn - btnH

    ; ListView fills from its fixed top position down to just above buttons
    newLvWidth  := width - (marginX * 2)
    newLvHeight := btnY - aboveBtn - g_ListViewY

    g_ListView.Move(,, newLvWidth, newLvHeight)
    g_ListView.ModifyCol(3, newLvWidth - 20 - 110 - 4)  ; -4 for scrollbar gap

    ; Reposition buttons flush below the ListView
    btnWidths := [120, 100, 100, 80, 80]
    btns      := [g_BtnUpdate, g_BtnAll, g_BtnNone, g_BtnHelp, g_BtnCancel]
    xPos := marginX
    for i, btn in btns {
        btn.Move(xPos, btnY, btnWidths[i], btnH)
        xPos += btnWidths[i] + btnGap
    }
}

; ── Minimum window size enforcement ──────────────────────────────────────────
WM_GETMINMAXINFO(wParam, lParam, msg, hwnd) {
    global g_MainGui
    if !g_MainGui || hwnd != g_MainGui.Hwnd
        return
    ; MINMAXINFO struct offset 24 = ptMinTrackSize.x (min width)
    ;                        offset 28 = ptMinTrackSize.y (min height)
    NumPut("Int", 716, lParam, 24)  ; minimum width
    NumPut("Int", 400, lParam, 28)  ; minimum height
}

; ── Perform update ────────────────────────────────────────────────────────────
DoUpdate(lv) {
    global g_StatusBar, g_LatestVer, g_TempExe, g_BtnCancel
    ; Count checked rows for confirmation prompt
    checkedCount := 0
    row := 0
    loop {
        row := lv.GetNext(row, "Checked")
        if !row
            break
        checkedCount++
    }
    if checkedCount = 0 {
        MsgBox "Nothing checked.", "AHK Portable Updater", "Iconi"
        return
    }

    ; Confirm
    if MsgBox("Replace " checkedCount " file(s) with v" g_LatestVer "?`n`n"
              "Their filenames will be preserved.",
              "Confirm Update", "YesNo Icon!") != "Yes"
        return

    ; Download ZIP — skip only if the cached exe is already the right version
    needDownload := true
    if FileExist(g_TempExe) {
        cachedVer := ReadExeVersionField(g_TempExe, "ProductVersion")
        if VerCompare(cachedVer, g_LatestVer) = 0
            needDownload := false
    }
    if needDownload {
        if !DownloadAndExtract()
            return
    }

    ; Replace each EXE in place (keep filename).
    ; Iterate rows in reverse so deletions don't shift row numbers.
    ok := 0
    fail := 0
    selfQueued := false
    rowNums := []
    row := 0
    loop {
        row := lv.GetNext(row, "Checked")
        if !row
            break
        rowNums.Push(row)
    }
    loop rowNums.Length {
        rowNum := rowNums[rowNums.Length - A_Index + 1]  ; reverse order
        path   := lv.GetText(rowNum, 3)
        ; The EXE running this script is locked, so copy it after the script exits.
        if path = A_AhkPath {
            g_DeferredCopies.Push({src: g_TempExe, dest: path})
            lv.Delete(rowNum)
            selfQueued := true
            ok++
            continue
        }
        try {
            FileCopy g_TempExe, path, true
            lv.Delete(rowNum)   ; remove from list on success
            ok++
        } catch as e {
            fail++
            MsgBox "Failed to replace:`n" path "`n`nError: " e.Message,
                   "Update Error", "Iconx"
        }
    }

    g_StatusBar.SetText(" Done.  Updated: " ok "   Failed: " fail)
    remaining := lv.GetCount()
    summary := "Update complete.`n`nSucceeded: " ok "`nFailed:    " fail
    if remaining > 0
        summary .= "`n`n" remaining " item(s) remain (unchecked or in-use)."
    if selfQueued {
        SplitPath A_AhkPath, &selfName
        summary .= "`n`nThis tool's own EXE (" selfName ") will be replaced a moment after you click Done."
    }
    MsgBox summary, "AHK Portable Updater", "Iconi"
    ; Rename Cancel → Done now that the job is finished
    g_BtnCancel.Text := "Done"
}

DownloadAndExtract() {
    global g_StatusBar, g_ExeUrl, g_TempExe
    zipPath := TEMP_DIR "\AutoHotkey_latest.zip"
    DirCreate TEMP_DIR

    g_StatusBar.SetText(" Downloading " g_ExeUrl " …")

    ; Download ZIP
    try {
        Download g_ExeUrl, zipPath
    } catch as e {
        MsgBox "Download failed:`n" e.Message, "AHK Portable Updater", "Iconx"
        return false
    }

    ; Extract AutoHotkey64.exe from the ZIP using PowerShell
    g_StatusBar.SetText(" Extracting AutoHotkey64.exe …")
    psCmd := 'Expand-Archive -LiteralPath "' zipPath '" -DestinationPath "' TEMP_DIR '" -Force'
    RunWait 'powershell.exe -NoProfile -Command "' psCmd '"',, "Hide"

    ; The zip contains  v2.x.x\AutoHotkey64.exe  or directly AutoHotkey64.exe
    ; Search for it under TEMP_DIR
    found := ""
    loop files, TEMP_DIR "\*.exe", "R" {
        if A_LoopFileName = "AutoHotkey64.exe" {
            found := A_LoopFileFullPath
            break
        }
    }
    if !found {
        MsgBox "Could not find AutoHotkey64.exe in the extracted ZIP contents at:`n" TEMP_DIR,
               "AHK Portable Updater", "Iconx"
        return false
    }

    ; Move to expected location
    if found != g_TempExe
        FileMove found, g_TempExe, true

    g_StatusBar.SetText(" Download complete.")
    return true
}

; ── Deferred self-update ──────────────────────────────────────────────────────
; Runs when the script exits.  A hidden PowerShell waits for this process to
; end, then copies the new EXE over the old one.
RunDeferredCopies(*) {
    if g_DeferredCopies.Length = 0
        return
    pid := DllCall("GetCurrentProcessId")
    ps := "Wait-Process -Id " pid " -Timeout 30 -ErrorAction SilentlyContinue; "
    for c in g_DeferredCopies {
        ps .= "for($i=0;$i -lt 10;$i++){try{Copy-Item -LiteralPath '" PsQuote(c.src)
            .  "' -Destination '" PsQuote(c.dest) "' -Force -ErrorAction Stop;break}catch{Start-Sleep -Milliseconds 500}}; "
    }
    try Run('powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "' ps '"',, "Hide")
}

PsQuote(s) => StrReplace(s, "'", "''")   ; escape for a single-quoted PowerShell string

; ── Status splash (pre-GUI) ────────────────────────────────────────────────────
ShowStatus(msg) {
    ToolTip msg
    Sleep 50
    ToolTip
}

; ── File version helpers ───────────────────────────────────────────────────────

; Returns a specific field from a file's VERSIONINFO resource.
; field: "FileDescription", "FileVersion", "ProductName", etc.
ReadExeVersionField(filePath, field) {
    size := DllCall("version.dll\GetFileVersionInfoSizeW", "Str", filePath, "Ptr", 0, "UInt")
    if !size
        return ""
    buf := Buffer(size)
    if !DllCall("version.dll\GetFileVersionInfoW", "Str", filePath, "UInt", 0, "UInt", size, "Ptr", buf)
        return ""
    ; Try common language/codepage combos
    for langcp in ["040904b0", "040904E4", "04090000"] {
        pVal := 0, cbVal := 0
        if DllCall("version.dll\VerQueryValueW", "Ptr", buf,
                   "Str", "\StringFileInfo\" langcp "\" field,
                   "Ptr*", &pVal, "UInt*", &cbVal, "Int") && cbVal
            return StrGet(pVal, "UTF-16")
    }
    return ""
}

; Compare two version strings "a.b.c.d"  returns -1 / 0 / +1
VerCompare(v1, v2) {
    ; Strip any leading "v" from either string
    v1 := (SubStr(v1, 1, 1) = "v") ? SubStr(v1, 2) : v1
    v2 := (SubStr(v2, 1, 1) = "v") ? SubStr(v2, 2) : v2
    p1 := StrSplit(v1, "."), p2 := StrSplit(v2, ".")
    loop max(p1.Length, p2.Length) {
        s1 := (A_Index <= p1.Length) ? p1[A_Index] : "0"
        s2 := (A_Index <= p2.Length) ? p2[A_Index] : "0"
        n1 := IsInteger(s1) ? Integer(s1) : 0
        n2 := IsInteger(s2) ? Integer(s2) : 0
        if n1 < n2
            return -1
        if n1 > n2
            return  1
    }
    return 0
}
