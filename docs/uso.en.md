# Daily use

[Português](uso.md) · [English](uso.en.md)

After rebooting, **greetd** presents the **niri** session. Noctalia v5 draws the bar, launcher,
notifications, OSD and lock screen; apps (GNOME/GTK) use GNOME's dark theme and the terminal
is **ghostty**.

## Shortcuts

The shortcuts below are the defaults installed in `~/.config/niri/config.kdl`. If you edit the
file, your choices are preserved when the installer runs again.

### Noctalia and apps

| Shortcut | Action |
|---|---|
| `Super+Space` or `Super+D` | Noctalia launcher |
| `Super+S` | Control center |
| `Super+Shift+Comma` | Noctalia settings |
| `Super+P` | Display manager (Niri Displays plugin) |
| `Alt+Tab` | Window switcher (hold to navigate) |
| `Super+Alt+L` | Lock the session |
| `Super+T` / `Super+Shift+T` | Terminal (ghostty) |
| `Super+B` | Brave |
| `Super+E` | Zed |
| `Print` | Screenshot (niri UI) |
| `Ctrl+Print` | Full-screen screenshot |
| `Alt+Print` | Focused-window screenshot |
| `Super+Shift+D` | Toggles the normal-desktop mode (everything floating) |

### Windows and columns (niri)

| Shortcut | Action |
|---|---|
| `Super+O` | Overview |
| `Super+Q` | Close the window |
| `Super+Arrows` or `Super+H/J/K/L` | Focus column/window |
| `Super+Ctrl+Arrows` or `Super+Ctrl+H/J/K/L` | Move column/window |
| `Super+Shift+Arrows` or `Super+Shift+H/J/K/L` | Focus the neighboring monitor |
| `Super+Shift+Ctrl+Arrows` or `Super+Shift+Ctrl+H/J/K/L` | Move the column to another monitor |
| `Super+R` / `Super+Shift+R` | Cycle preset column width (forward/backward) |
| `Super+Ctrl+Shift+R` | Cycle preset window height |
| `Super+Ctrl+R` | Reset window height |
| `Super+Minus` / `Super+Equal` | Decrease/increase column width |
| `Super+Shift+Minus` / `Super+Shift+Equal` | Decrease/increase window height |
| `Super+F` | Maximize the column |
| `Super+Shift+F` | Fullscreen |
| `Super+M` | Maximize the window to the edges |
| `Super+Ctrl+F` | Expand the column to the available width |
| `Super+C` / `Super+Ctrl+C` | Center the column / visible columns |
| `Super+V` | Toggle floating window |
| `Super+Shift+V` | Switch focus between floating and tiling |
| `Super+W` | Toggle column tabbed display |
| `Super+Comma` / `Super+Period` | Consume window into column / expel from column |
| `Super+BracketLeft` / `Super+BracketRight` | Consume or expel to the left/right |
| `Super+Shift+Slash` | Hotkey overlay |
| `Super+Shift+P` | Power off monitors |
| `Super+Shift+E` or `Ctrl+Alt+Delete` | Quit niri |
| `Super+Escape` | Inhibit compositor shortcuts |

### Workspaces

| Shortcut | Action |
|---|---|
| `Super+1`…`Super+9` | Go to workspace 1…9 |
| `Super+Ctrl+1`…`Super+Ctrl+9` | Move the column to workspace 1…9 |
| `Super+U` / `Super+I` or `Super+Page_Down` / `Super+Page_Up` | Workspace down/up |
| `Super+Ctrl+U` / `Super+Ctrl+I` | Move the column to the workspace down/up |
| `Super+Shift+U` / `Super+Shift+I` | Move the workspace down/up |
| `Super+Home` / `Super+End` | First/last column |
| `Super+Ctrl+Home` / `Super+Ctrl+End` | Move the column to the first/last position |

Everything else (mouse wheel with `Super`, resizing, etc.) follows niri's defaults. The full
compositor reference is at <https://github.com/YaLTeR/niri/wiki>.

## Niri zoom (optional)

With the installation done with `--with-niri-zoom`, the compositor gains per-monitor
accessibility zoom. To install it later on a system that already runs msbos, the step-by-step is
in [installation](instalacao.en.md#niri-zoom-optional).

The installer's selection screen asks this at the end: **standard niri** (the Fedora package,
already selected) or **niri with zoom** (the msbos fork in `/usr/local/bin/niri`, with the system
package untouched). Without a terminal the standard applies; the non-interactive path is
`--with-niri-zoom`.

| Shortcut | Action |
|---|---|
| `Super+Alt+scroll` | Adjusts zoom on the focused monitor |
| `Super+Alt+=` / `Super+Alt+-` | Zoom in/out with the keyboard |
| `Super+Alt+0` | Unlocks and resets to 1.0 |
| `Super+Alt+Z` | Locks/unlocks the focal point |

The viewport anchors at the cursor and does **not** follow the mouse by itself. Hold `Super`
and move the mouse to pan; when you release it, the zoom stays at the last point. Since
`Super+Alt+scroll` also holds `Super`, the zoom follows the cursor during the gesture and
stops when you let go.

msbos sets `zoom-filter-threshold 4.0`: up to 4× the magnification is interpolated (smooth, no
blocks) and only from 4× up to the 6× `max-zoom` does niri use crisp pixels. niri's default is
2.0, which made the screen blocky as early as 2×. To change it, edit `~/.config/niri/zoom.kdl`.

To remove the fork and return to the package's niri:

```bash
sudo msbos-niri-zoom-remove
```

## Normal-desktop mode (everything floating)

niri is a **scrollable-tiling** compositor: windows become columns and the workspace scrolls
horizontally. There is no "turn tiling off" — but you can make the desktop behave like a regular
one, with every window **floating** (in niri, a floating window lives on a plain 2D space: no
columns, no scrolling).

msbos ships this as a switch rather than a fixed config:

```bash
msbos-niri-float on       # everything floating (normal desktop)
msbos-niri-float off      # back to scrollable tiling
msbos-niri-float          # toggle
msbos-niri-float status   # show the current mode
```

Or with the **`Super+Shift+D`** shortcut. The change is immediate: the helper rewrites the
`~/.config/niri/float-all.kdl` fragment (included by `config.kdl`) and niri reloads by itself —
no window is closed and the state survives logins.

Windows that are **already open** switch too: the window rule only reaches the next ones, so the
helper converts the existing ones one by one over IPC (on `off` they go back to tiling). It is
idempotent: running `on` again changes nothing when everything is already floating.

With the mode on:

| Shortcut | Action |
|---|---|
| `Super` + left button | Drag the window |
| `Super` + right button | Resize |
| `Super+M` | Maximize to the screen edges |
| `Super+V` | Send the focused window back to tiling (just that one) |
| `Super+Shift+V` | Switch focus between floating and tiling |

What you lose: there is no half-screen snap shortcut (as in traditional desktops) — two apps side by side become
manual mouse work. Workspaces, `Alt+Tab`, the `Super+P` display manager, the bar and the lock
screen stay the same.

## Noctalia v5

Noctalia is the desktop shell: bar, launcher, notifications, OSD, control center, lock screen
and wallpaper. The default look is a **translucent bar at the top** with Noctalia's builtin
palette (`Noctalia`, the same one the shell uses unmodified): icon-less items, the System Monitor
capsule at the start, the taskbar in the centre, glass panels and faster animations. The dock is
off — open apps show up in the taskbar.

### The two configuration layers

Noctalia v5 assembles its configuration in layers. Two matter in msbos:

| Layer | File | Contents | Written by |
|---|---|---|---|
| Style | `~/.config/noctalia/config.toml` | Theme, palette, bar, dock, panels, animations | msbos (installed once; you may edit) |
| State/GUI | `~/.local/state/noctalia/settings.toml` | Widget lists, wallpaper, plugins, lock-screen geometry, persisted `[dock]` | The Noctalia GUI |

`settings.toml` is read **last** and wins key by key. So if an appearance change “does not
stick”, there is almost always a duplicate key there. `config.toml` holds style;
`settings.toml` holds what the GUI rewrites. Avoid editing `settings.toml` by hand.

Supporting files in `~/.config/noctalia/`:

- `90-greeter-sync.toml` — enables Auto-Sync of the appearance with the login screen (msbos
  updates this file).
- `91-widget-control-center.toml` — control-center icon in the bar (rendered with the user's
  home path).
- Palette: msbos ships **none**. The theme uses Noctalia's builtin palette, and a palette
  picked in the GUI (Settings → Appearance) lives in `settings.toml`, which wins over
  `config.toml` — so it survives installer re-runs.

Default plugins enabled in `settings.toml`: **tmelik/system-monitor** (the capsule at the
start of the bar, with CPU, GPU, RAM, disk and network in one widget; left click opens the
System tab of the control center) and **raycursive/niri-displays** (displays, on `Super+P`). Community plugins live in
`~/.local/state/noctalia/plugins/`; local plugins live in `~/.local/share/noctalia/plugins/`
(the msbos one — `niri-displays` — is copied from
`assets/noctalia/`). The installer only copies a plugin when it does not exist yet.

### Wallpaper

**Noctalia owns the wallpaper.** The default is
`/usr/share/msbos-walls/wp11280214-rx7-4k-wallpapers.jpg`, set in `settings.toml`. Change
it through Noctalia itself (Settings → Wallpaper) — the choice is persisted and Auto-Sync
carries it to the login screen.

The `msbos-wallpaper` helper is a **fallback** for sessions without Noctalia: it uses
`swaybg` and looks for the first image in alphabetical order in:

1. `~/.config/msbos-walls/` (user, takes precedence)
2. `/usr/share/msbos-walls/` (system)

Accepted formats: PNG, JPG/JPEG and WebP. With no images, it uses the solid color `#0B0B0D`.
The helper's `spawn-at-startup` is commented out in `config.kdl` precisely because Noctalia
already handles the wallpaper.

## App theme: GNOME dark

msbos does not install a theme of its own. Apps are GTK/libadwaita and use **GNOME's default
dark theme**; Noctalia keeps its own look (it is not Qt/GTK).

- **libadwaita/GTK4**: user themes are ignored by design; what counts is
  `color-scheme=prefer-dark` (read by libadwaita itself and by the portal).
- **GTK3**: `~/.config/gtk-3.0/settings.ini` and `gtk-4.0/settings.ini`, the system default in
  `/etc/dconf/db/local.d/00-msbos-dark` and the user's `gsettings` set `gtk-theme=Adwaita`,
  `color-scheme=prefer-dark` and the `breeze_cursors` cursor (the project's cursor).
- **Vault**: `gnome-keyring` is the session's Secret Service; the D-Bus `.service` ships with
  the package and any app activates it on demand. `mate-polkit` is the authentication agent.

The installer only **completes what is missing** (dconf keys and theme files): a choice you
made in a GUI is preserved. Theme files owned by the project (GTK and dconf) are updated with
a backup.

## System name (`msbos` everywhere)

The system presents itself as **msbos** wherever the distro identity is read — `hostnamectl`,
the GNOME "About this system", `fastfetch` and bug reports. To do that, the `50-configs.sh` step
generates an `/etc/os-release` from the Fedora base, changing only `NAME` and `PRETTY_NAME`:

```
NAME="msbos"
PRETTY_NAME="msbos (base Fedora Linux 45)"
```

`ID`, `ID_LIKE`, `VERSION_ID`, `CPE_NAME` and the `REDHAT_*` keys do **not** change: dnf, the
repos and the installer itself keep identifying the base as Fedora (that is what keeps updates
and reports working). A `fastfetch` looks like this:

```
marcos@msbos
OS: msbos (base Fedora Linux 45) x86_64
```

`msbos-doctor` warns in two cases: when a Fedora upgrade leaves the quoted version stale, and
when an upgrade of the `fedora-release` package restores the system symlink. Re-running the step
fixes both. To go back to the original name:

```bash
sudo rm /etc/os-release && sudo ln -s ../usr/lib/os-release /etc/os-release
```

The original content is kept at `/etc/os-release.msbos-bak`.

## Default apps

The installer sets, for the target user:

| Type | App |
|---|---|
| Browser (http/https) | Brave |
| File manager | Files (Nautilus) |
| Text editor | Text Editor (GNOME) |
| Images | Loupe |
| PDF | Papers |
| Video | Showtime |
| Audio | Decibels |
| Archives | File Roller |

To change them, use `xdg-settings`/`xdg-mime`. The installer sets these defaults and reapplies
them when you run the `50-configs.sh` step (or `install.sh`) again.

## Optional apps: the selection screen

By default the msbos installs **only the system**: session (niri + Noctalia), audio, network,
portals, dark theme, terminal (ghostty), shell and the GNOME apps that handle everyday files —
**Files**, **Text Editor**, **Papers**, **Loupe**, **File Roller**, **Showtime**, **Decibels**,
**Calculator**, **System Monitor** and **Disks**, plus the keyring (**Passwords and Keys**) and
the polkit agent. Without them a double-click would open an empty "Open with".

Everything else is chosen at install time. With a terminal, `install.sh` opens a screen:

```
── Apps opcionais ──
  Escritório, navegador e extras
 > [ ] Brave (vira o navegador padrão)
   [ ] ONLYOFFICE (escritório)
   ...
  Desenvolvimento
   [x] Kit CLI (rg, fd, bat, jq, delta, btop, direnv, strace…)
   [x] Compiladores C/C++ (gcc, g++, make)

  11 de 19 marcados · ↑↓ navegam · Espaço marca ·
  a = todos · n = nenhum · Enter confirma
```

- **↑ / ↓** move the cursor (the `>` marks the current line; `k`/`j` work too);
- **Space** toggles the item under the cursor;
- **a** selects all, **n** clears all;
- **Enter** confirms whatever is checked, **Ctrl+C** aborts the installation.

The screen is drawn in plain bash (no `dialog`/`newt`): it works over SSH, serial and a VT.

After the 19 apps the same screen makes two single choices, also with `↑↓` and Space:

- **AI agent**: `pi` (Pi + `agents-config` from the `pi` branch), `opencode` (OpenCode CLI +
  `agents-config` from `main`) or **none** (the default). The chosen one is installed by the
  `25-devtools.sh` step, together with the config repo's `sync`. If you already have an
  `agents-config` checkout registered in pi (say `~/Projetos/agents-config`), the installer uses
  that one — it does not create a second copy — and only runs `sync` when it is already on the
  right branch: your working branch is never switched.
- **Niri**: **standard** (the Fedora package, already selected) or **with zoom** (the msbos fork
  in `/usr/local/bin/niri`, built in a container — see [niri zoom](#optional-niri-zoom)).

What comes checked is the developer profile: CLI kit, compilers, Rust, Node, Python (with `uv`),
GitHub CLI, PostgreSQL client (`psql`, `pg_dump`, `pg_restore`), Azure CLI, AWS CLI v2,
containers (podman + lazydocker) and virtualization (QEMU/KVM + libvirt + virt-manager).
**Editors** (Zed, VS Code) and **DataGrip** start unchecked: they are your call.

Without a terminal (CI, kickstart, `--yes`) the screen does not appear and those same defaults
apply. To choose non-interactively:

```bash
sudo ./install.sh --with zed,vscode,datagrip,brave   # comma-separated ids
sudo ./install.sh --with all                          # everything
sudo ./install.sh --with none                         # system only
```

The ids are: `brave`, `office`, `localsend`, `sshorch`, `print`,
`kitcli`, `gcc`, `rust`, `node`, `python`, `gh`, `postgres`, `azcli`, `awscli`, `containers`,
`virt`, `zed`, `vscode`, `datagrip`. A wrong id is rejected before anything is installed.

To add an app later, run the dev step with what you want (it is idempotent):

```bash
sudo env MSBOS_WITH=zed,datagrip bash scripts/25-devtools.sh
```

The selection only **installs** — it never removes anything.

## App gallery (LinuxToys)

Besides the selection screen, every system installed by msbos ships **LinuxToys** (the
`linuxtoys` package, from the `psygreg/linuxtoys` COPR): an app gallery with its own interface
that installs software by category — dnf, Flatpak, AppImage and system utilities, with
descriptions and curation. Open it from the Noctalia launcher (Super, type "LinuxToys").

- It asks for your password (`sudo`) when it needs root and downloads from the internet: the
  catalog is theirs, not msbos' — third-party software, like the Zed installer.
- Double-clicking a `.rpm`, `.deb`, AppImage or `.flatpakref` now opens LinuxToys.
- It has its own updater; `sudo dnf upgrade` updates the package too.

**RPM Fusion** (`free` + `nonfree`) has been enabled since installation, so nonfree packages
show up in searches: the NVIDIA driver, `freeworld`/VA-API and codecs Fedora does not ship. To
drop the repo:

```bash
sudo dnf remove rpmfusion-free-release rpmfusion-nonfree-release
```

## Personal configurations

These files are installed **only when they do not exist yet** (`install_file_once`):

- `~/.config/niri/config.kdl`
- `~/.config/noctalia/config.toml`
- `~/.config/ghostty/config`
- `~/.config/fastfetch/config.jsonc`
- `~/.zshrc`
- `~/.config/zed/settings.json` and the other files from `assets/zed/`
- `~/.face` (default avatar)
- `~/.config/autostart/sealertauto.desktop`

Re-running the installer does not overwrite these files. To return to the msbos default,
delete the file and run the responsible step:

```bash
rm ~/.config/niri/config.kdl
sudo bash scripts/50-configs.sh
```

Files owned by msbos — `/etc/niri/config.kdl`, theme assets, wallpapers, helpers,
`90-greeter-sync.toml`, `91-widget-control-center.toml` and the palette — are updated with an
`.msbos-bak` backup. `settings.toml` and plugins are only installed when absent.

## Login screen (greetd + Noctalia Greeter)

`greetd` is the session's display manager. **Noctalia Greeter** comes from the community **Terra**
repository; with `--no-greeter`, even when Noctalia Greeter is already installed,
greetd uses `agreety` (text login that starts niri) and Noctalia remains the
session shell.

`90-greeter-sync.toml` enables **Auto-Sync**: changes to wallpaper, palette, theme and font are
copied to the login screen. The installer enables passwordless sync through a Polkit rule
restricted to the greeter action. On a **reinstall** (with Noctalia already running) it
triggers a **Sync Now** at the end; on a **clean install**, the `msbos-greeter-sync`
autostart does the first sync at login and writes the
`~/.local/state/msbos/greeter-sync.done` marker.

To repeat it manually:

```bash
noctalia msg greeter-sync
```

If the wallpaper does not appear at login, check `/var/lib/noctalia-greeter/sync.toml` and the
session shell in `/etc/shells` (`pkexec` requires the shell to be listed). More details in
[Troubleshooting](solucao-de-problemas.en.md#wallpaper-does-not-appear-on-the-login-screen).

## User accounts

There is no account GUI: msbos does not install the system settings. Use the terminal
(`passwd`, `chage -l`, `usermod`, `useradd`) or `sudo -e /etc/sudoers.d/…` for privileges.
Changing the avatar is just replacing `~/.face`. The niri key bindings live in a fragment managed
by `msbos-atalhos`, which writes `~/.config/niri/atalhos.kdl`, validates it with `niri validate`
and includes that fragment from `config.kdl` — the main file is never hand-edited.

## Updates

msbos does not install automatic updates; `dnf-automatic` is disabled on purpose. Update
manually with DNF:

```bash
sudo dnf upgrade --refresh
sudo reboot   # required for kernel, driver and initramfs
```

Firmware updates are manual too, with `fwupdmgr`:

```bash
sudo fwupdmgr refresh
sudo fwupdmgr update
```

Re-running the installer is also safe and idempotent:

```bash
sudo ./install.sh
```

It reapplies whatever is missing, preserves your personal configs and updates the files owned
by the project (with backup). Zed updates itself through its official installer, and so does the
AI agent (Pi or OpenCode, chosen with `--agents`); `lazydocker` can be reinstalled by the
`20-stack.sh` step.

## Next steps

- [Troubleshooting](solucao-de-problemas.en.md) — if something does not work.
- [Architecture and steps](arquitetura.en.md) — to understand what each script does.
- [Credits](creditos.en.md) — the projects behind msbos.
