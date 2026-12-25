# Omarchy workarounds

Everything in these dotfiles that works around a bug or an unwanted default, rather than just
configuring a preference, plus my own additions that build on Omarchy internals (last section).
The post-update drift check (task 8 in
dot_config/omarchy/hooks/post-update.d/executable_drift-check) goes through it after every Omarchy
update. Repo only: listed in .chezmoiignore, never deployed.

Only the current state belongs here, no history. Adding a workaround: add an entry with the
upstream issue, if any, and a concrete "drop when". Dropping one: remove its entry in the same change.
Adding an addition: list what it relies on, concretely enough to diff against a new Omarchy.

## Waiting on an upstream Omarchy issue

### Lock screen blanks after 15 s instead of 5 s
- **Where:** dot_config/omarchy/plugins/daniel.lock (clone of omarchy.lock, one-line diff),
  set as the lock in dot_config/omarchy/private_shell.json.tmpl.
- **Why:** the lock screen's blank delay is hardcoded (idleMs in shell/plugins/lock/Service.qml).
- **Issue:** omacom/omarchy#15759 (setting request). Fix PRs: omacom/omarchy#15763,
  omacom/omarchy#16993 (configurable blank delay).
- **Drop when:** shell.json has a setting for the delay. Set it to 15 s, switch back to
  omarchy.lock and delete the clone.

### mpv launcher named mpv-player.desktop
- **Where:** dot_local/share/applications/mpv-player.desktop, dot_config/mimeapps.list.
- **Why:** default/omarchy/launcher.hides hides the mpv id from the app launcher, even for a
  user's own mpv.desktop.
- **Issue:** omacom/omarchy#11628. Fix PR: omacom/omarchy#21303 (keeps a user's own
  launcher visible when it replaces a hidden packaged one).
- **Drop when:** user desktop entries are no longer hidden, or mpv leaves launcher.hides.
  Rename back to mpv.desktop and update mimeapps.list.

### Bluetooth widget stays on the bar when the radio is off
- **Where:** dot_config/omarchy/plugins/daniel.bluetooth (clone of omarchy.bluetooth, Think
  only via .chezmoiignore).
- **Why:** on ThinkPads, turning Bluetooth off rfkill-blocks it, BlueZ drops the adapter and
  the stock widget hides itself, leaving no way to turn it back on from the bar.
- **Issue:** omacom/omarchy#12494. Fix PR: omacom/omarchy#12585.
- **Drop when:** the stock widget stays visible with no adapter and can turn it back on.

## Watching only (no workaround in the repo)

### Titlebar minimize button does nothing with the dock off
- **Issue:** omacom/omarchy#22044. Fix PR: omacom/omarchy#22047 (hides the button when the
  dock is off).
- **Check:** whether the button is gone from floating-window titlebars.

### omarchy-shell segfaults when monitors are removed
- **Why:** Quickshell crashes in QQuickItemPrivate::derefWindow when an output the bar is on
  disappears (docking with the lid closed, monitors dropping out on wake).
- **Issue:** omacom/omarchy#21625. Suspected fix: Qt 6.12.2.
- **Check:** whether the update brings a fix, and coredumpctl list quickshell for crashes
  since the update.

## Omarchy defaults or behaviour

### Global workspaces instead of per-monitor blocks
- **Where:** dot_config/hypr/hyprland.lua (o.workspaces.reconcile replaced with a no-op).
- **Why:** Omarchy gives each monitor its own block of workspaces. I want workspaces 1-10
  global, pinned to monitors by the hyprmoncfg profiles.
- **Issue:** discussion omacom/omarchy#17647 (opt-out suggestion).
- **Drop when:** Omarchy offers a setting for global workspaces. Until then, check that
  o.workspaces.reconcile still exists (default/hypr/monitor-workspaces.lua).

### mpv floats centered
- **Where:** dot_config/hypr/hyprland.lua (mpv floating-window tag).
- **Why:** mpv is not on Omarchy's floating-window list.
- **Drop when:** mpv is on Omarchy's list (default/hypr/apps/).

### hypridle only suspends on battery
- **Where:** dot_config/hypr/hypridle.conf; hypridle is installed by omarchy_install_software.sh,
  since Omarchy doesn't ship it.
- **Why:** the shell has no suspend setting, logind ignores the lid and closing it only locks, so
  nothing else suspends on battery. ignore_dbus_inhibit leaves org.freedesktop.ScreenSaver to the
  shell, which keeps apps such as Jellyfin, Teams and Zoom from triggering the lock; the suspend
  asks omarchy-shell idle status whether an app is keeping the screen awake.
- **Issue:** omacom/omarchy#9931 (auto-suspend setting).
- **Check:** if an app stops holding off the lock, omarchy-shell idle status | jq .appInhibitors
  should list it while it plays.
- **Drop when:** the shell gets an idle suspend setting for battery. Until then, check that
  omarchy-shell idle status still reports stayAwake and appInhibitors.

### No hidden browser kept running
- **Where:** dot_config/systemd/user/symlink_omarchy-browser-prewarm.service (masks the unit).
- **Why:** Omarchy starts the default browser without a window at login so it opens faster. It
  stays in memory all session (about 380 MB by Omarchy's own figure) and puts Brave in the tray.
- **Drop when:** Omarchy stops prewarming the browser, or has a setting for it. Until then, check
  that the unit is still named omarchy-browser-prewarm.service (default/systemd/user/).

### Limine shows its boot menu
- **Where:** boot/limine.conf, applied by omarchy_install_software.sh.
- **Why:** Omarchy sets quiet: yes, which leaves the firmware's Lenovo logo showing between the
  boot splash and Hyprland.
- **Drop when:** Omarchy stops setting quiet, or the logo no longer shows through.

### Low-battery warning dismissed when charging
- **Where:** dot_config/omarchy/hooks/battery-low.d/executable_dismiss-on-charge.
- **Why:** omarchy-battery-low shows the warning for 30 s, and nothing closes it when a charger
  is plugged in.
- **Drop when:** the shell's battery service (shell/plugins/services/battery) dismisses the
  warning once the battery stops discharging.

## My own additions

Not workarounds: features I added on top of Omarchy. They have no "drop when"; after an update,
check what each relies on and fix the addition when it drifted. "Relies on" lists only what the
drift check's other tasks don't already cover (APIs and shortcut names used by my plugins,
extension ids, shell.json keys, omarchy-* commands, command overrides, themes, desktop entries,
etc/ against etc-overrides, hyprland.lua internals).

### System menu bar button
- **Where:** dot_config/omarchy/plugins/daniel.system.
- **What:** power button whose panel lists the Omarchy menu's System submenu, Alt swapping a row
  for its stand-in (Reboot -> Reboot to BIOS) like the menu does.
- **Relies on:** the menu JSONC format it parses itself (dotted ids, the system submenu, when:,
  alt:, comment and trailing-comma stripping) and the menu's row semantics in
  shell/plugins/menu/MenuModel.js (altVariant, altVariantIds).
- **Check:** new or changed row fields or system.* entries in default/omarchy/omarchy-menu.jsonc
  and MenuModel.js (for example disabled:, checked:, title:, provider rows). The panel must behave
  like the menu's System submenu, not just stop showing a wrong row.

### Menu bar button
- **Where:** dot_config/omarchy/plugins/daniel.menu.
- **What:** the stock menu button, left-click only, with the corner gap clickable.
- **Check:** changes to omarchy.menu's BarWidget (look, icon, behaviour) to copy over.

### Menu extensions
- **Where:** dot_config/omarchy/extensions/omarchy-menu.jsonc.
- **What:** Apps as a searchable list instead of the dock's grid; Learn hidden.
- **Relies on:** the apps provider (providers map in shell/plugins/menu/Menu.qml). Overrides
  replace whole fields, so the apps entry repeats the default's fields.
- **Check:** new fields on the default apps entry to copy over, and new learn.* children to hide.

### omarchy-agent opens in a Herdr tab
- **Where:** dot_local/lib/omarchy-overrides/executable_omarchy-agent.
- **Relies on:** the Quake console's special:qconsole workspace and its `omarchy-agent --pick`
  launch.

### Update dialog shows the target version
- **Where:** dot_local/lib/omarchy-overrides/executable_omarchy-update-confirm.
- **What:** prints "Omarchy <old> → <new>" above the stock confirmation box, then runs the stock
  omarchy-update-confirm.
- **Relies on:** omarchy-update calling omarchy-update-confirm by name (not through
  $OMARCHY_PATH/bin), and omarchy-update-available printing checkupdates' "<pkg> <old> -> <new>"
  line for omarchy or omarchy-dev.
- **Check:** whether the stock dialog shows the version itself; if so, delete the override.

### Focused-window screenshot (Alt+Print)
- **Where:** dot_local/bin/executable_screenshot-window, bound in dot_config/hypr/bindings.lua.
- **Relies on:** the screenshot dir variables (OMASNAP_SCREENSHOT_DIR, OMARCHY_SCREENSHOT_DIR).
- **Check:** whether omasnap gained a focused-window mode; if so, switch the binding to it and
  delete the script.

### Qt apps follow the light/dark preference
- **Where:** dot_local/bin/executable_qt-color-scheme, dot_config/systemd/user/qt-color-scheme.service,
  dot_config/omarchy/hooks/theme-set.d/executable_dolphin-colors and executable_qt-color-scheme.
- **Relies on:** Omarchy theming Qt through qtengine: ~/.config/qtengine/config.json as
  omarchy-theme-set-qt writes it, and colors.toml and qtengine.colors under
  ~/.local/state/omarchy/current/theme.

### Every stock background in my theme
- **Where:** dot_config/omarchy/hooks/theme-set.d/executable_all-backgrounds.
- **Relies on:** stock backgrounds at themes/<name>/backgrounds/ and the background picker also
  listing ~/.config/omarchy/backgrounds/<theme>/ (symlinks followed).

### Windows VM starts without a password prompt
- **Where:** etc/polkit-1/rules.d/49-omarchy-windows-vm.rules (installed by hand).
- **Relies on:** omarchy-windows-vm elevating with exactly pkexec /usr/bin/omarchy-windows-vm
  __priv up_wait. If the command line changes, the prompt comes back.

## Not Omarchy's bugs

Hardware or other projects, explained in each file's comments. Check only when the component
involved changes.

- **Display stays dark after wake (Think):** dot_config/uwsm/env.d/50-aquamarine. Drop when
  Aquamarine or i915 handle CCS buffers on pipe C.
- **Dolphin warns that NFS locations vanished:** dot_config/uwsm/env.d/50-kdirwatch. Drop when
  KDirWatch's stat polling handles automounts.
- **Windows VM resolution and slow startup:** dot_local/bin/executable_xfreerdp3. Drop when
  omarchy-windows-vm waits for RDP itself (omacom/omarchy#10150) and Windows keeps the first
  resize; check the launcher's xfreerdp3 call on Omarchy updates.
- **Easy Effects tray icon missing:** dot_config/systemd/user/app-com.github.wwmm.easyeffects@autostart.service.d/wait-for-tray.conf.
  Drop when Easy Effects registers with a tray host that appears later.
- **KEF LSX II LT stops working after idle:** dot_config/wireplumber/wireplumber.conf.d/kef-lsx-no-suspend.conf.
  Speaker firmware; not expected to go.
- **Ctrl+Shift layout switch through a key event hook:** dot_config/hypr/bindings.lua. Since
  Hyprland 0.57, binds on Shift_L/Control_L always include the key's own modifier and release
  binds for the combination never fire. Drop when release binds on CTRL + Shift_L and
  SHIFT + Control_L fire again (test with a temporary bind that only logs).
- **Monitor brightness wrong or unreachable:** dot_local/bin/executable_ddcutil. Corrects the
  brightness the CVT 2590WG5 misreports (monitor firmware), and reaches monitors behind the
  DP MST dock. Compensates for my hardware; not expected to go.
