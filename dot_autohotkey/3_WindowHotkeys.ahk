#Requires AutoHotkey v2.0+
#SingleInstance
#NoTrayIcon

; Win+Q closes the active window the way Alt+F4 does (WM_SYSCOMMAND / SC_CLOSE).
; Skipped on the desktop and taskbar, where Alt+F4 would open the Shut Down dialog.
#q::
{
    if WinActive("ahk_class Progman") || WinActive("ahk_class WorkerW") || WinActive("ahk_class Shell_TrayWnd") || WinActive("ahk_class Shell_SecondaryTrayWnd")
        return
    PostMessage 0x0112, 0xF060, , , "A"
}

; App launchers, as on Omarchy.
Brave := EnvGet("ProgramFiles") "\BraveSoftware\Brave-Browser\Application\brave.exe"

; When Brave is already running, the process Run starts hands off to it and exits,
; and Windows won't let the running Brave take the foreground. So wait for the new
; window and activate it from here: AutoHotkey may, having just received the hotkey.
; Maximized, as Brave opens --app windows at their default or remembered size.
RunBrave(args) {
    before := Map()
    for hwnd in WinGetList("ahk_exe brave.exe")
        before[hwnd] := true
    Run '"' Brave '" ' args
    deadline := A_TickCount + 5000
    while A_TickCount < deadline {
        for hwnd in WinGetList("ahk_exe brave.exe")
            if !before.Has(hwnd) && WinGetTitle(hwnd) != "" {
                WinActivate hwnd
                WinMaximize hwnd
                return
            }
        Sleep 50
    }
}

; Win+Shift+Enter: new browser window
#+Enter::RunBrave("--new-window")

; Win+Shift+A: Claude as a webapp (an --app window, as Omarchy's webapps are)
#+a::RunBrave("--app=https://claude.ai")
