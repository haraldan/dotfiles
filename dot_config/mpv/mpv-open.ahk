#Requires AutoHotkey v2.0+
#SingleInstance Off
#NoTrayIcon

; Open a file in the running mpv, replacing what's playing, or start mpv.
;
; The Windows counterpart of ~/.local/bin/mpv-open. Shares its pipe with
; stashplay.ps1 (stash-plugins repo), so both reuse the same window.
; AutoHotkey because PowerShell takes over half a second to start.
;
; Compiled to mpv-open.exe by run_onchange_set-mpv-open-command.ps1.tmpl.
; Windows shows the description as the app's name.
;@Ahk2Exe-SetDescription MPV Player
;@Ahk2Exe-SetName mpv-open

MpvExe := "C:\Program Files\MPV Player\mpv.exe"
MpvPipe := "\\.\pipe\mpv-stashplay"

if A_Args.Length != 1
    ExitApp 1
path := A_Args[1]

if !LoadInRunning(path)
    Run '"' MpvExe '" "' path '" --player-operation-mode=pseudo-gui --input-ipc-server=' MpvPipe

LoadInRunning(path) {
    static ERROR_PIPE_BUSY := 231
    deadline := A_TickCount + 1000
    loop {
        try {
            pipe := FileOpen(MpvPipe, "w", "UTF-8-RAW")
            break
        } catch OSError as e {
            ; Busy means mpv is there but serving another client; anything else, no mpv
            if e.Number != ERROR_PIPE_BUSY || A_TickCount > deadline
                return false
            Sleep 20
        }
    }
    ; mpv's JSON IPC: one command per line. Windows paths can't contain quotes,
    ; so backslashes are all there is to escape.
    pipe.Write('{"command":["loadfile","' StrReplace(path, "\", "\\") '","replace"]}`n')
    pipe.Close()
    return true
}
