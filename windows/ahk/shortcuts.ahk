; Win + Alt + Arrow Up/Down -> Page Up/Down
#!Up::Send {PgUp}
#!Down::Send {PgDn}

; Alt + Space -> Left Click
!Space::Click

; Win + Q -> copy the path of the newest screenshot (Windows Search is still on Win + S)
#q::CopyLatestScreenshot()

; Shift + Win + Q -> paste the path of the newest screenshot (it stays on the clipboard)
+#q::
    if CopyLatestScreenshot() {
        ; Let go of the hotkey first, so the app sees a plain paste
        while KeyDown("q") || KeyDown("LWin") || KeyDown("RWin") || KeyDown("Shift")
            Sleep, 10
        ; Windows Terminal may not have Ctrl+V bound to paste; Shift+Insert is by default
        if WinActive("ahk_exe WindowsTerminal.exe")
            Send +{Insert}
        else
            Send ^v
    }
return

; Held on the keyboard, or as far as Windows is concerned (e.g. remapped or simulated keys)
KeyDown(key) {
    return GetKeyState(key, "P") || GetKeyState(key)
}

CopyLatestScreenshot() {
    path := LatestScreenshot()
    if (path = "") {
        ToolTip, No screenshots found
    } else {
        Clipboard := path
        ToolTip, Copied %path%
    }
    SetTimer, HideToolTip, -1500
    return path != ""
}

HideToolTip:
    ToolTip
return

LatestScreenshot() {
    ; shell:Screenshots follows wherever Windows saves them (e.g. a moved Pictures folder)
    dir := ComObjCreate("Shell.Application").NameSpace("shell:Screenshots").Self.Path
    newest := "", newestTime := ""
    Loop, Files, %dir%\*.*, F
    {
        if A_LoopFileExt not in png,jpg,jpeg
            continue
        if (A_LoopFileTimeModified > newestTime) {
            newestTime := A_LoopFileTimeModified
            newest := A_LoopFileLongPath
        }
    }
    return newest
}
