# Daily use

[Português](uso.md) · [English](uso.en.md)

After rebooting, **greetd** (tuigreet) asks for your user and password and starts the
**Hyprland** session. **quickshell** draws the msbos top bar, launcher and dock; the KDE apps
stay available and use **Breeze Dark**.

## Shortcuts

The shortcuts below are the defaults installed in `~/.config/hypr/hyprland.lua`. That file is
installed **once**: your choices survive re-runs of the installer.

| Shortcut | Action |
|---|---|
| `Super+Space` | Spotlight |
| `Super+V` / `Super+.` | Clipboard history / emoji |
| `Alt+Tab` | Switcher with previews |
| `Super+Ctrl+W` | Change the wallpaper |
| `Super+Return` | Terminal (alacritty) |
| `Super+B` | Brave |
| `Super+E` | Zed |
| `Super+F` | Dolphin |
| `Super+Q` | Close the window |
| `Super+W` | Toggle tiling/floating for the window |
| `Super+J` | Split the group |
| `Super+Arrows` | Focus the window in that direction |
| `Super+Shift+Arrows` | Move the window in that direction |
| `Super+1`…`Super+5` | Go to workspace 1…5 |
| `Super+Shift+1`…`Super+Shift+5` | Move the window to workspace 1…5 |
| `Super` + left / right button | Drag / resize the window |
| `Print` | Region screenshot (shell picker) |
| `Super+Shift+Print` | Full-screen screenshot |
| `Super+L` | Lock (MacLock) |
| `Super+Shift+M` | Leave the session |
| `Super+Shift+R` | Reload the compositor config |
| `XF86Audio*` / `XF86MonBrightness*` | Volume, media and brightness |

The full compositor reference is at <https://wiki.hyprland.org>. Anything not listed above does
not exist: to add it, edit `hyprland.lua` and press `Super+Shift+R`.

## The shell: MacShell

The desktop is drawn by **MacShell**, a third-party MIT shell written in Quickshell that
imitates macOS: menu bar at the top, Dock at the bottom, Spotlight, Control Center,
notifications, desktop widgets, wallpaper picker and the lock screen (**MacLock**).

It is installed by step `57-macshell.sh`, **always from a pinned commit checked by sha256**
(never "latest"). msbos does not patch its code; what belongs to msbos is `hyprland.lua`
(autostart, glass layer rules and keybinds).

| Where | What |
|---|---|
| `~/.config/quickshell/MacShell/` | the shell (installed code) |
| `~/.config/quickshell/MacLock/` | the lock screen |
| `~/.config/macbar/settings.json` | menu bar settings |
| `~/.config/macdock/settings.json` and `pinned.json` | Dock settings and pinned apps |
| `~/.config/macwidgets/settings.json` | desktop widgets |
| `~/.local/bin/macshell-start` | what `hyprland.lua` runs at login (restarts the shell if it dies) |

msbos ships a **discreet Dock** (26 px icons, half of MacShell's default) through
`~/.config/macdock/settings.json`, installed only once — if you change it in *Settings* →
*Desktop & Dock*, your choice wins.

Most configuration is through the **UI**: click the bar logo → *Settings* (or
`qs -c MacShell ipc call settings open`). Dock (size, auto-hide, magnification), menu bar,
widgets, theme and wallpaper live there.

Shortcuts and IPC (what the `hyprland.lua` keybinds call):

```bash
qs -c MacShell ipc call spotlight toggle     # Spotlight (Super+Space)
qs -c MacShell ipc call spotlight clipboard  # clipboard history (Super+V)
qs -c MacShell ipc call spotlight emoji      # emoji (Super+period)
qs -c MacShell ipc call switcher next        # Alt+Tab with previews
qs -c MacShell ipc call screenshot region    # Print
qs -c MacShell ipc call wallpapers toggle    # Super+Ctrl+W
qs -c MacShell ipc call settings open
qs -c MacShell ipc call widgets refresh      # refresh weather
```

If the shell does not come up, check the log in `~/.local/state/macshell/` (and run
`sh ~/.local/bin/macshell-start` in a terminal to see the error immediately).

### Wallpaper

The session wallpaper belongs to **`msbos-wallpaper`**, which the Hyprland `exec-once` calls at
login. It uses `swaybg` and looks for the first image, alphabetically, in:

1. `~/.config/msbos-walls/` (user, takes precedence)
2. `/usr/share/msbos-walls/` (system — the repo wallpaper is the default)

Accepted formats: PNG, JPG/JPEG and WebP. With no images it uses the solid colour `#0B0B0D`.
To change it, drop your image in `~/.config/msbos-walls/` and run `msbos-wallpaper`; to have it
at login, just log out and back in.

## App theme: Breeze Dark

msbos does not install a theme of its own. Apps use **Breeze Dark**, KDE's default dark
theme, while the shell (quickshell) has its own palette — it is not Qt Widgets/GTK.

- **Qt/KDE**: `~/.config/kdeglobals` gets `ColorScheme=BreezeDark`, `widgetStyle=Breeze`,
  `breeze-dark` icons and `breeze_cursors`; `plasma-integration` provides the Qt platform theme
  through `QT_QPA_PLATFORMTHEME=kde`.
- **GTK**: `~/.config/gtk-3.0/settings.ini` and `gtk-4.0/settings.ini`, the system default in
  `/etc/dconf/db/local.d/00-msbos-dark` and the user's `gsettings` set `gtk-theme=Breeze`,
  `color-scheme=prefer-dark`, `icon-theme=breeze-dark` and the `breeze_cursors` cursor.
- **Compatibility**: `pam-kwallet` unlocks the KWallet vault at login and
  `org.freedesktop.secrets` is activated on demand over D-Bus (Electron/Tauri apps also read
  credentials); `xdg-desktop-portal-kde` and `polkit-kde` remain installed for KDE apps.

The installer only **fills keys that are still empty**. If you change the theme through
**System Settings**, that choice is yours forever: msbos does not override it. Theme files
owned by the project (GTK, dconf, `profile.d`) are updated with a backup.

## System name (`msbos` everywhere)

The system presents itself as **msbos** wherever the distro identity is read — `hostnamectl`,
the KDE "About this system", `fastfetch` and bug reports. To do that, the `50-configs.sh` step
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

The installer sets these for the target user:

| Type | App |
|---|---|
| Browser (http/https) | Brave |
| File manager | Dolphin |
| Text editor | KWrite |
| Images | Gwenview |
| PDF | Okular |
| Video | Dragon Player |
| Audio | Elisa |

To change them, use KDE settings or `xdg-settings`/`xdg-mime`. The installer sets these
defaults and reapplies them when you run the `50-configs.sh` step (or `install.sh`) again.

## Optional apps: the selection screen

By default the msbos installs **only the system**: session (Hyprland + quickshell), audio, network,
portals, Breeze Dark theme, terminal, shell and the KDE apps that handle everyday files —
**Dolphin**, **Konsole**, **KWrite**, **Okular**, **Gwenview**, **Ark** and the system
**Settings**. Without them a double-click would open an empty "Open with".

Everything else is chosen at install time. With a terminal, `install.sh` opens a screen:

```
── Apps opcionais ──
  Apps do dia a dia (KDE)
 > [ ] Captura de tela com anotação (Spectacle)
   [ ] Calculadora (KCalc)
   ...
  Desenvolvimento
   [x] Kit CLI (rg, fd, bat, jq, delta, btop, direnv, strace…)
   [x] Compiladores C/C++ (gcc, g++, make)

  11 de 28 marcados · ↑↓ navegam · Espaço marca ·
  a = todos · n = nenhum · Enter confirma
```

- **↑ / ↓** move the cursor (the `>` marks the current line; `k`/`j` work too);
- **Space** toggles the item under the cursor;
- **a** selects all, **n** clears all;
- **Enter** confirms whatever is checked, **Ctrl+C** aborts the installation.

The screen is drawn in plain bash (no `dialog`/`newt`): it works over SSH, serial and a VT.

After the 28 apps the same screen makes two single choices, also with `↑↓` and Space:

- **AI agent**: `pi` (Pi + `agents-config` from the `pi` branch), `opencode` (OpenCode CLI +
  `agents-config` from `main`) or **none** (the default). The chosen one is installed by the
  `25-devtools.sh` step, together with the config repo's `sync`. If you already have an
  `agents-config` checkout registered in pi (say `~/Projetos/agents-config`), the installer uses
  that one — it does not create a second copy — and only runs `sync` when it is already on the
  right branch: your working branch is never switched.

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

The ids are: `spectacle`, `kcalc`, `filelight`, `kinfocenter`, `sysmonitor`, `partitionmanager`,
`elisa`, `dragon`, `kwalletgui`, `brave`, `office`, `localsend`, `sshorch`, `discover`,
`kitcli`, `gcc`, `rust`, `node`, `python`, `gh`, `postgres`, `azcli`, `awscli`, `containers`,
`virt`, `zed`, `vscode`, `datagrip`. A wrong id is rejected before anything is installed.

To add an app later, run the dev step with what you want (it is idempotent):

```bash
sudo env MSBOS_WITH=zed,datagrip bash scripts/25-devtools.sh
```

The selection only **installs** — it never removes what you already have. The single exception is
Discover/PackageKit: outside the selection it is removed and updates stay with DNF (use
`--skip-remove` to keep it).

## Personal configurations

These files are installed **only when they do not exist yet** (`install_file_once`):

- `~/.config/hypr/hyprland.lua`, `hypridle.conf` and `hyprlock.conf`
- `~/.config/alacritty/alacritty.toml`
- `~/.config/fastfetch/config.jsonc`
- `~/.zshrc`
- `~/.config/zed/settings.json` and the other files from `assets/zed/`
- `~/.face` (default avatar)
- `~/.config/autostart/sealertauto.desktop` and `org.kde.xwaylandvideobridge.desktop`

Re-running the installer does not overwrite these files. To return to the msbos default,
delete the file and run the responsible step:

```bash
rm ~/.config/hypr/hyprland.lua
sudo bash scripts/50-configs.sh
```

Files owned by msbos — the shell `.qml` files in `~/.config/quickshell/`, the
`hyprland-portals.conf`, theme assets, wallpapers and helpers — are updated with an `.msbos-bak`
backup.

## Login screen (greetd + gtkgreet)

`greetd` replaces Plasma Login Manager and the msbos login screen is graphical: **gtkgreet**
running inside **cage** (a minimal single-window compositor), with the project CSS
(`/etc/greetd/msbos-greet.css`) and the msbos wallpaper behind it — dark glass card, rounded
password field and the user listed.

The command comes from `/etc/greetd/config.toml`:

```toml
command = "cage -s -- gtkgreet -c start-hyprland -s /etc/greetd/msbos-greet.css -b /usr/share/msbos-walls/<wallpaper>"
```

- `-c start-hyprland` skips session selection: login goes straight to the compositor (the wrapper
  handles the watchdog and `graphical-session.target`).
- `-s` on cage allows VT switching (`Ctrl+Alt+F2`), so there is always an escape hatch.
- `-b` draws the wallpaper 1:1; on other resolutions the CSS keeps the solid dark background.

**Text fallback**: if `gtkgreet`/`cage` are not installed, `50-configs.sh` writes `tuigreet` instead
(a text menu on the VT). To go back to text on purpose, replace the `command` line with:

```toml
command = "tuigreet --time --remember --remember-user-session --asterisks --cmd start-hyprland"
```

After any change to `/etc/greetd/config.toml`, log out (or reboot) to see it.

If the login does not show up, check `systemctl status greetd` and `journalctl -u greetd -n 50` —
the walkthrough is in
[Troubleshooting](solucao-de-problemas.en.md#login-does-not-appear-or-returns-to-the-greeter).

## Plasma shell removal

On a Fedora KDE base, the installer **schedules** the Plasma shell removal for the next boot,
before login, through `msbos-remove-plasma.service`. It does not happen in the live session
because the plasmalogin/plasma-* scriptlets touch systemd services and would kill the session
in the middle of the dnf transaction.

The shell removal includes `plasma-desktop`, `plasma-workspace`, `plasma-login-manager` and
`plasma-setup`; an installed `plasma-welcome` stays available and can be opened manually. The
`/etc/xdg/plasma-welcomerc` config disables only the post-update news page, not the app.

All already-installed `plasma-discover*` packages—including the Discover store, notifier and
backends—are kept and marked as user-installed, as is PackageKit when present; msbos does not
install missing Discover packages. Discover notifications and updates remain available. Updates
can also be done manually through DNF. The other selected KDE
apps (Dolphin, Konsole, Kate/KWrite, Okular, Gwenview, Spectacle, Dragon, Elisa…) and the packages
that keep KDE styling and portals working (`plasma-integration`, `plasma-breeze`,
`kf6-kcmutils` (opens the modules: `kcmshell6 kcm_users`), `polkit-kde`, `xdg-desktop-portal-kde`, `pam-kwallet`, `kde-gtk-config`,
`konsole`) are kept. Removal uses `--no-autoremove` to keep the shell's dependencies; in
particular `plasma-workspace-libs`, which provides the **Users** module of System Settings
(`kcm_users`). msbos installs a **Users** launcher shortcut
(`~/.local/share/applications/msbos-usuarios.desktop`) to open the module directly.

To follow it:

```bash
systemctl status msbos-remove-plasma
journalctl -u msbos-remove-plasma -n 50
```

If removal fails (for example, no network at boot), the service stays enabled and tries again
on the next boot. With `--skip-remove`, the Plasma shell remains installed, but login already
goes to greetd/Hyprland.

## Updates

msbos does not install automatic updates; `dnf-automatic` is disabled on purpose. The Discover
store, notifier and notifications remain available. Update manually through Discover or DNF when
you want:

```bash
sudo dnf upgrade --refresh
sudo reboot   # required for kernel, driver and initramfs
```

Firmware updates are manual too: if the Discover store and device support are available, use its
firmware page; alternatively, use `fwupdmgr` from the command line:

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
