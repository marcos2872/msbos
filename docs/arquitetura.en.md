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
scripts/00-migrate-names.sh # migrate an old install (no-op on a fresh install)
scripts/10-gpu.sh       # GPU detection + drivers
scripts/20-stack.sh     # stack packages, GNOME apps, ghostty + LinuxToys
scripts/25-devtools.sh  # gcc, Rust, Node/nvm, pnpm/yarn, virtualization
scripts/30-services.sh  # greetd, daemons, tuned/oomd, rootless podman, SELinux
scripts/40-tuning.sh    # zram, sysctls, btrfs, governor, oomd
scripts/50-configs.sh   # niri, Noctalia, dark theme, greetd, wallpapers, Zed, zsh
scripts/55-niri-zoom.sh # opt-in: builds the niri fork with per-output zoom
scripts/60-agent-skill.sh # privileged helper (polkit), root lists and agent skill
scripts/99-cleanup-legacy.sh # removes artifacts from earlier generations (no-op on a fresh install)
assets/                 # installed files (configs, helpers, units, wallpapers)
tests/                  # minimal base regressions, rename-guard, packages, agent skill
kickstart/              # example %post for unattended installs
iso/                    # build.sh: netinst ISO with the kickstart (assets/iso/msbos.ks.in)
.github/workflows/ci.yml # eight jobs: bash -n, shellcheck, dry-run, iso, packages, rebranding, skill and site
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
- `install_file_once` guarantees that `~/.config/niri/config.kdl`, `~/.zshrc`, Noctalia's
  `config.toml` and other personal files are **never** overwritten.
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
| `NO_GREETER` | `0` | `1` skips the Terra repo and the Noctalia Greeter |
| `TARGET_USER` | empty | Target user; when empty, resolves `SUDO_USER`/UID ≥ 1000 |
| `GPU_PROFILE` | `auto` | `auto`, `intel`, `amd`, `nvidia`, `hybrid` or `none` |

The bootstrap adds `MSBOS_REF`, `MSBOS_REPO`, `MSBOS_URL` and `MSBOS_KEEP`.
Steps also read `FEDORA_VERSION`, exported by `require_fedora`.

## The seven base steps + the opt-in zoom + migration

Besides the seven base steps below, `install.sh` runs `55-niri-zoom.sh` when called with
`--with-niri-zoom` (builds the per-output zoom fork; a no-op without the flag),
`00-migrate-names.sh` (prepares an old installation without deleting anything) and
`99-cleanup-legacy.sh` (removes old artifacts after the new ones exist). On a fresh
installation the two migration steps are no-ops.

### `10-gpu.sh` — detection and drivers

- Reads `/sys/bus/pci/devices/*` (class `03xx`) and already-loaded modules (`nvidia`, `amdgpu`,
  `i915`/`xe`).
- Profiles: `auto` (detect), `intel`, `amd`, `nvidia`, `hybrid`, `none`.
- **NVIDIA**: requires RPM Fusion (free + nonfree, a fatal prerequisite on the NVIDIA path),
  installs `akmod-nvidia`
  and builds the module before reboot. Adds `nvidia-drm.modeset=1` to the kernel through
  `grubby` and installs `profile.d/msbos-nvidia.sh` with GLX offload. On hybrid setups,
  keeps the iGPU on Mesa and microcode. With Secure Boot enabled, warns that the akmod key
  must be enrolled.
- **Intel/AMD**: installs `mesa-dri-drivers` and microcode (`microcode_ctl` or
  `amd-ucode-firmware`).
- **none**: warns that rendering will use software (llvmpipe) — niri does not support that by
  design.

The effective driver only applies after reboot.

### `20-stack.sh` — stack, apps and terminal

- **RPM Fusion**: enables `free` + `nonfree` every time, before any package
  (`enable_rpmfusion` in `lib/common.sh`, idempotent through `rpm -q`). It is the system repo for
  proprietary drivers, `freeworld`/VA-API and nonfree packages; a failure here only warns — only
  the NVIDIA path in `10-gpu` makes the repo mandatory.
- **Core**: `greetd`, `niri`, `noctalia`, `jemalloc`, PipeWire/WirePlumber, portals
  (`xdg-desktop-portal` + `-gtk` + `-gnome`), polkit, udisks2/gvfs (+ `gvfs-smb`), NetworkManager
  (+ `-wifi`), tuned, Noto fonts, the Breeze cursor, `gnome-keyring` (+ `-pam`, which unlocks the
  keyring at login), `flatpak`, `zram-generator`, plymouth and the
  Plymouth spinner theme.
- **Power**: `tuned-ppd`; an existing `power-profiles-daemon` is swapped out (it conflicts with tuned).
- **Utilities**: fastfetch, brightnessctl, playerctl, ntfs-3g, exfatprogs, dosfstools, an emoji
  font, `xdg-user-dirs`, `swaybg`, `wlsunset`, `ddcutil`, `pipewire-alsa`, `alsa-sof-firmware` and
  `alsa-ucm` (audio on recent laptops). With an Intel driver (`iwlwifi`/`btintel`), Intel's Wi-Fi
  and Bluetooth firmware, which the "Minimal Install" leaves out.
- **GNOME apps**: `nautilus`, `gnome-text-editor`, `papers`, `loupe`, `file-roller`,
  `gnome-calculator`, `baobab`, `gnome-disk-utility`, `gnome-system-monitor`,
  `seahorse`, `decibels`, `showtime` and `mate-polkit` (the session's polkit agent), plus the
  GStreamer codecs and Nautilus thumbnailers (only recommended by the apps). They go in a single
  transaction with `--skip-unavailable`: a package missing from the repos warns instead of
  aborting. `tests/pacotes-resolvem.sh` (CI job `pacotes`) checks they all exist and resolve. Without
  ghostty (COPR down), `foot` is installed as a fallback terminal.
- **Terminal**: `ghostty` (COPR `scottames`, installed as the asset
  `assets/yum.repos.d/copr-ghostty.repo`) plus zsh, autosuggestions, syntax highlighting, fzf,
  bash-completion and the JetBrains Mono font.
- **App gallery**: `linuxtoys` (COPR `psygreg`, asset `yum.repos.d/copr-linuxtoys.repo`), always
  installed. It is a GTK3 app that installs software from its own curation with root and registers
  MIME handlers for `.rpm`/`.deb`/AppImage; if the COPR goes down, it only warns.
- **Containers**: `lazydocker` (Fedora repo or release binary with verified sha256) and
  `podman-docker`.
- **Bluetooth**: always installs `bluez`; the service only starts when an adapter exists (a
  dongle plugged in later works without reinstalling).
- **Greeter**: without `--no-greeter`, adds the Terra repo and installs `noctalia-greeter`; on
  failure it warns and greetd uses the default greeter.
- **Optional apps**: they come from the selection screen (`MSBOS_WITH`). Brave and ONLYOFFICE
  through official repos, SSH_Orchestrator through the GitHub release RPM, LocalSend through the
  official Flathub flatpak.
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

- Masks `gdm` and `sddm` (when present), enables `greetd` and sets the boot target to
  `graphical.target` (Minimal Install boots into `multi-user.target`, and greetd is only pulled
  in by the graphical target). Nothing is stopped in the current session.
- Always creates the `greeter` user (Noctalia Greeter and the `agreety` fallback run as it), sets the SELinux
  `xdm_var_lib_t` context for `/var/lib/noctalia-greeter` and runs `restorecon`.
- Installs the local SELinux module `msbos-loadkeys-dontaudit`, which silences the benign
  `loadkeys` false positive on the session VT.
- Enables `avahi-daemon` when printing is selected or CUPS already exists; otherwise disables
  Avahi. Disables `cups` (the `cups.socket` stays for on-demand printing), `sssd`,
  `fprintd`, `dnf-automatic` (+ timer, masked), `systemd-pstore`. `bluetooth` stays
  enabled: it only starts when an adapter exists. Updates stay with DNF.
- Re-enables `cups.socket` when CUPS is installed (disabling `cups.service` removes it).
- Enables `tuned` (with `tuned-ppd`), `podman.socket` and `systemd-oomd`; with `podman-docker`,
  creates the `/var/run/docker.sock` compatibility symlink and enables the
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
- **tuned**: with `tuned-ppd`, sets `performance` through PPD only without a battery;
  without `tuned-ppd`, applies `latency-performance`.

### `50-configs.sh` — final configuration

- **niri**: installs `~/.config/niri/config.kdl` once and the `/etc/niri/config.kdl`
  fallback always (with backup).
- **niri portal**: `~/.config/xdg-desktop-portal/niri-portals.conf` uses the GNOME backend
  (ScreenCast and FileChooser through Nautilus) with GTK as fallback, and routes the Secret
  interface to `gnome-keyring`.
- **Noctalia**: `config.toml` once; `90-greeter-sync.toml` and
  `91-widget-control-center.toml` are updated; palettes with backup; `settings.toml` and
  plugins only when absent. The embedded `settings.toml` declares `config_version = 16`
  (the highest schema F44's noctalia 5.4.1 accepts — with 20 the shell rejects the whole
  file at boot); F45's 5.6.0 migrates it to 20 keeping the layout. An already installed
  `settings.toml` asking for a newer schema than ours is replaced (the old one goes to
  `.msbos-bak`), otherwise the session stays on defaults.
- **Dark theme**: installs `gtk-3.0`/`gtk-4.0/settings.ini` and the dconf default
  (`color-scheme=prefer-dark`, `breeze_cursors` cursor) and applies `gsettings` as the user.
  There is no theme of its own: libadwaita ignores user themes by design.
- **Secret Service**: installs nothing — the D-Bus `.service` ships with the `gnome-keyring`
  package, which publishes `org.freedesktop.secrets` on demand.
- **Plymouth and branding**: creates the `msbos` boot theme from the spinner, replaces the
  watermark, installs the logo and avatar (`~/.face`).
- **System identity**: generates `/etc/os-release` from `/usr/lib/os-release`, changing only
  `NAME`/`PRETTY_NAME` (becomes `msbos (base Fedora <version>)`); `ID`, `ID_LIKE`, `VERSION_ID`,
  `CPE_NAME` and `REDHAT_*` stay untouched because dnf, the repos and `require_fedora` depend on
  them. There is no official drop-in — `os-release(5)` on systemd 262 has no
  `/etc/os-release.d`. `msbos-doctor` warns when the two files diverge (Fedora upgrade) or when
  the fedora-release symlink is back.
- **Wallpapers**: installs the helper and images in `/usr/share/msbos-walls/`.
- **greetd**: chooses Noctalia Greeter (with the mascot bundle) or the default greeter;
  preserves the package's `/etc/pam.d/greetd` when it already has `pam_selinux`; enables
  passwordless sync through Polkit and triggers Sync Now (when a Noctalia session already
  exists; on a clean install, the `msbos-greeter-sync` autostart does the first sync at
  login).
- **Zed**: installs `assets/zed/` once and the `zed-python` REPL kernelspec.
- **AI agent** (`--agents`, optional): `pi` installs Pi (`pi.dev/install.sh`) and clones
  `agents-config` from the `pi` branch; `opencode` installs the v2 CLI and clones `main`. Both run
  the repo's `sync.sh`.
- **Defaults**: Brave as browser; Nautilus, Text Editor, Loupe, Papers, Showtime, File Roller
  and Decibels through `xdg-mime`.
- **Terminal**: ghostty and `.zshrc` once; sets zsh as the shell and ensures the path is in
  `/etc/shells` (required by the greeter sync's `pkexec`).
- **Autostart**: installs the patched seapplet
  and installs `msbos-greeter-sync`, which syncs the appearance with the greeter on the
  first login (marker in `~/.local/state/msbos/greeter-sync.done`).
- **Permissions**: adjusts ownership of the user's files and, when a Noctalia session exists,
  triggers the final greeter sync.

### `55-niri-zoom.sh` — per-output zoom (opt-in)

Only runs with `--with-niri-zoom` (`WITH_NIRI_ZOOM=1`); without the flag it is a no-op. It
builds the pinned commit of PR niri-wm/niri#3246 plus the local patch
(`assets/niri-zoom/niri-zoom-anchored.patch`) in a Fedora 44 container and installs
`/usr/local/bin/niri` (the package's `/usr/bin/niri` stays intact), with a version marker for
idempotency. It installs `~/.config/niri/zoom.kdl` (`movement-mode "anchored"` +
`pan-modifier "super"`, `Mod+Alt+scroll`, reset and lock) and appends `include "zoom.kdl"` to
the user's config with a backup and validation; if the config becomes invalid, it restores
the backup. It also installs the `msbos-zoom-reset` and `msbos-niri-zoom-remove` helpers.
Under `--dry-run` it does not access the network, call podman or build anything.

### `60-agent-skill.sh` — privileged helper and agent skill

- **Helper** `/usr/local/libexec/msbos-priv` (root, not writable by group/others, SELinux
  label `bin_t`): it is the only root path for an AI agent. It accepts only `dnf-install`,
  `dnf-simulate-remove`, `dnf-remove`, `dnf-upgrade [--refresh]` and
  `svc-enable|disable|restart`, with names validated by regex (no glob, path, URL or option)
  and a protected-package list. `dnf-upgrade` upgrades the whole system (no package names)
  and aborts if the transaction would remove a protected package; **the helper never reboots
  or powers off the machine**. `--dry-run` validates arguments and checks the protected list
  without privileges.
- **Polkit**: installs `org.msbos.priv.policy` (auth_admin) and warns when the mate-polkit
  agent is not running in the session — without it `pkexec` cannot open the password window.
- **Root lists**: `/etc/msbos/{allowed-units,protected}.list`, installed once; the agent
  does not edit them.
- **Audit trail**: `/var/log/msbos/actions.log` (0750 root) records `EXEC`,
  `SIMULATE-REMOVE`, `DENY` and `RESULT rc=` for every call.
- **Skills**: copies `assets/agents/skills/msbos/` to `~/.agents/skills/msbos/`
  (project files always updated, with backup; `references/local.md` once), copies
  `assets/agents/skills/noctalia-plugin/` to `~/.agents/skills/noctalia-plugin/` (always
  updated) and creates `~/.local/state/msbos/agent-backups/`.

## Assets and file ownership

`assets/` mirrors the destination paths and is installed through `install_file`,
`install_file_once` or `render_file`. The `assets/selinux/` folder is the exception: it holds
CIL modules installed through `semodule`, not copied files.

| Type | Examples | Policy |
|---|---|---|
| Personal config | `niri/config.kdl`, `noctalia/config.toml`, `.zshrc`, `ghostty/config`, `zed/*` | `install_file_once` — never overwrites |
| Project config | `/etc/niri/config.kdl`, GTK/dconf theme, wallpapers, helpers, `xdg-desktop-portal/niri-portals.conf` | `install_file` — updates with backup |
| GUI state | `~/.local/state/noctalia/settings.toml`, plugins | Only installs when absent |
| SELinux modules | `assets/selinux/*.cil` | Installed through `semodule` |
| Agent helper and skills | `assets/libexec/msbos-priv`, `assets/polkit/*.policy`, `assets/agents/skills/{msbos,noctalia-plugin}/*` | `install_file` (helper 755 root with `bin_t`, policy 644); `references/local.md` once |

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

- **Nothing is stopped during installation.** Masking gdm/sddm (when present) and enabling
  greetd only applies on the next boot; nothing is removed from the live session.
- **PAM**: `/etc/pam.d/greetd` needs `pam_selinux`; without it, the session's `systemctl --user`
  is denied and niri returns to the login screen. The installer preserves the package file and
  only restores the project version when it detects an old file without `pam_selinux`.
- **SELinux**: the greeter home context (`xdm_var_lib_t`) and the
  `msbos-loadkeys-dontaudit` module avoid AVCs/false positives at login.

## Project decisions

| Decision | Reason |
|---|---|
| **Route C** (script over an existing Fedora) | This is the main path: uses the already-installed base and hardware, with no build infrastructure |
| **Optional ISO** (`iso/build.sh`) | Netinst remaster with an embedded kickstart: reuses Fedora's Anaconda (signed, Secure Boot intact) instead of maintaining our own installer |
| **GNOME apps** | Everyday apps come from GNOME (GTK/libadwaita), which keeps the look consistent and drops Qt/KIO from the system |
| **GNOME dark** | libadwaita ignores user themes by design; what counts is `color-scheme` |
| **Noctalia in two layers** | Style in `config.toml`, GUI state in `settings.toml`; GUI customization survives |
| **Personal configs only once** | Re-running the installer does not eat shortcuts, themes and user tweaks |
| **Nothing is stopped in the live session** | Avoids killing the installer and the session in the middle of a dnf transaction |
| **No automatic updates** | The user controls when to update (`dnf-automatic` is disabled) |

## Verification and CI

There is no `package.json`, `Makefile` or unit test suite; what exists are regression scripts in
`tests/` (minimal base, Noctalia's `settings.toml`, dnf packages, rebranding and the agent
skill). Local verification is:

```bash
# "bash -n f1 f2 f3" only validates the FIRST file (the others become $1, $2...).
# Hence the loop and the shebang filter (assets/bin/msbos-seapplet is Python).
scripts=()
for f in install.sh bootstrap.sh lib/common.sh scripts/*.sh assets/bin/* assets/libexec/* assets/niri-zoom/*.sh; do
  first="$(head -n1 "$f")"
  case "$first" in
    *bash*|*'/sh'*|*dash*|*ksh*) scripts+=("$f") ;;
  esac
done
for f in "${scripts[@]}"; do bash -n "$f" || exit 1; done

shellcheck -S warning "${scripts[@]}"
bash tests/base-minima-regressoes.sh   # needs util-linux-script
./tests/noctalia-settings-guard.sh
./tests/pacotes-resolvem.sh           # queries dnf; slow, runs in CI
./install.sh --dry-run
```

CI in `.github/workflows/ci.yml` runs eight jobs on every push/PR — five in a `fedora:45`
container, one more on `fedora:45` for the agent skill, and the rebranding and site jobs
directly on the runner:

1. **syntax** — `bash -n` on every file with a shell shebang (one file at a time).
2. **lint** — `shellcheck -S warning`.
3. **dry-run** — creates a `ci` user (UID 1000) and runs `./install.sh --dry-run --user ci`,
   also with `--with-niri-zoom` (step `55` validates the assets without network or builds).
4. **iso** — `bash iso/build.sh --dry-run`: renders the kickstart, validates it with `ksvalidator`
   and checks that every id in the selection exists in the catalog — no network, no ISO built.
5. **pacotes** — `tests/pacotes-resolvem.sh`: the `20-stack.sh` lists (with the ghostty and
   linuxtoys COPRs) go through a `dnf install --assumeno`, which flags a missing name or a conflict.
6. **rebranding** — `tests/rename-guard.sh`: blocks the old names outside the
   migration/detection scripts and the historical documentation.
7. **agent-skill** — phase 1 of `tests/agent-skill/run.sh`: validates the privileged helper
   assets and the `msbos-priv` argument matrix, without root.
8. **site** — runs `python3 web/build.py` (checks links and anchors in the generated pages) and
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
3. Respect `DRY_RUN`, `YES`, `TARGET_USER` and `GPU_PROFILE` when relevant.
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
