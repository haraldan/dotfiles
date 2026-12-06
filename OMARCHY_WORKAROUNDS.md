# Omarchy workarounds

Everything in these dotfiles that works around a bug or an unwanted default, rather than just
configuring a preference. The post-update drift check (task 8 in
dot_config/omarchy/hooks/post-update.d/executable_drift-check) goes through it after every Omarchy
update. Repo only: listed in .chezmoiignore, never deployed.

Only the current state belongs here, no history. Adding a workaround: add an entry with the
upstream issue, if any, and a concrete "drop when". Dropping one: remove its entry in the same change.

## Waiting on an upstream Omarchy issue

### Lock screen blanks after 15 s instead of 5 s
- **Where:** dot_config/omarchy/plugins/daniel.lock (clone of omarchy.lock, one-line diff),
  set as the lock in dot_config/omarchy/private_shell.json.tmpl.
- **Why:** the lock screen's blank delay is hardcoded (idleMs in shell/plugins/lock/Service.qml).
- **Issue:** omacom/omarchy#15759 (setting request).
- **Drop when:** shell.json has a setting for the delay. Set it to 15 s, switch back to
  omarchy.lock and delete the clone.

### mpv launcher named mpv-player.desktop
- **Where:** dot_local/share/applications/mpv-player.desktop, dot_config/mimeapps.list.
- **Why:** default/omarchy/launcher.hides hides the mpv id from the app launcher, even for a
  user's own mpv.desktop.
- **Issue:** omacom/omarchy#11628.
- **Drop when:** user desktop entries are no longer hidden, or mpv leaves launcher.hides.
  Rename back to mpv.desktop and update mimeapps.list.

### Bluetooth widget stays on the bar when the radio is off
- **Where:** dot_config/omarchy/plugins/daniel.bluetooth (clone of omarchy.bluetooth, Think
  only via .chezmoiignore).
- **Why:** on ThinkPads, turning Bluetooth off rfkill-blocks it, BlueZ drops the adapter and
  the stock widget hides itself, leaving no way to turn it back on from the bar.
- **Issue:** omacom/omarchy#12494.
- **Drop when:** the stock widget stays visible with no adapter and can turn it back on.

### ddcutil wrapper for brightness behind a DP MST dock
- **Where:** dot_local/bin/executable_ddcutil.
- **Why:** ddcutil finds no monitors on i915's DPMST I2C buses, so Omarchy's brightness keys
  and panels can't reach the docked monitors.
- **Issue:** omacom/omarchy#14005.
- **Drop when:** brightness works on the docked monitors with /usr/bin/ddcutil alone.

## Watching only (no workaround in the repo)

### Titlebar minimize button does nothing with the dock off
- **Issue:** omacom/omarchy#22044.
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
