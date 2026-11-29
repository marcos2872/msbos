# Architecture and steps

[Português](arquitetura.md) · [English](arquitetura.en.md)

msbos is a **suite of idempotent bash scripts** — there is no compiled code, package or
build. `install.sh` is the orchestrator; `lib/common.sh` holds the helpers; each
`scripts/NN-*.sh` is a step; and `assets/` is the source of truth for installed files.

## Execution flow

```mermaid
flowchart TD
    A[install.sh] -->|discovers and sorts| B[scripts/NN-*.sh]
    B --> C[lib/common.sh]
    B --> D[assets/]
    C --> E["/etc, /usr, /var and the user's home"]
    D --> E
```

`install.sh` runs the steps in lexicographic order. To add a step, just create
`scripts/60-foo.sh`; it enters the flow automatically.

```mermaid
flowchart LR
    G[10-gpu] --> S[20-stack] --> D[25-devtools] --> SV[30-services] --> T[40-tuning] --> C[50-configs] --> A[60-agent-skill]
```

## Repository structure

```text
install.sh              # orchestrator: flags, sudo, step order, state
bootstrap.sh            # downloads the repository (.tar.gz) and calls install.sh
lib/common.sh           # logs, dry-run, backups, target user, file helpers
scripts/10-gpu.sh       # GPU detection + drivers
scripts/20-stack.sh     # stack packages, KDE curation, apps, Plasma removal
scripts/25-devtools.sh  # gcc, Rust, Node/nvm, pnpm/yarn, virtualization
scripts/30-services.sh  # greetd, daemons, tuned/oomd, rootless podman, SELinux
scripts/40-tuning.sh    # zram, sysctls, btrfs, governor, oomd
scripts/50-configs.sh   # Hyprland, quickshell, Breeze, greetd, wallpapers, Zed, zsh
scripts/60-agent-skill.sh # privileged helper (polkit), root lists and agent skill
assets/                 # installed files (configs, helpers, units, wallpapers)
.github/workflows/ci.yml# bash -n, shellcheck and dry-run on Fedora 44
```

### What each file does

- **`install.sh`** — parses flags, exports variables, re-executes with `sudo` when needed
  (except in `--dry-run`), discovers the steps, runs them one by one and records success in
  `/var/lib/msbos/steps/`. If a step fails, it prints the exit code, the history and how
  to resume.
- **`bootstrap.sh`** — downloads the repository as a `.tar.gz`, extracts it to a temporary
  directory and calls `install.sh`. No `git` required; accepts `MSBOS_REF`,
  `MSBOS_REPO`, `MSBOS_URL` and `MSBOS_KEEP`.
- **`lib/common.sh`** — sourced by every step. Provides logs, `run_cmd`/`run_sh` (respect
  `DRY_RUN`), `exige_ok` (gate for destructive operations), `require_fedora`,
  `resolve_target_user`, `user_home`, `install_file`, `install_file_once` and `render_file`.

## `lib/common.sh`

| Function | Purpose |
|---|---|
| `log`, `ok`, `warn`, `err` | Standardized messages (colored only on a TTY) |
| `run_cmd` | Runs a command; with `DRY_RUN=1`, only logs what it would do |
| `run_sh` | Runs a shell string; also respects dry-run |
| `exige_ok` | Blocks a destructive operation without `--yes` or interactive confirmation |
| `require_fedora` | Validates `/etc/os-release`, `ID`/`ID_LIKE` and the presence of `dnf` |
| `resolve_target_user` | Resolves `--user`, `SUDO_USER` or the first UID ≥ 1000 |
| `user_home` | Reads the user's home through `getent passwd` |
| `install_file` | Copies an asset to the destination with an `.msbos-bak` backup; always overwrites |
| `install_file_once` | Installs only if the destination does not exist — for personal configs |
| `render_file` | Copies an asset replacing `__VAR__` and forces mode `0644` |
| `_backup_dst` | Backs up the first version of an overwritten file |

Important details:

- `install_file` uses `install -D -m` to create parent directories, set the destination's
  owner/SELinux context and preserve the asset mode. A `cp -a` would inherit the owner of
  whoever cloned the repo.
- `install_file_once` guarantees that `~/.config/hypr/hyprland.lua`, `~/.zshrc` and other
  personal files are **never** overwritten.
- `render_file` exists for files that need a computed value (for example, `__MINFREE__` in the
  sysctl and `__TU_HOME__` in the control-center widget).
- `exige_ok` returns success with `--yes`; in dry-run it blocks and logs; in interactive mode
  it asks `[s/N]`.

## Environment variables

Contract between `install.sh`, `bootstrap.sh` and the steps:

| Variable | Default | Effect |
|---|---|---|
| `DRY_RUN` | `0` | `1` simulates everything without writing, removing or accessing the network |
| `YES` | `0` | `1` authorizes destructive operations without asking |
| `TARGET_USER` | empty | Target user; when empty, resolves `SUDO_USER`/UID ≥ 1000 |
| `GPU_PROFILE` | `auto` | `auto`, `intel`, `amd`, `nvidia`, `hybrid` or `none` |
| `SKIP_REMOVE` | `0` | `1` never removes packages (including the Plasma shell and LibreOffice) |

The bootstrap adds `MSBOS_REF`, `MSBOS_REPO`, `MSBOS_URL` and `MSBOS_KEEP`.
Steps also read `FEDORA_VERSION`, exported by `require_fedora`.

## The seven base steps + migration

Besides the seven base steps below, `install.sh` runs `00-migrate-names.sh` (prepares an old installation without deleting anything) and
`99-cleanup-legacy.sh` (removes old artifacts after the new ones exist). On a fresh
installation the two migration steps are no-ops.

### `10-gpu.sh` — detection and drivers

- Reads `/sys/bus/pci/devices/*` (class `03xx`) and already-loaded modules (`nvidia`, `amdgpu`,
  `i915`/`xe`).
- Profiles: `auto` (detect), `intel`, `amd`, `nvidia`, `hybrid`, `none`.
- **NVIDIA**: enables RPM Fusion (free + nonfree, a prerequisite), installs `akmod-nvidia`
  and builds the module before reboot. Adds `nvidia-drm.modeset=1` to the kernel through
  `grubby` and installs `profile.d/msbos-nvidia.sh` with GLX offload. On hybrid setups,
  keeps the iGPU on Mesa and microcode. With Secure Boot enabled, warns that the akmod key
  must be enrolled.
- **Intel/AMD**: installs `mesa-dri-drivers` and microcode (`microcode_ctl` or
  `amd-ucode-firmware`).
- **none**: warns that rendering will use software (llvmpipe) — Hyprland is slow that way, and
  a VM without GL barely leaves the black screen.

The effective driver only applies after reboot.

### `20-stack.sh` — stack, apps and curation

- **Core**: `greetd` + `tuigreet` + `cage` + `gtkgreet`, `hyprland`/`hypridle`/`hyprlock`/`hyprpolkitagent`/`hyprshot`
  (from the `nett00n/hyprland` COPR, enabled by `assets/yum.repos.d/hyprland-copr.repo`),
  `quickshell` (official Fedora package), `xdg-desktop-portal-hyprland`, `jemalloc`,
  PipeWire/WirePlumber, portals (`xdg-desktop-portal` + `-gtk`), polkit/polkit-kde, udisks2/gvfs,
  NetworkManager, tuned, Noto fonts, grim/slurp/wl-clipboard, Breeze icons/cursor and the
  Plymouth spinner theme.
- **Power**: uses `tuned-ppd` when present; otherwise installs `power-profiles-daemon`.
- **Utilities**: alacritty, brightnessctl, playerctl, ntfs-3g, exfatprogs, dosfstools;
  optional `swaybg`, `wlsunset`, `ddcutil`, `pipewire-alsa`.
- **KDE curation**: removes games (`kmahjongg`, `kmines`, `kpat`), PIM/email (`kmail`,
  `kontact`, `korganizer`, `kaddressbook`, `akregator`), `neochat`, `kmouth`, `kcharselect`,
  `khelpcenter` and LibreOffice (the project's office suite is ONLYOFFICE). The store, notifier
  and backends are not removed: all already-installed `plasma-discover*` packages are kept and
  marked `user-installed`; missing Discover packages are not installed. Discover notifications
  and updates remain available; updates can also be done manually through DNF. Respects
  `--skip-remove`.
- **Theme and guaranteed apps**: installs `plasma-integration`, `plasma-breeze`,
  `breeze-gtk-common`, `pam-kwallet`, `kde-cli-tools`, `dconf`, `kio-extras`, `kio-admin`,
  `kdegraphics-thumbnailers`, `ffmpegthumbs`, `kglobalacceld` and `plasma-workspace-libs`
  (System Settings **Users** module), plus the KDE app list
  (Dolphin, Konsole, KWrite, Okular, Gwenview, Ark, Spectacle, Dragon, Elisa, etc.). Marks
  `CORE`, the theme/KIO support packages and the apps as `user-installed` **before** curation;
  also marks all installed `plasma-discover*` packages, PackageKit and `plasma-welcome` when
  present, so dnf's cascade cannot take them; disables Baloo.
- **Terminal**: zsh, autosuggestions, syntax highlighting, fzf, bash-completion and JetBrains
  Mono.
- **Containers**: `lazydocker` (Fedora repo or release binary with verified sha256) and
  `podman-docker`.
- **Bluetooth**: installs `bluez` only when an adapter exists.
- **Greeter**: installs `tuigreet` (Fedora repo) — the login is text-based and starts Hyprland
  directly; there is no graphical greeter and no third-party repo for it.
- **Optional apps**: they come from the selection screen (`MSBOS_WITH`). Only the KDE apps that
  handle the default MIME types (Dolphin, Konsole, KWrite, Okular, Gwenview, Ark) and the system
  Settings are always installed. Brave and ONLYOFFICE through official repos, SSH_Orchestrator
  through the GitHub release RPM, LocalSend through the official Flathub flatpak and the other
  KDE apps (Spectacle, KCalc, Filelight, Elisa, Dragon…) from the Fedora repo.
- **Plasma shell**: unless `--skip-remove` is set, simulates the transaction with
  `dnf remove --assumeno` and aborts if any kept app/support package appears in the plan; only
  then asks through `exige_ok` and **schedules** removal for the next boot with
  `msbos-remove-plasma.service`. It never removes the live session. An installed `plasma-welcome`
  is excluded from shell removal and remains available to open manually.
- **Malcontent**: if `accounts-daemon` exposes `com.endlessm.ParentalControls`, ensures the
  `malcontent` package (without it every `flatpak run` fails). Otherwise, it installs nothing.

### `25-devtools.sh` — development tools

- `gcc`, `gcc-c++`, `make`, `pkgconf-pkg-config`.
- GitHub CLI (`gh`), `python3-ipykernel` and `python3-matplotlib` (Zed REPL/plots).
- **Rust** through `rustup` in `~/.cargo`.
- **nvm** (latest release; fixed fallback) and **Node.js LTS**, with global `pnpm` and `yarn`.
- **Virtualization**: `@virtualization` group (KVM/QEMU, libvirt, virt-manager), `libvirtd`
  enabled at boot and the user in the `libvirt` group. Warns when `/dev/kvm` is missing.

Everything is idempotent: it detects what already exists and skips it.

### `30-services.sh` — services and login

- Masks `plasmalogin`, `gdm` and `sddm` (when present) and enables `greetd`. Nothing is stopped
  in the current session.
- Does not create a greeter user: `greetd` ships the `greeter` user through its own
  `sysusers.d`, and tuigreet runs as it.
- Installs the local SELinux module `msbos-loadkeys-dontaudit`, which silences the benign
  `loadkeys` false positive on the session VT.
- Disables `avahi-daemon`, `cups` (the `cups.socket` stays for on-demand printing), `sssd`,
  `fprintd`, `dnf-automatic` (+ timer, masked), `systemd-pstore`, `plasma-setup` (when present)
  and `bluetooth` when there is no adapter. This step does not disable PackageKit; marking it
  `user-installed`, along with the store and all installed backends, happens in `20-stack.sh`.
  Discover notifications remain available; updates can be done manually through Discover or DNF.
- Enables `tuned-ppd` (or `power-profiles-daemon`), `tuned`, `podman.socket` and
  `systemd-oomd`; creates the `/var/run/docker.sock` compatibility symlink and enables the
  rootless Podman socket so `lazydocker` works without sudo.

### `40-tuning.sh` — memory and performance

- **zram**: `/etc/systemd/zram-generator.conf` with `min(ram * 0.75, 16384)` and `zstd`
  compression (75% of RAM, capped at 16 GiB — small machines no longer get zram larger than
  RAM itself). The generator itself runs as a sanity check; an invalid config aborts the
  installation.
- **sysctl**: `vm.swappiness=60`, `vm.vfs_cache_pressure=50` and `vm.min_free_kbytes` computed
  as 1/64 of RAM (clamped between 8 MiB and 8 GiB).
- **btrfs**: adds `compress=zstd:1` to `/etc/fstab` when root is btrfs (with backup).
- **Governor**: pins `performance` at boot only on desktops **without a battery**; with a
  battery, the power profile handles it.
- **oomd**: applies a conservative `/etc/systemd/oomd.conf`.
- **tuned**: `latency-performance` profile.

### `50-configs.sh` — final configuration

- **Plasma Welcome**: installs `/etc/xdg/plasma-welcomerc`, locking only
  `ShowUpdatePage[$i]=false`; the post-update news page is hidden, but Welcome stays installed
  and, when installed, can still be opened manually.
- **Hyprland**: installs `~/.config/hypr/hyprland.lua`, `hypridle.conf` and `hyprlock.conf`
  once (shortcuts and lock timings belong to the user; there is no system fallback because
  Hyprland does not read `/etc/xdg`).
- **Shell (quickshell)**: the `.qml` files (`shell`, `Bar`, `MenuPopup`, `Dock`, `Launcher`,
  `Notifications`, `ControlCenter`, `Theme`) belong to the project and are **always** updated,
  with a `.msbos-bak` backup. The look follows macOS (Inter, glass with blur, 24 px bar, 22 px
  menu items) and the blur comes from the `hl.layer_rule` on the `quickshell` namespace. quickshell
  hot-reloads on save, and the launcher answers `quickshell ipc call launcher toggle` (what
  `Super+Space` calls).
- **Hyprland portal**: `~/.config/xdg-desktop-portal/hyprland-portals.conf` keeps
  `default=hyprland;gtk`, `FileChooser` on GTK and `Secret` on KWallet (gnome-keyring as
  fallback if the user installs it).
- **Breeze Dark**: fills `kdeglobals`/`kcminputrc` only with empty keys; installs
  `gtk-3.0`/`gtk-4.0/settings.ini`, the dconf default, `profile.d/msbos-theme.sh` and
  applies `gsettings` as the user.
- **Secret Service (KWallet)**: installs the D-Bus service
  `~/.local/share/dbus-1/services/org.freedesktop.secrets.service` and reloads the bus —
  Electron/Tauri apps start `ksecretd` on demand (no systemd unit; the PAM process stays
  resident).
- **Plymouth and branding**: creates the `msbos` boot theme from the spinner, replaces the
  watermark, installs the logo and avatar (`~/.face`).
- **System identity**: generates `/etc/os-release` from `/usr/lib/os-release`, changing only
  `NAME`/`PRETTY_NAME` (becomes `msbos (base Fedora <version>)`); `ID`, `ID_LIKE`, `VERSION_ID`,
  `CPE_NAME` and `REDHAT_*` stay untouched because dnf, the repos and `require_fedora` depend on
  them. There is no official drop-in — `os-release(5)` on systemd 262 has no
  `/etc/os-release.d`. `msbos-doctor` warns when the two files diverge (Fedora upgrade) or when
  the fedora-release symlink is back.
- **Wallpapers**: installs the helper and images in `/usr/share/msbos-walls/`.
- **greetd**: renders the login screen into `/etc/greetd/config.toml` — with `cage` + `gtkgreet`
  (`cage -s -- gtkgreet -c start-hyprland -s /etc/greetd/msbos-greet.css -b <wallpaper>`) when both
  exist, otherwise the text `tuigreet`; preserves the package's `/etc/pam.d/greetd`
  when it already has `pam_selinux`.
- **Zed**: installs `assets/zed/` once and the `zed-python` REPL kernelspec.
- **AI agent** (`--agents`, optional): `pi` installs Pi (`pi.dev/install.sh`) and clones
  `agents-config` from the `pi` branch; `opencode` installs the v2 CLI and clones `main`. Both run
  the repo's `sync.sh`.
- **Defaults**: Brave as browser; Dolphin, KWrite, Gwenview, Okular, Dragon and Elisa through
  `xdg-mime`.
- **Terminal**: alacritty and `.zshrc` once; sets zsh as the shell and ensures the path is in
  `/etc/shells` (required by the greeter sync's `pkexec`).
- **Autostart**: installs the patched seapplet and disables XwaylandVideoBridge
  (`Hidden=true`), which becomes a ghost window without the Plasma tray.
- **Permissions**: adjusts ownership of the user's files (`~/.config/hypr`,
  `~/.config/quickshell` and so on).

### `60-agent-skill.sh` — privileged helper and agent skill

- **Helper** `/usr/local/libexec/msbos-priv` (root, not writable by group/others, SELinux
  label `bin_t`): it is the only root path for an AI agent. It accepts only `dnf-install`,
  `dnf-simulate-remove`, `dnf-remove`, `dnf-upgrade [--refresh]` and
  `svc-enable|disable|restart`, with names validated by regex (no glob, path, URL or option)
  and a protected-package list. `dnf-upgrade` upgrades the whole system (no package names)
  and aborts if the transaction would remove a protected package; **the helper never reboots
  or powers off the machine**. `--dry-run` validates arguments and checks the protected list
  without privileges.
- **Polkit**: installs `org.msbos.priv.policy` (auth_admin) and warns when `hyprpolkitagent`
  is not running in the session — without it `pkexec` cannot open the password window.
- **Root lists**: `/etc/msbos/{allowed-units,protected}.list`, installed once; the agent
  does not edit them.
- **Audit trail**: `/var/log/msbos/actions.log` (0750 root) records `EXEC`,
  `SIMULATE-REMOVE`, `DENY` and `RESULT rc=` for every call.
- **Skill**: copies `assets/agents/skills/msbos/` to `~/.agents/skills/msbos/` (project files
  always updated, with backup; `references/local.md` once) and creates
  `~/.local/state/msbos/agent-backups/`.

## Assets and file ownership

`assets/` mirrors the destination paths and is installed through `install_file`,
`install_file_once` or `render_file`. The `assets/selinux/` folder is the exception: it holds
CIL modules installed through `semodule`, not copied files.

| Type | Examples | Policy |
|---|---|---|
| Personal config | `hypr/hyprland.lua`, `hypr/hypridle.conf`, `hypr/hyprlock.conf`, `.zshrc`, `alacritty.toml`, `zed/*` | `install_file_once` — never overwrites |
| Project config | `quickshell/*.qml`, `/etc/xdg/plasma-welcomerc`, GTK/dconf theme, `profile.d`, wallpapers, helpers, `applications/msbos-usuarios.desktop`, `xdg-desktop-portal/hyprland-portals.conf` | `install_file` — updates with backup |
| Third-party repo | `yum.repos.d/hyprland-copr.repo` (the `nett00n/hyprland` COPR, with `excludepkgs=quickshell*`) | `install_file` |
| SELinux modules | `assets/selinux/*.cil` | Installed through `semodule` |
| Agent helper and skill | `assets/libexec/msbos-priv`, `assets/polkit/*.policy`, `assets/agents/skills/msbos/*` | `install_file` (helper 755 root with `bin_t`, policy 644); `references/local.md` once |

## Idempotency, backups and state

- **Every step can run again.** Detection happens before acting (`rpm -q`, `command -v`,
  existence of files/units).
- **Backups**: overwritten files get an `.msbos-bak` on the first write; an existing backup
  is never overwritten.
- **State**: `/var/lib/msbos/steps/<step>` stores the completion date/time. Dry-run writes
  nothing.
- **Failure**: `install.sh` stops, prints the exit code and tells you to run everything again
  or just the failed step.
- **Dry-run**: installs nothing, removes nothing, writes nothing and does not access the
  network. Use `DRY_RUN=1 bash scripts/NN-*.sh` to simulate a single step without root.

## Session safety and SELinux

- **Nothing is stopped during installation.** Masking plasmalogin/gdm/sddm and enabling greetd
  only applies on the next boot.
- **Plasma removal at boot**: the plasmalogin/plasma-* `%preun` touches systemd services and
  would kill the session in the middle of the dnf transaction. That is why removal is done by
  `msbos-remove-plasma.service`, before login. The script temporarily moves the dnf
  protection aside, simulates the transaction and aborts if a kept package would be removed,
  protects the packages that keep KDE apps working — including `plasma-workspace-libs` (Users
  module) — and, if it fails, retries on the next boot. Removal uses `--no-autoremove` to keep
  the shell's dependencies.
- **PAM**: `/etc/pam.d/greetd` needs `pam_selinux`; without it, the session's `systemctl --user`
  is denied and the session returns to the login screen. The installer preserves the package file and
  only restores the project version when it detects an old file without `pam_selinux`.
- **SELinux**: the greeter home context (`xdm_var_lib_t`) and the
  `msbos-loadkeys-dontaudit` module avoid AVCs/false positives at login.

## Project decisions

| Decision | Reason |
|---|---|
| **Route C** (script over an existing Fedora) | No ISO, no build infrastructure; uses the already-installed base and hardware |
| **Keep KDE apps** | The user gets a lean desktop without losing Dolphin, Konsole, Kate, Okular, etc. |
| **Breeze Dark** | It is KDE's default dark theme; apps stay consistent with the ecosystem |
| **Hyprland via COPR** | The only way to get the compositor on Fedora 44/45 (Fedora does not package it); `excludepkgs=quickshell*` protects the only official package the COPR also publishes |
| **Shell written in the repo (quickshell)** | Bar, launcher and dock are versioned `.qml` files: the look belongs to the project and ships with it, with no third-party app in the middle |
| **Personal configs only once** | Re-running the installer does not eat shortcuts, themes and user tweaks |
| **Nothing is stopped in the live session** | Avoids killing the installer and the session in the middle of a dnf transaction |
| **No automatic updates** | The user controls when to update (`dnf-automatic` is disabled) |

## Verification and CI

There is no `package.json`, `Makefile` or automated test suite in the repo. Local verification
is:

```bash
# "bash -n f1 f2 f3" only validates the FIRST file (the others become $1, $2...).
# Hence the loop and the shebang filter (assets/bin/msbos-seapplet is Python).
scripts=()
for f in install.sh bootstrap.sh lib/common.sh scripts/*.sh assets/bin/* assets/libexec/*; do
  first="$(head -n1 "$f")"
  case "$first" in
    *bash*|*'/sh'*|*dash*|*ksh*) scripts+=("$f") ;;
  esac
done
for f in "${scripts[@]}"; do bash -n "$f" || exit 1; done

shellcheck -S warning "${scripts[@]}"
./install.sh --dry-run
```

CI in `.github/workflows/ci.yml` runs six jobs on every push/PR — three in a `fedora:44`
container, one more on `fedora:44` for the agent skill, and the rebranding and site jobs
directly on the runner:

1. **syntax** — `bash -n` on every file with a shell shebang (one file at a time).
2. **lint** — `shellcheck -S warning`.
3. **dry-run** — creates a `ci` user (UID 1000) and runs `./install.sh --dry-run --user ci`,
   and requires that no step touches the network.
4. **rebranding** — `tests/rename-guard.sh`: blocks the old names outside the
   migration/detection scripts and the historical documentation.
5. **agent-skill** — phase 1 of `tests/agent-skill/run.sh`: validates the privileged helper
   assets and the `msbos-priv` argument matrix, without root.
6. **site** — runs `python3 web/build.py` (checks links and anchors in the generated pages) and
   fails if the committed `.html` in `web/` is out of date with the `.md`.

## Development: adding a step

1. Create `scripts/60-foo.sh` with `#!/usr/bin/env bash`, `set -euo pipefail` and the
   `lib/common.sh` source:

   ```bash
   #!/usr/bin/env bash
   # 60-foo.sh — what the step does.
   set -euo pipefail
   source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"
   require_fedora
   ```

2. Use `run_cmd`/`run_sh` for anything that changes the system and `install_file`/
   `install_file_once`/`render_file` for files. Never `cp` directly.
3. Respect `DRY_RUN`, `YES`, `SKIP_REMOVE`, `TARGET_USER` and `GPU_PROFILE` when relevant.
4. End with `ok "..."`; essential failures use `err ...; exit 1`; optional packages use
   `|| warn ...`.
5. Test:

   ```bash
   DRY_RUN=1 bash scripts/60-foo.sh
   bash -n scripts/60-foo.sh
   shellcheck -S warning scripts/60-foo.sh
   ./install.sh --dry-run
   ```

Conventions: everything in Portuguese (comments, logs and messages), strict Bash, `dnf` with
`--setopt=install_weak_deps=0`, commands as the target user through `runuser -u ... -- env
HOME=...`, and `# shellcheck disable=SCxxxx` when the linter complains for a justified reason.
`install.sh` runs the steps with `bash`, so the executable bit is not required, but repo
scripts are executable by convention.
