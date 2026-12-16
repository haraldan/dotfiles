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
