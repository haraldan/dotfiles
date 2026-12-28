-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Omarchy default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Or disable only bindings for Omarchy's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- omarchy_preinstalled_bindings = false

-- None of Omarchy's default bindings: every binding is in hypr/bindings.lua,
-- which loads Omarchy's media keys itself.
omarchy_default_bindings = false
--
-- Disable Omarchy's default touchpad gestures. Add your own in hypr/input.lua.
-- omarchy_default_gestures = false

-- Load Omarchy defaults.
require("default.hypr.omarchy")

-- Global workspaces instead of Omarchy's per-monitor blocks (each monitor its own
-- 1-10, as 1-10, 11-20, ...): Super+1 is workspace 1 wherever it is, and the
-- hyprmoncfg profiles pin workspaces to monitors. Omarchy re-sorts workspaces
-- into blocks on start, config reload and monitor changes through
-- o.workspaces.reconcile, and has no setting for it, so this turns that off.
-- The bindings in hypr/bindings.lua use plain workspace ids.
o.workspaces.reconcile = function() end

-- Personal overrides of Omarchy commands live in ~/.local/lib/omarchy-overrides.
-- Omarchy puts its own bin dir first on PATH, so put the overrides ahead of it.
do
  local overrides = os.getenv("HOME") .. "/.local/lib/omarchy-overrides"
  local omarchy_bin = (os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/bin"
  local path = { overrides, omarchy_bin }
  for entry in (os.getenv("PATH") or "/usr/local/bin:/usr/bin"):gmatch("[^:]+") do
    if entry ~= overrides and entry ~= omarchy_bin then table.insert(path, entry) end
  end
  hl.env("PATH", table.concat(path, ":"))
end

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- Gwenview pops up floating with no transparency, same as Omarchy does for its own viewer (Omaview).
o.window("^(org.kde.gwenview)$", { tag = "+floating-window" })
o.window("^(org.kde.gwenview)$", { tag = "-default-opacity" })
o.window("^(org.kde.gwenview)$", { opacity = "1 1" })

-- mpv floats centered at 875x600, as Omarchy did before 4.6.0 dropped it from its
-- floating-window list (Omaview took over as the player there).
o.window("^(mpv)$", { tag = "+floating-window" })

-- Jellyfin Desktop opens full width (as Super+F), however it is started.
o.window("^(org.jellyfin.JellyfinDesktop)$", { maximize = true })

-- Don't let AnyDesk grab Super & co; keep Hyprland bindings working while it's focused.
o.window("^(anydesk)$", { no_shortcuts_inhibit = true })

-- Added by hyprmoncfg: its generated monitor rules load last, so nothing before this can override the applied layout.
do local path = os.getenv("HOME") .. "/.config/hypr/hyprmoncfg-monitors.lua"; local file = io.open(path, "r"); if file then file:close(); dofile(path) end end
