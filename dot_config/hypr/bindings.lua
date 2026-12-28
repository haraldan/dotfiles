-- Every keybinding. Omarchy's default bindings are off (omarchy_default_bindings
-- in hyprland.lua): only what is bound here exists, apart from Omarchy's media
-- keys, which are loaded whole below.
--
-- See current bindings and descriptions:
--   omarchy menu keybindings --print
--
-- Omarchy's defaults, to copy from: $OMARCHY_PATH/default/hypr/bindings/

-- ---------------------------------------------------------------------------
-- Hardware keys
-- ---------------------------------------------------------------------------

-- Volume, brightness, keyboard backlight, touchpad and media keys, kept as
-- Omarchy maintains them.
require("default.hypr.bindings.media")

-- Not Shift+Mute (switch audio output).
hl.unbind("SHIFT + XF86AudioMute")

-- Volume keys step by 2% instead of 5% (Alt + key still steps by 1%).
hl.unbind("XF86AudioRaiseVolume")
hl.unbind("XF86AudioLowerVolume")
o.bind("XF86AudioRaiseVolume", "Volume up", "omarchy-audio-output-volume +2", { locked = true, repeating = true })
o.bind("XF86AudioLowerVolume", "Volume down", "omarchy-audio-output-volume -2", { locked = true, repeating = true })

-- Lid (from Omarchy's utilities.lua). The power button shuts down, closing apps first.
o.bind("XF86PowerOff", "Shut down", "omarchy-system shutdown", { locked = true })
o.bind("switch:on:Lid Switch", nil, "omarchy-system-lid-close", { locked = true })
o.bind("switch:off:Lid Switch", nil, "omarchy-system-lid-open", { locked = true })

-- Switch keyboard layout with Left Ctrl + Left Shift, pressed in either order.
-- Done here rather than with xkb's grp:lctrl_lshift_toggle, which clashes with
-- shift:both_capslock over Left Shift. The layout switches once both keys are
-- released, and only if no other key was pressed since the first of them went
-- down, so Ctrl+Shift+<key> shortcuts in apps keep the current layout and the
-- keys still reach apps. A key event hook rather than release binds: since
-- Hyprland 0.57 a bind on Shift_L or Control_L always includes the key's own
-- modifier, and release binds for the combination never fire.
do
  local LCTRL, LSHIFT = 37, 50 -- xkb keycodes
  local down, other_key, both = {}, false, false

  hl.on("input.keyboard.key", function(code, _, pressed)
    pressed = pressed == 1 or pressed == true
    if code == LCTRL or code == LSHIFT then
      down[code] = pressed or nil
      if pressed then
        both = both or (down[LCTRL] and down[LSHIFT] and not other_key) or false
      elseif not down[LCTRL] and not down[LSHIFT] then
        if both and not other_key then
          hl.exec_cmd("hyprctl switchxkblayout all next")
        end
        both, other_key = false, false
      end
    elseif pressed and (down[LCTRL] or down[LSHIFT]) then
      other_key = true
    end
  end)
end

-- Disable middle click
hl.bind("mouse:274", function() end, { description = "Disable middle click" })

-- ---------------------------------------------------------------------------
-- Windows
-- ---------------------------------------------------------------------------

o.bind("SUPER + T", "Toggle window floating/tiling", hl.dsp.window.float({ action = "toggle" }))

-- Super+F: full width, Super+Shift+F: full screen.
o.bind("SUPER + F", "Full width", hl.dsp.window.fullscreen({ mode = "maximized" }))
o.bind("SUPER + SHIFT + F", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))

-- Focus with Super+hjkl or arrows, swap with Super+Shift+hjkl or arrows.
local directions = {
  { vim = "H", arrow = "LEFT", dir = "l", focus = "Focus on left window", swap = "Swap window to the left" },
  { vim = "J", arrow = "DOWN", dir = "d", focus = "Focus on below window", swap = "Swap window down" },
  { vim = "K", arrow = "UP", dir = "u", focus = "Focus on above window", swap = "Swap window up" },
  { vim = "L", arrow = "RIGHT", dir = "r", focus = "Focus on right window", swap = "Swap window to the right" },
}
for _, d in ipairs(directions) do
  for _, key in ipairs({ d.vim, d.arrow }) do
    o.bind("SUPER + " .. key, d.focus, hl.dsp.focus({ direction = d.dir }))
    o.bind("SUPER + SHIFT + " .. key, d.swap, hl.dsp.window.swap({ direction = d.dir }))
  end
end

o.bind("SUPER + ALT + J", "Toggle window split", hl.dsp.layout("togglesplit"))
o.bind("SUPER + ALT + L", "Toggle workspace layout", "omarchy-hyprland-workspace-layout-toggle")
o.bind("XF86Display", "Cycle workspace layout", "omarchy-hyprland-workspace-layout-toggle")

-- Alt+Tab cycles windows. Going backwards lowers the window it leaves instead of
-- raising the one it lands on: bring_to_top moves the active window to the end
-- of the same list cycle_next walks, so a raise there ping-pongs.
o.bind("ALT + SHIFT + TAB", "Reveal active window on top", hl.dsp.window.alter_zorder({ mode = "bottom" }))
o.bind("ALT + TAB", "Focus on next window", hl.dsp.window.cycle_next())
o.bind("ALT + SHIFT + TAB", "Focus on previous window", hl.dsp.window.cycle_next({ next = false }))
o.bind("ALT + TAB", "Reveal active window on top", hl.dsp.window.bring_to_top())

-- Resize with Super+-/= (code:20/21): Alt for a little, Ctrl for a lot.
-- Super+Shift+-/= resize the height.
for _, size in ipairs({
  { mods = "", step = 100, label = "" },
  { mods = "ALT + ", step = 25, label = " a little" },
  { mods = "CTRL + ", step = 300, label = " a lot" },
}) do
  local mods, step, label = size.mods, size.step, size.label
  o.bind("SUPER + " .. mods .. "code:20", "Expand window left" .. label, hl.dsp.window.resize({ x = -step, y = 0, relative = true }))
  o.bind("SUPER + " .. mods .. "code:21", "Shrink window left" .. label, hl.dsp.window.resize({ x = step, y = 0, relative = true }))
end
o.bind("SUPER + SHIFT + code:20", "Shrink window up", hl.dsp.window.resize({ x = 0, y = -100, relative = true }))
o.bind("SUPER + SHIFT + code:21", "Expand window down", hl.dsp.window.resize({ x = 0, y = 100, relative = true }))

o.bind("SUPER + mouse:272", "Move window", hl.dsp.window.drag(), { mouse = true })
o.bind("SUPER + mouse:273", "Resize window", hl.dsp.window.resize(), { mouse = true })

-- Double-clicking the top of a tiled window toggles maximize like Super+F.
-- RDP windows are skipped, since their top is the remote desktop's content.
do
  local fullscreen_mode = 2
  local bar_height = 36
  local double_click_ms = 250
  local first_click = nil

  -- The Lua API has no stacking order, so assume a floating window is on top.
  local function window_under_cursor(cursor)
    local target = nil
    for _, window in ipairs(hl.get_windows({ mapped = true })) do
      local workspace = window.workspace
      if window.visible and workspace and workspace.visible
        and cursor.x >= window.at.x and cursor.x < window.at.x + window.size.x
        and cursor.y >= window.at.y and cursor.y < window.at.y + window.size.y then
        if window.floating then
          return nil
        end
        if not target or workspace.special then
          target = workspace.fullscreen_window or window
        end
      end
    end
    return target
  end

  hl.bind("mouse:272", function()
    local cursor = hl.get_cursor_pos()
    local window = cursor and window_under_cursor(cursor)
    if not window or window.class == "xfreerdp" or window.fullscreen == fullscreen_mode
      or cursor.y < window.at.y or cursor.y > window.at.y + bar_height then
      first_click = nil
      return
    end

    if first_click == window.address then
      first_click = nil
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", window = "address:" .. window.address }))
      return
    end

    first_click = window.address
    hl.timer(function() first_click = nil end, { timeout = double_click_ms, type = "oneshot" })
  end, { non_consuming = true, description = "Toggle maximize on top bar double-click" })
end

-- ---------------------------------------------------------------------------
-- Workspaces
-- ---------------------------------------------------------------------------

-- Global workspaces 1-10, not Omarchy's per-monitor ones (see hyprland.lua):
-- Super+3 is workspace 3 on whichever monitor holds it.
for workspace = 1, 10 do
  local key = "code:" .. tostring(workspace + 9)
  local id = tostring(workspace)
  o.bind("SUPER + " .. key, "Switch to workspace " .. workspace, hl.dsp.focus({ workspace = id }))
  o.bind("SUPER + SHIFT + " .. key, "Move window to workspace " .. workspace, hl.dsp.window.move({ workspace = id, follow = true }))
end

-- Super+N/P (and Super+Tab/Super+Shift+Tab): next/previous workspace.
o.bind("SUPER + N", "Next workspace", hl.dsp.focus({ workspace = "e+1" }))
o.bind("SUPER + P", "Previous workspace", hl.dsp.focus({ workspace = "e-1" }))
o.bind("SUPER + TAB", "Next workspace", hl.dsp.focus({ workspace = "m+1" }))
o.bind("SUPER + SHIFT + TAB", "Previous workspace", hl.dsp.focus({ workspace = "m-1" }))
o.bind("SUPER + CTRL + TAB", "Former workspace", hl.dsp.focus({ workspace = "previous_per_monitor" }))

-- Scratchpad: Super+S shows it, Super+Shift+S moves the window there.
o.bind("SUPER + S", "Toggle scratchpad", hl.dsp.workspace.toggle_special("scratchpad"))
o.bind("SUPER + SHIFT + S", "Move window to scratchpad", hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }))

-- Quake console on Super+` (code:49).
o.bind("SUPER + code:49", "Toggle Quake console", hl.dsp.workspace.toggle_special("qconsole"))
o.bind("SUPER + SHIFT + code:49", "Move window to Quake console", hl.dsp.window.move({ workspace = "special:qconsole", follow = false }))

-- ---------------------------------------------------------------------------
-- Apps
-- ---------------------------------------------------------------------------

-- Herdr on Super+Enter, the plain terminal on Super+Ctrl+Enter.
o.bind("SUPER + RETURN", "Herdr", { omarchy = "terminal-herdr" })
o.bind("SUPER + CTRL + RETURN", "Terminal", o.launch_terminal())
o.bind("SUPER + SHIFT + RETURN", "Browser", { omarchy = "browser" })
o.bind("SUPER + SHIFT + B", "Browser", { omarchy = "browser" })

-- Super+E: Dolphin as the file manager, Super+Shift+E: Yazi.
o.bind("SUPER + E", "File manager", { launch = "dolphin --new-window" })
o.bind("SUPER + SHIFT + E", "Yazi", { tui = "yazi" })

o.bind("SUPER + A", "Agent", "omarchy-agent --pick")
-- Through its launcher entry, which starts it windowed.
o.bind("SUPER + SHIFT + V", "Jellyfin", { launch = "org.jellyfin.JellyfinDesktop.desktop" })

-- Web apps.
o.bind("SUPER + SHIFT + W", "WhatsApp", { webapp = "https://web.whatsapp.com/", focus = true })
o.bind("SUPER + SHIFT + A", "Claude", { webapp = "https://claude.ai" })
o.bind("SUPER + SHIFT + G", "Email", { webapp = "https://mail.google.com" })
o.bind("SUPER + SHIFT + C", "Calendar", { webapp = "https://calendar.google.com/" })
o.bind("SUPER + SHIFT + R", "GitHub", { webapp = "https://github.com/haraldan?tab=repositories" })
o.bind("SUPER + SHIFT + T", "Telegram", { webapp = "https://web.telegram.org" })

-- ---------------------------------------------------------------------------
-- Omarchy shell
-- ---------------------------------------------------------------------------

o.bind("SUPER + SPACE", "Omarchy menu", { menu = "root" })
-- Apps as a list in the menu instead of the dock's grid.
o.bind("SUPER + ALT + SPACE", "Apps", { menu = "apps" })
o.bind("SUPER + V", "Clipboard manager", { panel = "omarchy.clipboard" })
o.bind("SUPER + CTRL + L", "Lock system", "omarchy-system-lock")

o.bind("SUPER + ALT + K", "Keybindings", "omarchy-menu-keybindings")
o.bind("SUPER + ALT + T", "Tmux keybindings", "omarchy-menu-tmux-keybindings")

-- xkbcommon names the comma keysym "comma"; the upper-case "COMMA" does not match.
o.bind("SUPER + comma", "Dismiss, invoke, or focus last notification", { ipc = "notifications.act" })
o.bind("SUPER + SHIFT + comma", "Dismiss all notifications", { ipc = "notifications.dismissAll" })
o.bind("SUPER + CTRL + comma", "Control notifications with the keyboard", { ipc = "notifications.keyboard" })
o.bind("SUPER + ALT + comma", "Dismiss last notification", { ipc = "notifications.dismissOne" })

-- Capture: Print saves the whole screen, Alt+Print the focused window, both
-- straight to ~/Pictures/Screenshots. Super+Print opens Omarchy's screenshot
-- overlay (region, window or screen, with editing).
o.bind("PRINT", "Screenshot of the screen", "omarchy-capture-screenshot fullscreen save")
o.bind("ALT + PRINT", "Screenshot of the window", "$HOME/.local/bin/screenshot-window")
o.bind("SUPER + PRINT", "Screenshot", "omarchy-capture-screenshot")
o.bind("SUPER + ALT + code:34", "Make webcam overlay smaller", "omarchy-capture-webcam-resize smaller")
o.bind("SUPER + ALT + code:35", "Make webcam overlay larger", "omarchy-capture-webcam-resize larger")

-- Vim-style Ctrl navigation in shell layers, leaving plain letters for search:
-- Ctrl+H/J/K/L in the Omarchy menu act as Left/Down/Up/Right (back, down, up,
-- open), Ctrl+J/K in the clipboard manager as Down/Up. Bound only while the
-- layer is on screen.
local nav_keys = {
  ["omarchy-menu"] = { H = "Left", J = "Down", K = "Up", L = "Right" },
  ["omarchy-clipboard"] = { J = "Down", K = "Up" },
}
local nav_binds = {}
local preselect_shutdown = false

local function send_key(key)
  return function()
    hl.dispatch(hl.dsp.send_key_state({ mods = "", key = key, state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = "", key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

local function menu_open()
  return nav_binds["omarchy-menu"] ~= nil
end

hl.on("layer.opened", function(layer)
  local keys = nav_keys[layer.namespace]
  if not keys or nav_binds[layer.namespace] then
    return
  end

  local binds = {}
  for vim_key, key in pairs(keys) do
    table.insert(binds, hl.bind("CTRL + " .. vim_key, send_key(key), { repeating = true, description = "Navigate " .. key:lower() }))
  end
  nav_binds[layer.namespace] = binds

  if layer.namespace == "omarchy-menu" and preselect_shutdown then
    preselect_shutdown = false
    send_key("Up")()
  end
end)

hl.on("layer.closed", function(layer)
  local binds = nav_binds[layer.namespace]
  if binds then
    for _, keybind in ipairs(binds) do
      keybind:unbind()
    end
    nav_binds[layer.namespace] = nil
  end
end)

-- Super+Q closes the Omarchy menu or the clipboard manager when one is open
-- (they are shell overlays, not windows, so Hyprland's close does nothing to
-- them), and the focused window otherwise.
local close_layer = {
  ["omarchy-menu"] = "omarchy-menu close",
  ["omarchy-clipboard"] = "omarchy-shell -q shell hide omarchy.clipboard",
}
o.bind("SUPER + Q", "Close window", function()
  for namespace, command in pairs(close_layer) do
    if nav_binds[namespace] then
      hl.dispatch(hl.dsp.exec_cmd(command))
      return
    end
  end
  hl.dispatch(hl.dsp.window.close())
end)

-- Alt+F4 and Super+Escape open the system menu (lock, suspend, restart,
-- shutdown) with Shutdown already selected. The menu always opens on its first
-- row and Shutdown is the last, so one Up (which wraps) lands on it. If the
-- menu is already open, either key just closes it like the toggle does.
local function system_menu_on_shutdown()
  preselect_shutdown = not menu_open()
  hl.dispatch(hl.dsp.exec_cmd("omarchy-menu toggle system"))
end
o.bind("ALT + F4", "System menu", system_menu_on_shutdown)
o.bind("SUPER + ESCAPE", "System menu", system_menu_on_shutdown)
