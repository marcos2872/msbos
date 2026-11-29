# Troubleshooting

[Português](solucao-de-problemas.md) · [English](solucao-de-problemas.en.md)

This page covers the most common msbos problems. Start with the quick diagnosis and then
jump to the relevant section.

## Quick diagnosis

```bash
# Project diagnosis (read-only): errors, warnings and how to repair
msbos-doctor

# Base version and overall state
cat /etc/fedora-release
systemctl --failed

# Login and session
systemctl status greetd
journalctl -u greetd -n 50

# Memory and compressed swap
free -h
zramctl
swapon --show

# Completed steps and boot logs
ls /var/lib/msbos/steps/
journalctl -b -p warning
```

## The installation failed

`install.sh` prints the exit code, how far it got and how to resume. The steps are idempotent;
running them again is safe:

```bash
sudo ./install.sh              # everything, from the start
sudo bash scripts/50-configs.sh  # only the failed step
```

The history lives in `/var/lib/msbos/steps/`.

### dnf: “checksum doesn't match” or 404 from repodata

This is the **Fedora mirror out of sync** (transient; it would happen with any `dnf`, not just
msbos). Clean the cache and try again:

```bash
sudo dnf clean all
sudo ./install.sh
```

If it persists for several minutes, switch mirrors. The list is at
<https://mirrors.fedoraproject.org>. `20-stack.sh` already retries the core installation once
for transient failures.

### Out of disk space

```bash
df -h /
sudo dnf clean all
```

The first install downloads many packages (browser, ONLYOFFICE, development tools and
virtualization). Free some space before continuing.

### No prompt / non-interactive install

`install.sh` needs a terminal to ask about the Plasma shell removal. If you used
`curl | sudo bash`, stdin is not a TTY. Save the bootstrap to a file and run it:

```bash
curl -fsSL https://raw.githubusercontent.com/marcos2872/msbos/main/bootstrap.sh -o /tmp/msbos.sh
sudo bash /tmp/msbos.sh
```

Or use `--yes` on a throwaway VM/CI.

### Anaconda/Kickstart: the script does not work in `%post`

`%post` runs in the chroot without systemd as PID 1. msbos needs a booted system
(`systemctl daemon-reload`, `runuser`, dconf/gsettings). Use the bootstrap's `--firstboot` mode
(see [Unattended install](instalacao.en.md#unattended-install-kickstart--first-boot)) — it
installs a service that runs the installation on the first boot. Running the bootstrap in a
normal terminal after the first boot still works as a plan B.

## Black screen or inverted cursor in a VM

**Hyprland is slow with software rendering** (llvmpipe). The VM needs **virtio-gpu with 3D
acceleration** and **GL on Spice**. `qxl` is not enough: prefer virtio-gpu.

If the screen stays black (or at a few frames per second) with no clear message on the VT,
`msbos-doctor` reports the real problem — no GPU render node (`/dev/dri/renderD*`). Inside the
session, `hyprctl systeminfo` shows which GPU the compositor is using.

With the VM **powered off**, adjust it:

```bash
virt-xml --connect qemu:///system VM_NAME --edit \
  --video model.type=virtio,model.acceleration.accel3d=yes
virt-xml --connect qemu:///system VM_NAME --edit --graphics gl.enable=yes
```

In virt-manager: **Video → Virtio model + 3D acceleration** and **Display Spice → GL enabled**.

### Login never completes and the screen freezes

If you type the password, the screen shows that deprecation warning and freezes, the session is
dying: `greetd` authenticates, Hyprland cannot start without a GPU and, since the Plasma shell is
already gone, no interface is left. From the text console (`Ctrl+Alt+F2`):

```bash
ls /dev/dri/                    # no renderD128 = no usable GPU
systemctl status greetd
journalctl -u greetd -n 50 --no-pager
```

Two ways out:

1. **Fix 3D** (the right one): power off the VM, apply the `virt-xml` commands above, power on.
2. **Get an interface now, without 3D**: reinstall the Plasma shell and use its session — Plasma
   works on software rendering; Hyprland does not.

```bash
sudo dnf install plasma-login-manager plasma-desktop
sudo systemctl disable greetd
sudo systemctl mask --runtime greetd
sudo systemctl unmask plasmalogin
sudo systemctl enable plasmalogin
sudo reboot
```

## Login does not appear or returns to the greeter

1. Check the state and log:

   ```bash
   systemctl status greetd
   journalctl -u greetd -n 80
   ```

2. Confirm PAM has `pam_selinux` (required for the session's `systemctl --user`):

   ```bash
   grep pam_selinux /etc/pam.d/greetd
   ```

   If missing, run `sudo bash scripts/50-configs.sh` to restore the correct version.

3. Confirm the configured session:

   ```bash
   cat /etc/greetd/config.toml
   command -v Hyprland
   ```

   The `command` should end with `--cmd start-hyprland` (what `50-configs.sh` renders).

4. Without `tuigreet`, greetd falls back to its default text greeter (which does not start the
   session by itself). To reinstall it: `sudo bash scripts/20-stack.sh`.

5. If the session returns to login with a SELinux error, look for AVCs:

   ```bash
   journalctl -b | grep -i avc
   ```

   The greeter home context is set by `30-services.sh`; re-running the step reapplies
   `semanage`/`restorecon`.

## The Plasma shell is still installed

Removal is **scheduled for the next boot**, not done in the live session. Check:

```bash
systemctl status msbos-remove-plasma
journalctl -u msbos-remove-plasma -n 80
rpm -q plasma-desktop plasma-workspace plasma-login-manager
```

If the service failed (for example, no network at boot), it stays enabled and retries on the
next boot. You can also run it manually **from inside the Hyprland session**:

```bash
sudo systemctl start msbos-remove-plasma
```

If you used `--skip-remove`, removal was intentionally not scheduled; the Plasma shell remains
installed, but login already uses greetd/Hyprland.

## The graphical login screen does not show up (black VT)

The login is `cage` running `gtkgreet`. If the screen stays black:

1. Switch VT (`Ctrl+Alt+F2`), log in on the console and read the error:

   ```bash
   journalctl -u greetd -n 50 --no-pager
   ```

2. Go back to the text login (works without GPU and without GTK) by replacing the `command` line
   in `/etc/greetd/config.toml` with:

   ```toml
   command = "tuigreet --time --remember --remember-user-session --asterisks --cmd start-hyprland"
   ```

   Then `sudo systemctl restart greetd` (or `loginctl reboot`).

3. To debug first: `cage -s -- gtkgreet -c start-hyprland` on the console (with `XDG_RUNTIME_DIR`
   and a free VT) prints the error immediately.

Most common cause on a VM: no render node (`/dev/dri/renderD*`) — `cage` needs DRM just like the
compositor.

## The shell (bar/dock) does not show up

quickshell is a Hyprland `exec-once`. If the bar does not draw, the QML has a syntax error — and
QML errors are silent on screen:

```bash
pgrep -x quickshell                      # is it running?
quickshell                               # run it by hand: the error shows in the terminal
```

If the error points at a file in `~/.config/quickshell/`, restore the `.msbos-bak` backup or run
`sudo bash scripts/50-configs.sh` to reinstall the project's `.qml` files. After fixing,
`pkill quickshell && quickshell &` brings it back immediately.

## A Hyprland setting “does not stick”

Hyprland does **not** reload by itself and **silently ignores** lines it does not understand:

```bash
hyprctl reload
hyprctl configerrors          # what the compositor rejected
```

If the key is not in `configerrors` and still does not apply, another line in the same file may
override it (the last one wins) or an `exec-once` may be resetting it in the session. Remember:
`~/.config/hypr/hyprland.lua` is installed **once** — your edits are preserved, but the shell
`.qml` files belong to the project and go back to defaults on the next install.

## Apps look light or lack Breeze Dark

1. Check `kdeglobals`:

   ```bash
   kreadconfig6 --file kdeglobals --group General --key ColorScheme
   kreadconfig6 --file kdeglobals --group Icons --key Theme
   ```

   Expected: `BreezeDark` and `breeze-dark`.

2. Check the Qt platform theme (applies after a new login):

   ```bash
   echo "$QT_QPA_PLATFORMTHEME"   # expected: kde
   ```

3. Check GTK/dconf:

   ```bash
   gsettings get org.gnome.desktop.interface color-scheme
   gsettings get org.gnome.desktop.interface gtk-theme
   ```

   Expected: `'prefer-dark'` and `'Breeze'`.

4. Close and reopen the app (Qt/GTK apps read the theme at startup). If you changed the theme
   through **System Settings**, that choice wins — msbos only fills empty keys and does not
   override it.

If `kwriteconfig6` is missing, install `kde-cli-tools` and run
`sudo bash scripts/50-configs.sh`.

## Electron/Tauri app cannot read the keychain (Secret Service)

Symptom: **“Couldn't read your saved credentials from the keychain”** when opening Delta, VS
Code or another Electron/Tauri app. The cause is a missing `org.freedesktop.secrets` provider
in the session: Hyprland has no Plasma to publish the service, and the `ksecretd` started by
`pam_kwallet` in greetd stays alive without owning the name on D-Bus.

Check:

```bash
busctl --user list | grep org.freedesktop.secrets
```

The name should appear with an owner (`ksecretd`) or as `(activatable)`. If it does not:

```bash
ls ~/.local/share/dbus-1/services/org.freedesktop.secrets.service
sudo bash scripts/50-configs.sh   # installs the D-Bus service
```

`50-configs.sh` installs `~/.local/share/dbus-1/services/org.freedesktop.secrets.service` and
reloads the bus. The next app that asks for credentials starts `ksecretd` on demand; there is
no need to create a systemd unit (the `ksecretd` started by PAM stays resident but does not own
the name). If the file already exists but the name does not appear, reload the bus manually:

```bash
dbus-send --session --type=method_call --dest=org.freedesktop.DBus / org.freedesktop.DBus.ReloadConfig
```

Reopen the app and, if `secret-tool` is available, test with `secret-tool store`/`secret-tool
lookup`. `msbos-doctor` also reports when the service is missing.

## Open/save dialogs do not appear (portal FileChooser)

Symptom: the **open/save** dialog never appears — downloading a file in the browser, Save As,
opening a folder in Zed. In the journal:

```bash
journalctl --user -u xdg-desktop-portal-gnome -b | grep -i 'FileChooser'
# Delegated FileChooser call failed: The name is not activatable
```

Cause: `hyprland-portals.conf` is missing (or stale) and the portal falls back to a backend
installed (ScreenCast), it takes over `FileChooser` and delegates to **Nautilus**, which msbos
does not install.

Fix: msbos installs `~/.config/xdg-desktop-portal/hyprland-portals.conf` with
`default=hyprland;gtk` and
`org.freedesktop.impl.portal.FileChooser=gtk;`. If the file is missing, run
`sudo bash scripts/50-configs.sh` and restart the portal (open apps must be reopened):

```bash
systemctl --user restart xdg-desktop-portal.service
```

## Terminal without transparency or blur

Alacritty's blur comes from Hyprland's `decoration { blur { ... } }` plus alacritty's own
`opacity`. If the terminal looks opaque:

```bash
hyprctl getoption decoration:blur:enabled     # should answer int: 1
hyprctl configerrors                          # invalid keys show up here
```

Alacritty's transparency (`opacity = 0.85`) is multiplied by the compositor's global rule
(`inactive_opacity = 0.97`), so an unfocused window gets slightly more transparent. That is
expected.

## Flatpak: “Not allowed to query parental controls data”

If your Fedora version's `accounts-daemon` exposes `com.endlessm.ParentalControls` and the
`malcontent` package is missing, every `flatpak run` fails (flatpak/flatpak#6142). msbos
protects/installs `malcontent` when it detects that build.

Check:

```bash
grep -a com.endlessm.ParentalControls /usr/libexec/accounts-daemon
rpm -q malcontent
```

If the interface exists and the package is missing:

```bash
sudo dnf install malcontent
sudo systemctl try-restart accounts-daemon
```

If the daemon does not expose the interface, `malcontent` is not needed and nothing has to be
done.

## RAM above expectations

There is no numeric RAM target: usage varies with the kernel, drivers, GPU and hardware.
Browser, Zed, ONLYOFFICE and VMs consume RAM while running. To investigate:

```bash
free -h
ps aux --sort=-rss | head -15
zramctl
balooctl6 status
```

- Baloo (Dolphin's indexer) is disabled by `20-stack.sh`; if it is active, run
  `balooctl6 disable`.
- zram is compressed swap, not a direct reduction of RAM usage; it prevents thrashing when
  memory gets tight.
- Flatpaks and Electron apps are usually the biggest consumers. Close them to measure idle.

## zram is not active

```bash
zramctl
swapon --show
systemctl status dev-zram0.swap
```

The correct file is `/etc/systemd/zram-generator.conf` (the generator **ignores**
`/etc/zram-generator.conf`). `40-tuning.sh` installs and validates the config; re-running the
step and rebooting should enable swap:

```bash
sudo bash scripts/40-tuning.sh
sudo reboot
```

## Monitors, scaling and rotation

msbos installs the single rule `monitor = , preferred, auto, 1` (EDID-preferred resolution,
scale 1). To inspect or adjust from the command line:

```bash
hyprctl monitors all
hyprctl keyword monitor "HDMI-A-1,2560x1080@74.99,0x0,1"
```

`hyprctl keyword` only lasts until the next login: to persist it, add a `monitor = ...` line to
`~/.config/hypr/hyprland.lua` with the exact name `hyprctl monitors` printed. There is no
display applet in the msbos shell — configuration is file-based.
installer and output names vary from machine to machine.

## NVIDIA and hybrid setups

```bash
nvidia-smi
lsmod | grep nvidia
grep -o 'nvidia-drm.modeset=1' /proc/cmdline
```

- The driver comes from `akmod-nvidia` (there is no `nvidia` package in Fedora or RPM Fusion).
  `10-gpu.sh` enables RPM Fusion free + nonfree, builds the module with `akmods --force` and
  checks it with `modinfo nvidia`. If the build fails, the module will not exist on the next
  boot.
- Wayland requires KMS; `10-gpu.sh` adds `nvidia-drm.modeset=1` through `grubby`. It takes
  effect after reboot.
- With **Secure Boot** enabled, the module needs an enrolled key. If the installer warned:
  `sudo kmodgenca -a`, `sudo mokutil --import /etc/pki/akmods/certs/public_key.der`, reboot and
  finish the enrollment in the firmware menu.
- On hybrid setups, `profile.d/msbos-nvidia.sh` does GLX offload to the dGPU. To force the
  iGPU for a specific app:

  ```bash
  __GLX_VENDOR_LIBRARY_NAME=mesa app-name
  ```

- If the driver did not install, run `sudo bash scripts/10-gpu.sh` and reboot.

## Recovering files and going back

- Every overwritten file has a backup next to it with an `.msbos-bak` suffix. To restore:

  ```bash
  cp -a /path/file.msbos-bak /path/file
  ```

- Personal configs (`hypr/hyprland.lua`, `.zshrc`, `alacritty.toml`,
  `zed/*`) are not overwritten. To return to the default, delete the file and run
  `sudo bash scripts/50-configs.sh`.

- **There is no automatic uninstaller.** The system is still Fedora; installed packages can be
  removed manually and configs restored from backups. If you want to go back to the Plasma
  shell, reinstall the Plasma packages and re-enable `plasmalogin` (or reinstall the base).
  `--skip-remove` prevents removal on a future run.

- To cancel the scheduled Plasma removal before reboot:

  ```bash
  sudo systemctl disable msbos-remove-plasma.service
  ```

  This keeps the packages; login still uses greetd/Hyprland until you re-enable `plasmalogin`.

## Collecting information for help

Include in your report:

```bash
cat /etc/fedora-release
command -v Hyprland && Hyprland --version
systemctl --failed
systemctl status greetd
journalctl -b -p warning
ls /var/lib/msbos/steps/
free -h
```

Project issues: <https://github.com/marcos2872/msbos/issues>.
