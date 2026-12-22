; Win + Alt + Arrow Up/Down -> Page Up/Down
#!Up::Send {PgUp}
#!Down::Send {PgDn}

; Alt + Space -> Left Click
!Space::Click

; Ctrl + Win + Z -> copy the path of the newest screenshot
^#z::CopyLatestScreenshot()

; Ctrl + Win + W -> paste the path of the newest screenshot (it stays on the clipboard)
^#w::
    if CopyLatestScreenshot() {
        ; Let go of the hotkey first, so the app sees a plain Ctrl+V
        KeyWait, w
        KeyWait, LWin
        KeyWait, RWin
        KeyWait, Ctrl
        Send ^v
    }
return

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
