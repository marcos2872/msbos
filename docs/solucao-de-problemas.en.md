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

`install.sh` needs a terminal to open the app selection screen. If you used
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

**niri rejects software rendering** (llvmpipe) by design. The VM needs **virtio-gpu with 3D
acceleration** and **GL on Spice**. `qxl` does not work with niri.

If the screen is black and the only visible text is:

```
Calling import-environment without a list of variable names is deprecated.
```

…that is **not the cause**: it is a warning from the package's `/usr/bin/niri-session` (it calls
`systemctl --user import-environment` without a name list, a deprecated form). `msbos-doctor`
reports the real problem — no GPU render node (`/dev/dri/renderD*`). The fix is the one below.

With the VM **powered off**, adjust it:

```bash
virt-xml --connect qemu:///system VM_NAME --edit \
  --video model.type=virtio,model.acceleration.accel3d=yes
virt-xml --connect qemu:///system VM_NAME --edit --graphics gl.enable=yes
```

In virt-manager: **Video → Virtio model + 3D acceleration** and **Display Spice → GL enabled**.

### Login never completes and the screen freezes

If you type the password, the screen shows that deprecation warning and freezes, the session is
dying: `greetd` authenticates, `niri` cannot start without a GPU and no interface is left (the
base is minimal, with no alternative desktop). From the text console (`Ctrl+Alt+F2`):

```bash
ls /dev/dri/                    # no renderD128 = no usable GPU
systemctl status greetd
journalctl -u greetd -n 50 --no-pager
```

Two ways out:

1. **Fix 3D** (the right one): power off the VM, apply the `virt-xml` commands above, power on.
2. **Get an interface now, without 3D**: install a desktop that works on software rendering
   (GNOME is the most direct, since the apps and GTK are already on the system) and use its
   session until 3D is fixed.

```bash
sudo dnf group install "GNOME"
sudo systemctl disable greetd
sudo reboot
```

## Boot stops at the console (“failed to connect to wayland display”)

Symptom: after the reboot you get a **text** login instead of the greeter, and running `niri`,
`ghostty` or `noctalia` there prints **“failed to connect to wayland display”** (that error is
just a consequence: there is no graphical session on a text VT). The cause is the boot target:
Minimal Install boots into `multi-user.target`, and greetd is only pulled in by
`graphical.target`.

```bash
systemctl get-default                       # should be graphical.target
sudo systemctl set-default graphical.target
sudo reboot
```

`30-services.sh` makes this change and `msbos-doctor` reports when it is missing.

## Login does not appear or returns to the greeter

1. Check the state and log:

   ```bash
   systemctl status greetd
   journalctl -u greetd -n 80
   ```

2. Confirm PAM has `pam_selinux` (required for the session's `systemctl --user`):

   ```bash
   grep pam_selinux /etc/pam.d/greetd /usr/lib/pam.d/greetd
   ```

   On Fedora 45 the package installs PAM under `/usr/lib/pam.d` and `/etc/pam.d/greetd` does not
   exist (when it does, it wins). If missing, run `sudo bash scripts/50-configs.sh` to restore the correct version.

3. Confirm the configured session:

   ```bash
   cat /etc/greetd/config.toml
   niri --version
   ```

   The command should end with `--session niri` (or be `agreety --cmd niri-session`, without
   Noctalia Greeter).

4. If Noctalia Greeter is not installed, greetd uses `agreety` (a text login that starts niri). To install Noctalia
   Greeter, run `sudo bash scripts/20-stack.sh` without `--no-greeter` (the Terra repo is
   required).

5. If the session returns to login with a SELinux error, look for AVCs:

   ```bash
   journalctl -b | grep -i avc
   ```

   The greeter home context is set by `30-services.sh`; re-running the step reapplies
   `semanage`/`restorecon`.

## Wallpaper does not appear on the login screen

The login wallpaper is synced by **Noctalia Greeter** (Auto-Sync). On a clean install, the
`msbos-greeter-sync` autostart does the first sync at login. If the wallpaper does not
appear, run it manually inside the session:

```bash
noctalia msg greeter-sync
```

To force a new sync on the next login, remove the marker:

```bash
rm -f ~/.local/state/msbos/greeter-sync.done
```

Then check:

```bash
sudo grep -A3 '\[appearance\.wallpaper\]' /var/lib/noctalia-greeter/sync.toml
```

- If the file does not exist or has no wallpaper, run `sudo bash scripts/50-configs.sh` and
  authenticate the sync when asked.
- `pkexec` requires the **session shell** to be listed in `/etc/shells`. Check:

  ```bash
  getent passwd "$USER" | cut -d: -f7
  grep -F "$(getent passwd "$USER" | cut -d: -f7)" /etc/shells
  ```

  `50-configs.sh` ensures `/usr/bin/zsh` and the previous shell; if you changed shells later,
  add the path manually.
- Passwordless sync uses a Polkit rule restricted to the greeter action. If it is not enabled,
  the command asks for authentication; that is expected.

## A Noctalia setting “does not stick”

Noctalia v5 reads `~/.config/noctalia/config.toml` (style) and then
`~/.local/state/noctalia/settings.toml` (state written by the GUI). The second one **wins key by
key**. If an appearance change does not show up:

1. Look for the same key in both files:

   ```bash
   grep -n 'key_name' ~/.config/noctalia/config.toml \
     ~/.local/state/noctalia/settings.toml
   ```

2. Change the appearance through the **Noctalia GUI** (which rewrites `settings.toml`) or edit
   `config.toml` and remove/align the duplicate key in `settings.toml`. Do not edit
   `settings.toml` by hand unless necessary.
3. Log out and back in to reload the shell.

Reminder: `~/.config/noctalia/config.toml` is installed **once**; your edits are preserved.
The files `90-greeter-sync.toml` and `91-widget-control-center.toml` are updated by the
installer (with backup). msbos ships no palette — the theme uses Noctalia's builtin one, or
whatever you pick in the GUI, which lives in `settings.toml` and is left alone.

## Apps look light (no GNOME dark)

1. Check GTK/dconf:

   ```bash
   gsettings get org.gnome.desktop.interface color-scheme
   gsettings get org.gnome.desktop.interface gtk-theme
   ```

   Expected: `'prefer-dark'` and `'Adwaita'`.

2. Check the system default: `/etc/dconf/db/local.d/00-msbos-dark` must exist (run
   `dconf update` after installing it).

3. Close and reopen the app (GTK apps read the theme at startup). If you picked another theme in
   a GUI, that choice wins — msbos only completes what is missing.

**libadwaita** apps ignore user themes by design: for them only light/dark exists, and
`color-scheme` decides. If it stays light, re-run the `50-configs.sh` step.

## Wi-Fi or Bluetooth does not show up

On the minimal base Intel's firmware is left out: the driver loads, but the card never comes up.

```bash
journalctl -k -b | grep -iE 'iwlwifi|bluetooth: hci0' | grep -i firmware
nmcli device                       # a wlan* interface must be listed
```

With **“Direct firmware load … failed”** or **“Failed to load Intel firmware”**, install the
firmware and reboot — `20-stack.sh` does this when it detects `iwlwifi`/`btintel`:

```bash
sudo dnf install iwlwifi-mvm-firmware iwlwifi-mld-firmware iwlwifi-dvm-firmware iwlbluetooth-firmware NetworkManager-wifi
```

Other vendors (Realtek, Atheros, MediaTek, Broadcom) already come with `linux-firmware`.

## No sound (no audio card at all)

Intel laptops from the 10th generation on (and some AMD) use the **SOF** firmware, which the
Minimal Install also leaves out. Without it `wpctl status` only shows a “Dummy” output.

```bash
journalctl -k -b | grep -iE 'sof|snd_hda' | grep -iE 'fail|error'
sudo dnf install alsa-sof-firmware alsa-ucm
```

Reboot after installing. `alsa-ucm` also brings automatic switching between speakers, headphones
and HDMI.

## The keyring asks for a password at every login

If Brave, VS Code or `gh` ask for the “login keyring” password every session, the PAM module
that unlocks gnome-keyring at login is missing:

```bash
ls /usr/lib64/security/pam_gnome_keyring.so || sudo dnf install gnome-keyring-pam
```

The greetd PAM stack already calls the module (as `optional`, so its absence is silent). It takes
effect at the next login; the keyring password must match the user's.

## Electron/Tauri app cannot read the keychain (Secret Service)

Symptom: **“Couldn't read your saved credentials from the keychain”** when opening Delta, VS
Code or another Electron/Tauri app. The cause is a missing `org.freedesktop.secrets` provider
in the session. msbos' vault is **gnome-keyring**, which publishes the name on demand — if it is
missing, access fails. If another vault such as oo7 owns the name, credentials may be in
a different store; that alone does not mean the service is broken.

Check:

```bash
busctl --user list | grep org.freedesktop.secrets
```

The name should appear with an owner (`gnome-keyring-daemon`) or as `(activatable)`. If
oo7 owns it, inspect the units and whether `pam_oo7` is installed first. A disabled preset
does not prevent PAM activation; an optional PAM entry does not prove the module is installed.
The Secret route in `niri-portals.conf` only selects a portal, not the owner of this bus name.
Do not stop or switch vaults during the session: preserve/migrate secrets first, plan changes
to the activation source, then log out and validate the next login.

The gnome-keyring D-Bus `.service` ships with the `gnome-keyring` package, which `20-stack.sh`
installs in the CORE set — there is nothing to install by hand.

Reopen the app and, if `secret-tool` is available, test with `secret-tool store`/`secret-tool
lookup`. `msbos-doctor` also reports when the service is missing.

## Open/save dialogs do not appear (portal FileChooser)

Symptom: the **open/save** dialog never appears — downloading a file in the browser, Save As,
opening a folder in Zed. In the journal:

```bash
journalctl --user -u xdg-desktop-portal-gnome -b | grep -i 'FileChooser'
# Delegated FileChooser call failed: The name is not activatable
```

Cause: `niri-portals.conf` uses `default=gnome;gtk`; once `xdg-desktop-portal-gnome` is
installed (ScreenCast), it takes over `FileChooser` and delegates to **Nautilus**, which msbos
does not install.

Fix: msbos installs `~/.config/xdg-desktop-portal/niri-portals.conf` pinning
`org.freedesktop.impl.portal.FileChooser=gtk;`. If the file is missing, run
`sudo bash scripts/50-configs.sh` and restart the portal (open apps must be reopened):

```bash
systemctl --user restart xdg-desktop-portal.service
```

## Terminal without transparency or blur

The terminal's blur uses `background-effect`, a **niri 26.04+** feature. On an older version the
whole config fails to load (unexpected node). Check:

```bash
niri --version
niri validate
```

If `niri` is older than 26.04, remove the `background-effect { blur true }` blocks from
`~/.config/niri/config.kdl` and reload:

```bash
niri msg action load-config-file
```

Ghostty's transparency (`background-opacity = 0.85`) is multiplied by niri's global rule
(`opacity 0.90`), resulting in ~0.77 on screen. That is expected.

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
```

- A file indexer is a common cost: if you use Nautilus, `localsearch` can be disabled with
  `systemctl --user mask localsearch-3`.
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

Use `Super+P` (the **Niri Displays** plugin) to enable/disable outputs and change resolution,
scale, rotation and position. To inspect or apply from the command line:

```bash
niri msg outputs
niri msg output HDMI-A-1 mode 2560x1080@74.991
niri msg output HDMI-A-1 position set 0 0
```

msbos ships no layout script: output names differ from machine to machine. Use the commands
above as a model after checking the names with `niri msg outputs`.
installer and output names vary from machine to machine.

## NVIDIA and hybrid setups

```bash
nvidia-smi
lsmod | grep nvidia
grep -o 'nvidia-drm.modeset=1' /proc/cmdline
```

- The driver comes from `akmod-nvidia` (there is no `nvidia` package in Fedora or RPM Fusion).
  RPM Fusion free + nonfree is enabled by `20-stack.sh`; `10-gpu.sh` requires the repo,
  builds the module with `akmods --force` and checks it with `modinfo nvidia`. If the build
  fails, the module will not exist on the next boot.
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

- Personal configs (`niri/config.kdl`, `noctalia/config.toml`, `.zshrc`, `ghostty/config`,
  `zed/*`) are not overwritten. To return to the default, delete the file and run
  `sudo bash scripts/50-configs.sh`.

- **There is no automatic uninstaller.** The system is still Fedora; installed packages can be
  removed manually and configs restored from backups. To go back to a full desktop, install a
  Fedora desktop group (for example `dnf group install "GNOME"`) and re-enable its display
  manager; greetd/niri stays as the login until you decide otherwise.

## Collecting information for help

Include in your report:

```bash
cat /etc/fedora-release
niri --version
systemctl --failed
systemctl status greetd
journalctl -b -p warning
ls /var/lib/msbos/steps/
free -h
```

Project issues: <https://github.com/marcos2872/msbos/issues>.
