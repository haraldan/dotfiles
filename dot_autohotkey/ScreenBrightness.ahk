#Requires AutoHotkey v2.0+
#SingleInstance Off
#NoTrayIcon                       ; shown later by ShowTrayIcon()
Persistent

; Screen brightness from the tray: scroll on the icon to move every screen by the
; same step, click it for a slider per screen. External screens go through
; DDC/CI, the laptop panel through WMI. Settings and per-screen rules are in
; ScreenBrightness.ini next to this script, reloaded when it is saved.
;
; ScreenBrightness.ahk --list prints the detected screens and exits.

CONFIG_FILE := A_ScriptDir "\ScreenBrightness.ini"
STATE_FILE := EnvGet("LOCALAPPDATA") "\ScreenBrightness\state.ini"
AHK_NOTIFYICON := 0x404           ; ID AutoHotkey gives its tray icon
IDLE_REREAD_MS := 15000           ; re-read levels on first use after this long
TRAY_DELAY_MS := 5000             ; show the tray icon this long after start, see ShowTrayIcon()

Config := {}
ConfigStamp := ""
Monitors := []                    ; detected screens, see ProbeScreen()
Targets := Map()                  ; per screen key: level before clamping to its limits
PendingSteps := 0                 ; scroll notches not applied yet
SliderPending := Map()            ; per screen key: slider level not applied yet
Applying := false
LastActivity := 0
Popup := ""
PopupControls := Map()            ; per screen key: drawn slider state
PopupTheme := {}
DragKey := ""                     ; key of the slider being dragged

if A_Args.Length && A_Args[1] = "--list" {
    LoadConfig()
    Discover()
    out := ""
    for mon in Monitors
        out .= Format("{}  [{} {}]  key {}  via {}  {}% (limits {}-{}{})`n", mon.name, mon.model, mon.instance,
            mon.key, mon.kind, mon.value, mon.min, mon.max, mon.HasOwnProp("points") ? ", reading corrected" : "")
    FileAppend(out != "" ? out : "No screens with brightness control found`n", "*")
    ExitApp()
}

CloseOtherInstances()
SetupTray()
CheckConfig()
SetTimer(CheckConfig, 2000)
OnMessage(0x7E, OnDisplayChange)      ; WM_DISPLAYCHANGE
OnMessage(0x218, OnPowerBroadcast)    ; WM_POWERBROADCAST
OnMessage(0x6, OnActivate)            ; WM_ACTIVATE
OnMessage(0x201, OnPopupMouseDown)    ; WM_LBUTTONDOWN
OnMessage(0x20A, OnPopupWheel)        ; WM_MOUSEWHEEL
SetTimer(ShowTrayIcon, -TRAY_DELAY_MS)

; Pass-through, so the hook never waits on a busy script
~WheelUp::OnWheel(1)
~WheelDown::OnWheel(-1)

; --- Setup -------------------------------------------------------------------

CloseOtherInstances() {
    DetectHiddenWindows(true)
    for hwnd in WinGetList(A_ScriptFullPath " ahk_class AutoHotkey")
        if hwnd != A_ScriptHwnd
            PostMessage(0x111, 65307, 0, , hwnd)   ; WM_COMMAND, ID_FILE_EXIT
}

; Windows puts the newest tray icon leftmost. Adding the icon only after the
; other scripts have added theirs at login keeps this one on the left.
ShowTrayIcon() {
    A_IconHidden := false
}

SetupTray() {
    icon := A_ScriptDir "\icons\monitor_white.ico"
    TraySetIcon(FileExist(icon) ? icon : A_WinDir "\System32\DisplaySwitch.exe")
    tray := A_TrayMenu
    tray.Delete()
    tray.Add("Brightness", ShowPopup)
    tray.Add("Open config", (*) => Run('"' CONFIG_FILE '"'))
    tray.Add()
    tray.Add("Reload", (*) => Reload())
    tray.Add("Exit", (*) => ExitApp())
    tray.Default := "Brightness"
    tray.ClickCount := 1
}

; --- Config ------------------------------------------------------------------

CheckConfig() {
    global ConfigStamp
    stamp := FileExist(CONFIG_FILE) ? FileGetTime(CONFIG_FILE) "/" FileGetSize(CONFIG_FILE) : ""
    if stamp == ConfigStamp && Config.HasOwnProp("step")
        return
    ConfigStamp := stamp
    LoadConfig()
    ClosePopup()
    Rediscover()
}

LoadConfig() {
    global Config
    cfg := {step: 5, min: 0, max: 100, rules: Map()}
    cfg.rules.CaseSense := "Off"
    try {
        if FileExist(CONFIG_FILE) {
            cfg.step := Max(1, ReadNumber("General", "step", 5))
            cfg.min := ReadNumber("General", "min", 0)
            cfg.max := ReadNumber("General", "max", 100)
            for section in StrSplit(IniRead(CONFIG_FILE), "`n") {
                if section = "" || section = "General"
                    continue
                rule := {}
                if IniRead(CONFIG_FILE, section, "min", "") != ""
                    rule.min := ReadNumber(section, "min", 0)
                if IniRead(CONFIG_FILE, section, "max", "") != ""
                    rule.max := ReadNumber(section, "max", 100)
                if (text := IniRead(CONFIG_FILE, section, "map", "")) != ""
                    rule.points := ParseMap(text, section)
                cfg.rules[section] := rule
            }
        }
    } catch as e {
        TrayTip(e.Message, "ScreenBrightness config error", "Iconx")
        if Config.HasOwnProp("step")
            return              ; keep the last good config
        cfg := {step: 5, min: 0, max: 100, rules: Map()}
    }
    Config := cfg
}

ReadNumber(section, key, default) {
    value := Trim(IniRead(CONFIG_FILE, section, key, default))
    if !IsNumber(value)
        throw Error("[" section "] " key " is not a number: " value)
    return Min(Max(Round(value), 0), 100)
}

; "0:0, 40:0, 100:30" -> [[0, 0], [40, 0], [100, 30]], pairs of set:reported
ParseMap(text, section) {
    points := []
    for pair in StrSplit(text, ",", " `t") {
        xy := StrSplit(pair, ":", " `t")
        if xy.Length != 2 || !IsNumber(xy[1]) || !IsNumber(xy[2])
            throw Error("[" section "] map: bad point '" pair "'")
        if points.Length && xy[1] <= points[points.Length][1]
            throw Error("[" section "] map: set values must increase")
        points.Push([Number(xy[1]), Number(xy[2])])
    }
    if points.Length < 2
        throw Error("[" section "] map needs at least two points")
    return points
}

ApplyRule(mon) {
    rule := Config.rules.Get(mon.name, "")
    if rule = ""
        rule := Config.rules.Get(mon.model, "")
    mon.min := rule != "" && rule.HasOwnProp("min") ? rule.min : Config.min
    mon.max := rule != "" && rule.HasOwnProp("max") ? rule.max : Config.max
    if mon.min > mon.max
        mon.min := mon.max
    if rule != "" && rule.HasOwnProp("points")
        mon.points := rule.points
}

; --- Reading correction ------------------------------------------------------

; What a screen with these points reports after being set to `set`
ReportedFor(points, set) {
    if set <= points[1][1]
        return points[1][2]
    loop points.Length - 1 {
        a := points[A_Index], b := points[A_Index + 1]
        if set <= b[1]
            return Round(a[2] + (set - a[1]) * (b[2] - a[2]) / (b[1] - a[1]))
    }
    return points[points.Length][2]
}

; The level a screen is really at, given what it reports. Several set values can
; report alike, so the last value written wins while it still agrees with the report.
ActualFor(points, reported, last, maxRaw) {
    if IsInteger(last) && ReportedFor(points, Integer(last)) = reported
        return Integer(last)
    best := 0, bestDiff := ""
    loop maxRaw + 1 {
        diff := Abs(ReportedFor(points, A_Index - 1) - reported)
        if bestDiff = "" || diff < bestDiff
            best := A_Index - 1, bestDiff := diff
    }
    return best
}

ReadState(key) {
    try return IniRead(STATE_FILE, "last", key, "")
    return ""
}

WriteState(key, raw) {
    SplitPath(STATE_FILE, , &dir)
    DirCreate(dir)
    IniWrite(raw, STATE_FILE, "last", key)
}

; --- Screen discovery --------------------------------------------------------

Discover() {
    global Monitors
    for mon in Monitors
        if mon.kind = "ddc"
            DllCall("dxva2\DestroyPhysicalMonitor", "ptr", mon.handle)
    found := []
    panels := WmiPanels()
    loop MonitorGetCount() {
        MonitorGet(A_Index, &left, &top, &right, &bottom)
        x := (left + right) // 2, y := (top + bottom) // 2
        hMon := DllCall("MonitorFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "uint", 2, "ptr")
        ids := DisplayIds(MonitorGetName(A_Index))

        count := 0
        DllCall("dxva2\GetNumberOfPhysicalMonitorsFromHMONITOR", "ptr", hMon, "uint*", &count)
        size := A_PtrSize + 256          ; PHYSICAL_MONITOR
        phys := Buffer(Max(count, 1) * size, 0)
        if !count || !DllCall("dxva2\GetPhysicalMonitorsFromHMONITOR", "ptr", hMon, "uint", count, "ptr", phys)
            count := 0

        loop Max(count, ids.Length) {
            handle := A_Index <= count ? NumGet(phys, (A_Index - 1) * size, "ptr") : 0
            id := A_Index <= ids.Length ? ids[A_Index] : {model: "", instance: ""}
            if (mon := ProbeScreen(handle, id, panels))
                found.Push(mon)
        }
    }
    Monitors := found
    UpdateTip()
}

; Model code and instance of each active screen on a display, from its device
; path \\?\DISPLAY#CVT0000#4&342b7c53&0&UID45383#{...}
DisplayIds(deviceName) {
    ids := [], all := []
    dd := Buffer(840, 0)                 ; DISPLAY_DEVICEW
    i := 0
    loop {
        NumPut("uint", dd.Size, dd, 0)
        if !DllCall("EnumDisplayDevicesW", "str", deviceName, "uint", i++, "ptr", dd, "uint", 1)
            break
        parts := StrSplit(StrGet(dd.Ptr + 328, "UTF-16"), "#")
        if parts.Length < 3
            continue
        id := {model: parts[2], instance: parts[3]}
        all.Push(id)
        if NumGet(dd, 324, "uint") & 1   ; DISPLAY_DEVICE_ACTIVE
            ids.Push(id)
    }
    return ids.Length ? ids : all
}

ProbeScreen(handle, id, panels) {
    edid := ReadEdid(id)
    mon := {model: id.model, instance: id.instance, handle: handle, kind: ""}
    mon.name := edid.name != "" ? edid.name : id.model != "" ? id.model : "Screen"
    mon.key := edid.serial != "" ? edid.serial : id.model "_" id.instance

    panel := panels.Get(StrUpper(id.model "\" id.instance), "")
    if panel != "" {
        mon.kind := "wmi", mon.wmiInstance := panel.instance, mon.maxRaw := 100
        raw := panel.level
        if handle
            DllCall("dxva2\DestroyPhysicalMonitor", "ptr", handle)
        mon.handle := 0
    } else if handle && DdcRead(handle, &raw, &maxRaw) {
        mon.kind := "ddc", mon.maxRaw := maxRaw
    } else {
        if handle
            DllCall("dxva2\DestroyPhysicalMonitor", "ptr", handle)
        return ""
    }

    ApplyRule(mon)
    if mon.HasOwnProp("points")
        raw := ActualFor(mon.points, raw, ReadState(mon.key), mon.maxRaw)
    mon.value := Round(raw * 100 / mon.maxRaw)

    ; Keep a remembered offset while the screen still sits where it was put
    if !Targets.Has(mon.key) || Clamp(Targets[mon.key], mon) != mon.value
        Targets[mon.key] := mon.value
    return mon
}

; Name and maker/product/serial from the EDID Windows keeps in the registry
ReadEdid(id) {
    info := {name: "", serial: ""}
    if id.model = ""
        return info
    try {
        hex := RegRead("HKLM\SYSTEM\CurrentControlSet\Enum\DISPLAY\" id.model "\" id.instance "\Device Parameters", "EDID")
    } catch {
        return info
    }
    if StrLen(hex) < 256
        return info
    byte := (i) => Integer("0x" SubStr(hex, i * 2 + 1, 2))
    info.serial := SubStr(hex, 17, 16)                     ; bytes 8-15
    for offset in [54, 72, 90, 108] {
        if byte(offset) = 0 && byte(offset + 1) = 0 && byte(offset + 3) = 0xFC {
            name := ""
            loop 13 {
                c := byte(offset + 4 + A_Index)
                if c = 0x0A
                    break
                name .= Chr(c)
            }
            info.name := Trim(name)
            break
        }
    }
    return info
}

; Laptop panels, keyed MODEL\INSTANCE
WmiPanels() {
    panels := Map()
    try {
        for o in ComObjGet("winmgmts:\\.\root\WMI").ExecQuery("SELECT InstanceName, CurrentBrightness FROM WmiMonitorBrightness WHERE Active=TRUE") {
            parts := StrSplit(RegExReplace(o.InstanceName, "_\d+$"), "\")
            if parts.Length >= 3
                panels[StrUpper(parts[2] "\" parts[3])] := {instance: o.InstanceName, level: o.CurrentBrightness}
        }
    }
    return panels
}

; --- Brightness I/O ----------------------------------------------------------

DdcRead(handle, &level, &maxLevel) {
    loop 2 {
        cur := 0, top := 0
        if DllCall("dxva2\GetVCPFeatureAndVCPFeatureReply", "ptr", handle, "uchar", 0x10, "ptr", 0, "uint*", &cur, "uint*", &top) && top > 0 {
            level := cur, maxLevel := top
            return true
        }
        Sleep(50)
    }
    return false
}

DdcWrite(handle, level) {
    loop 2 {
        if DllCall("dxva2\SetVCPFeature", "ptr", handle, "uchar", 0x10, "uint", level)
            return true
        Sleep(50)
    }
    return false
}

WmiWrite(instance, level) {
    try {
        for m in ComObjGet("winmgmts:\\.\root\WMI").ExecQuery("SELECT * FROM WmiMonitorBrightnessMethods WHERE Active=TRUE")
            if m.InstanceName = instance {
                m.WmiSetBrightness(0, level)
                return true
            }
    }
    return false
}

SetLevel(mon, level) {
    raw := Round(level * mon.maxRaw / 100)
    ok := mon.kind = "wmi" ? WmiWrite(mon.wmiInstance, raw) : DdcWrite(mon.handle, raw)
    if ok {
        mon.value := level
        if mon.HasOwnProp("points")
            WriteState(mon.key, raw)
    }
    return ok
}

Clamp(level, mon) => Min(Max(level, mon.min), mon.max)

FindMonitor(key) {
    for mon in Monitors
        if mon.key = key
            return mon
    return ""
}

; --- Applying changes --------------------------------------------------------

OnWheel(direction) {
    global PendingSteps
    if !MouseOverTrayIcon()
        return
    PendingSteps += direction
    SetTimer(ApplyPending, -1)
}

MouseOverTrayIcon() {
    rect := TrayIconRect()
    if !rect
        return false
    CoordMode("Mouse", "Screen")
    MouseGetPos(&x, &y)
    return x >= rect.left && y >= rect.top && x < rect.right && y < rect.bottom
}

TrayIconRect() {
    static id := Buffer(A_PtrSize = 8 ? 40 : 28, 0), rect := Buffer(16, 0)
    NumPut("uint", id.Size, id, 0)
    NumPut("ptr", A_ScriptHwnd, id, A_PtrSize)
    NumPut("uint", AHK_NOTIFYICON, id, A_PtrSize * 2)
    if DllCall("shell32\Shell_NotifyIconGetRect", "ptr", id, "ptr", rect, "int") != 0
        return ""
    return {left: NumGet(rect, 0, "int"), top: NumGet(rect, 4, "int"), right: NumGet(rect, 8, "int"), bottom: NumGet(rect, 12, "int")}
}

; Runs queued scroll notches and slider moves; new ones may queue up while it works
ApplyPending() {
    global PendingSteps, Applying, LastActivity
    if Applying {
        SetTimer(ApplyPending, -100)
        return
    }
    Applying := true
    try {
        ; Levels may have changed from the screens' own buttons since last time
        if A_TickCount - LastActivity > IDLE_REREAD_MS && Popup = ""
            Discover()
        while PendingSteps || SliderPending.Count {
            if PendingSteps {
                steps := PendingSteps, PendingSteps := 0
                ShiftAll(steps * Config.step)
                RefreshPopup()
            }
            if SliderPending.Count {
                pending := SliderPending.Clone(), SliderPending.Clear()
                for key, level in pending
                    if (mon := FindMonitor(key)) {
                        Targets[key] := level
                        if level != mon.value
                            SetLevel(mon, level)
                    }
            }
        }
    } finally {
        Applying := false
        LastActivity := A_TickCount
    }
    UpdateTip()
}

; Moves every screen by delta. Each keeps its level before clamping in Targets,
; so a screen held at a limit returns to its old offset on the way back.
ShiftAll(delta) {
    if !Monitors.Length
        return
    ; Once every screen is at its limit in this direction, stop moving the targets too
    moving := false
    for mon in Monitors
        if (delta > 0 ? mon.value < mon.max : mon.value > mon.min)
            moving := true
    if !moving
        return

    failed := false
    for mon in Monitors {
        Targets[mon.key] += delta
        level := Clamp(Targets[mon.key], mon)
        if level != mon.value && !SetLevel(mon, level)
            failed := true
    }
    if !failed
        return

    ; A screen went away or stopped answering: look again and catch up
    saved := Targets.Clone()
    Discover()
    for mon in Monitors {
        if saved.Has(mon.key)
            Targets[mon.key] := saved[mon.key]
        level := Clamp(Targets[mon.key], mon)
        if level != mon.value
            SetLevel(mon, level)
    }
}

Rediscover(*) {
    global Applying
    if Applying {
        SetTimer(Rediscover, -500)
        return
    }
    Applying := true
    try {
        Discover()
    } finally {
        Applying := false
    }
    RefreshPopup()
}

OnDisplayChange(*) {
    SetTimer(Rediscover, -3000)
}

OnPowerBroadcast(wParam, *) {
    if wParam = 0x7 || wParam = 0x12     ; PBT_APMRESUMESUSPEND, PBT_APMRESUMEAUTOMATIC
        SetTimer(Rediscover, -5000)
}

UpdateTip() {
    tip := ""
    for mon in Monitors
        tip .= (tip != "" ? "`n" : "") mon.name ": " mon.value "%"
    A_IconTip := tip != "" ? tip : "ScreenBrightness: no screens found"
}


; --- Slider popup ------------------------------------------------------------
; Sliders are drawn with GDI+ in the Windows 11 style (thin rounded track in the
; accent colour, round thumb), since AutoHotkey only has the classic slider.

ShowPopup(*) {
    global Popup, PopupTheme, LastActivity
    ClosePopup()
    Rediscover()
    GdipStart()
    PopupTheme := ReadTheme()
    t := PopupTheme
    sc := A_ScreenDPI / 96
    pad := Round(20 * sc), width := Round(300 * sc), sliderH := Round(32 * sc), pctW := Round(60 * sc)

    Popup := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale", "Screen brightness")
    Popup.BackColor := Format("{:06X}", t.bg)
    Popup.MarginX := pad, Popup.MarginY := Round(16 * sc)
    Popup.SetFont("s10 c" t.text, "Segoe UI")
    Popup.SetFont(, "Segoe UI Variable Text")
    Popup.OnEvent("Escape", ClosePopup)

    if !Monitors.Length
        Popup.AddText("w" width, "No screens with brightness control found")
    for mon in Monitors {
        y := A_Index > 1 ? " y+" Round(10 * sc) : ""
        Popup.AddText(Format("xm w{}{}", width - pctW, y), mon.name)
        label := Popup.AddText(Format("x+0 yp w{} Right c{}", pctW, t.sub), mon.value "%")
        pic := Popup.AddText(Format("xm y+{} w{} h{} 0xE", Round(2 * sc), width, sliderH))   ; SS_BITMAP
        s := {key: mon.key, pic: pic, label: label, w: width, h: sliderH, scale: sc,
              min: mon.min, max: mon.max, value: Clamp(mon.value, mon), active: false}
        PopupControls[mon.key] := s
        DrawSlider(s)
    }

    Popup.Show("Hide AutoSize")
    hwnd := Popup.Hwnd
    DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "uint", 33, "int*", 2, "uint", 4)       ; rounded corners
    DllCall("dwmapi\DwmSetWindowAttribute", "ptr", hwnd, "uint", 34, "uint*", t.border, "uint", 4) ; border colour
    Popup.GetPos(, , &w, &h)
    MonitorGetWorkArea(MonitorGetPrimary(), , , &right, &bottom)
    Popup.Show(Format("x{} y{}", right - w - Round(12 * sc), bottom - h - Round(12 * sc)))
    WinActivate(Popup)
    LastActivity := A_TickCount
}

; System light/dark mode and accent colours (ARGB for GDI+, BGR for DWM)
ReadTheme() {
    light := 0, accentLight := 0xFF4CC2FF, accentDark := 0xFF005FB8
    try light := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "SystemUsesLightTheme")
    try {
        ; Eight RGBA entries from lightest to darkest; 3 is the accent itself
        palette := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent", "AccentPalette")
        entry := (i) => 0xFF000000 | Integer("0x" SubStr(palette, i * 8 + 1, 6))
        accentLight := entry(1), accentDark := entry(4)
    }
    if light
        return {bg: 0xF3F3F3, text: "1A1A1A", sub: "5F5F5F", border: 0xE5E5E5,
                track: 0xFF8A8A8A, fill: accentDark, thumb: 0xFFFFFFFF, thumbEdge: 0xFFDCDCDC}
    return {bg: 0x2C2C2C, text: "FFFFFF", sub: "C8C8C8", border: 0x434343,
            track: 0xFF8B8B8B, fill: accentLight, thumb: 0xFF454545, thumbEdge: 0xFF3A3A3A}
}

GdipStart() {
    static token := 0
    if token
        return
    DllCall("LoadLibrary", "str", "gdiplus")
    input := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
    NumPut("uint", 1, input)
    DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", input, "ptr", 0)
}

DrawSlider(s) {
    t := PopupTheme, sc := s.scale
    bitmap := 0, g := 0, hbm := 0
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", s.w, "int", s.h, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &bitmap)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", bitmap, "ptr*", &g)
    DllCall("gdiplus\GdipSetSmoothingMode", "ptr", g, "int", 4)
    DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
    DllCall("gdiplus\GdipGraphicsClear", "ptr", g, "uint", 0xFF000000 | t.bg)

    r := 10 * sc, track := 4 * sc, cy := s.h / 2
    x0 := r, x1 := s.w - r
    frac := s.max > s.min ? (s.value - s.min) / (s.max - s.min) : 0
    tx := x0 + frac * (x1 - x0)
    Capsule(g, t.track, x0 - track / 2, cy - track / 2, x1 - x0 + track, track)
    Capsule(g, t.fill, x0 - track / 2, cy - track / 2, tx - x0 + track, track)
    Circle(g, t.thumbEdge, tx, cy, r)
    Circle(g, t.thumb, tx, cy, r - sc)
    Circle(g, t.fill, tx, cy, (s.active ? 7 : 5) * sc)

    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "ptr", bitmap, "ptr*", &hbm, "uint", 0xFF000000 | t.bg)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
    DllCall("gdiplus\GdipDisposeImage", "ptr", bitmap)

    old := SendMessage(0x172, 0, hbm, s.pic)                 ; STM_SETIMAGE
    if old
        DllCall("DeleteObject", "ptr", old)
    if SendMessage(0x173, 0, 0, s.pic) != hbm               ; the control kept a copy
        DllCall("DeleteObject", "ptr", hbm)
}

Circle(g, argb, cx, cy, r) {
    brush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "uint", argb, "ptr*", &brush)
    DllCall("gdiplus\GdipFillEllipse", "ptr", g, "ptr", brush, "float", cx - r, "float", cy - r, "float", 2 * r, "float", 2 * r)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", brush)
}

Capsule(g, argb, x, y, w, h) {
    brush := 0, r := h / 2
    DllCall("gdiplus\GdipCreateSolidFill", "uint", argb, "ptr*", &brush)
    DllCall("gdiplus\GdipFillEllipse", "ptr", g, "ptr", brush, "float", x, "float", y, "float", h, "float", h)
    DllCall("gdiplus\GdipFillEllipse", "ptr", g, "ptr", brush, "float", x + w - h, "float", y, "float", h, "float", h)
    if w > h
        DllCall("gdiplus\GdipFillRectangle", "ptr", g, "ptr", brush, "float", x + r, "float", y, "float", w - h, "float", h)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", brush)
}

; Slider under the mouse, if any
SliderAt() {
    CoordMode("Mouse", "Screen")
    MouseGetPos(&mx, &my)
    for key, s in PopupControls {
        rc := ControlRect(s.pic)
        if mx >= rc.left && mx < rc.right && my >= rc.top && my < rc.bottom
            return s
    }
    return ""
}

ControlRect(ctrl) {
    rc := Buffer(16, 0)
    DllCall("GetWindowRect", "ptr", ctrl.Hwnd, "ptr", rc)
    return {left: NumGet(rc, 0, "int"), top: NumGet(rc, 4, "int"), right: NumGet(rc, 8, "int"), bottom: NumGet(rc, 12, "int")}
}

InPopup(hwnd) => Popup != "" && DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr") = Popup.Hwnd

OnPopupMouseDown(wParam, lParam, msg, hwnd) {
    global DragKey
    if !InPopup(hwnd) || !(s := SliderAt())
        return
    DragKey := s.key
    s.active := true
    DragTick()
    SetTimer(DragTick, 15)
    return 0
}

; Follows the mouse while the button is held, so the value updates as you drag
DragTick() {
    global DragKey
    if Popup = "" || !PopupControls.Has(DragKey) {
        SetTimer(DragTick, 0), DragKey := ""
        return
    }
    s := PopupControls[DragKey]
    CoordMode("Mouse", "Screen")
    MouseGetPos(&mx)
    rc := ControlRect(s.pic), r := 10 * s.scale
    frac := Min(Max((mx - rc.left - r) / (rc.right - rc.left - 2 * r), 0), 1)
    SetSliderValue(s, Round(s.min + frac * (s.max - s.min)))
    if !GetKeyState("LButton") {
        SetTimer(DragTick, 0), DragKey := ""
        s.active := false
        DrawSlider(s)
    }
}

OnPopupWheel(wParam, lParam, msg, hwnd) {
    if Popup = "" || !WinActive(Popup) || !(s := SliderAt())
        return
    delta := (wParam >> 16) & 0xFFFF
    SetSliderValue(s, Min(Max(s.value + (delta < 0x8000 ? 1 : -1) * Config.step, s.min), s.max))
    return 0
}

SetSliderValue(s, value) {
    global LastActivity
    if value = s.value && !s.active
        return
    changed := value != s.value
    s.value := value
    s.label.Text := value "%"
    DrawSlider(s)
    if changed {
        SliderPending[s.key] := value
        LastActivity := A_TickCount
        SetTimer(ApplyPending, -1)
    }
}

RefreshPopup() {
    if Popup = ""
        return
    if PopupControls.Count != Monitors.Length {
        ClosePopup()
        return
    }
    for mon in Monitors {
        if !PopupControls.Has(mon.key) {
            ClosePopup()
            return
        }
        s := PopupControls[mon.key]
        if s.key = DragKey
            continue
        s.label.Text := mon.value "%"
        if (value := Clamp(mon.value, mon)) != s.value {
            s.value := value
            DrawSlider(s)
        }
    }
}

ClosePopup(*) {
    global Popup, DragKey
    SetTimer(DragTick, 0), DragKey := ""
    for key, s in PopupControls
        if (hbm := SendMessage(0x173, 0, 0, s.pic))          ; STM_GETIMAGE
            DllCall("DeleteObject", "ptr", hbm)
    if Popup != ""
        Popup.Destroy()
    Popup := ""
    PopupControls.Clear()
}

OnActivate(wParam, lParam, msg, hwnd) {
    if Popup != "" && hwnd = Popup.Hwnd && (wParam & 0xFFFF) = 0   ; WA_INACTIVE
        SetTimer(ClosePopup, -1)
}
