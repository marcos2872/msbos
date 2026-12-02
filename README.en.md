<p align="center">
  <img src="assets/branding/msbos-logo.png" alt="msbos logo" width="120" height="120">
  &nbsp;&nbsp;&nbsp;
  <img src="assets/branding/msbos-mascot.png" alt="msbos mascot" width="120" height="120">
</p>

<h1 align="center">msbos</h1>

<p align="center">
  <strong>My personal Fedora-based distro, with niri + Noctalia v5.</strong><br>
  <a href="README.md">Português</a> ·
  <a href="https://marcos2872.github.io/msbos/en/">Website</a> ·
  <a href="docs/index.en.md">Documentation</a> ·
  <a href="docs/solucao-de-problemas.en.md">Troubleshooting</a>
</p>

**msbos** is my personal Fedora-based distribution: a set of idempotent bash scripts that
turns an **already installed Fedora 44/45** into a lean desktop. The normal installation
follows **route C**: instead of building an ISO, a bootstrap script installs
**niri** (a Wayland compositor) and **Noctalia v5** on top of a **minimal** Fedora install,
with everyday apps in **GTK/GNOME**, the **ghostty** terminal and the memory and performance
tuning. Apps use GNOME's default dark theme (libadwaita).

The focus is a lean, low-consumption desktop without giving up the everyday apps. There is no
numeric RAM target: usage varies with the kernel, drivers, GPU and hardware.

> **Thanks to everyone who makes this possible.** msbos is just the personal glue
> between excellent projects: the [Fedora Project](https://fedoraproject.org) and the
> [GNOME](https://www.gnome.org) the applications;
> [niri](https://github.com/YaLTeR/niri), by **YaLTeR**, provides the compositor;
> [Noctalia](https://noctalia.dev) provides the shell and greeter; and
> [greetd](https://github.com/kennylevinsen/greetd), by **Kenny Levinsen**, handles login.
> Thanks also to every upstream project listed in the
> [full credits](docs/creditos.en.md). msbos is a personal project, not affiliated with
> Fedora, GNOME, niri or Noctalia.

## What it is

| Layer | Choice |
|---|---|
| Base | Fedora 44/45 minimal (Everything, "Minimal Install") |
| Graphical session | **niri** — a scrollable-tiling Wayland compositor |
| Shell | **Noctalia v5** — bar, launcher, notifications, OSD and lock screen |
| Login | **greetd** + Noctalia Greeter |
| Apps | Essential **GNOME** apps (Files, Text Editor, Papers, Loupe, File Roller, Showtime, Decibels, Calculator, Monitor, Disks) + the **LinuxToys gallery** (COPR) + whatever you pick in the installer's **selection screen** (editors, office, browser, databases, cloud…) |
| App theme | **GNOME dark** (libadwaita via dconf) |
| Terminal | translucent **ghostty** (COPR) + **zsh** with autocomplete + lean **fastfetch** |
| Dev | Tools from the **selection screen**, already checked by default: gcc/make, CLI kit (rg/fd/bat/jq/delta/btop/direnv…), Rust (rustup), Node LTS via nvm, GitHub CLI, KVM/libvirt; editors and the optional AI agent (`--agents`) |

## Requirements

- Fedora **44 or 45** already installed, **x86_64**, with internet access and `sudo`.
- Recommended base: **Fedora Everything** (netinstall) with **"Minimal Install"** — the script
  installs the whole desktop on top, removing nothing. An existing install also works (msbos
  only adds). Use a **cable** or your phone's **USB tethering** during the install: the minimal
  base's Wi-Fi may only work after msbos.
- On a VM, you need **virtio-gpu with 3D acceleration** and GL on Spice — niri rejects
  software rendering. See [VM and GPU](docs/instalacao.en.md#testing-in-a-vm).

## Installation (basic)

Without cloning the repository:

```bash
curl -fsSL https://raw.githubusercontent.com/marcos2872/msbos/main/bootstrap.sh -o /tmp/msbos.sh

sudo bash /tmp/msbos.sh --dry-run   # simulate everything (recommended first)
sudo bash /tmp/msbos.sh             # install for real
sudo reboot
```

Or with a clone (for development):

```bash
git clone https://github.com/marcos2872/msbos.git
cd msbos

./install.sh --dry-run   # simulate everything, change nothing
./install.sh             # install (re-executes with sudo)
sudo reboot
```

Niri's per-output zoom is **optional**: without `--with-niri-zoom`, msbos installs the package's
niri, which has no zoom. To build the fork with per-monitor zoom, run the install with
`--with-niri-zoom` — step by step, requirements and how to remove it later in
[installation](docs/instalacao.en.md#niri-zoom-optional).

The installer stops and replaces nothing in the current session: it only installs and
configures; the switch to greetd/niri takes effect on the **next boot**. Do **not**
run `install.sh` from Anaconda's `%post` — see [installation](docs/instalacao.en.md).

After rebooting, the **niri** session appears on the greetd screen. On the first login,
msbos automatically syncs the appearance with the login screen; the wallpaper shows up on
the next logout/reboot (to repeat: `noctalia msg greeter-sync`). Basic shortcuts:
`Super+T` terminal · `Super+Space` launcher · `Super+S` control center · `Super+P` displays.

## Documentation

| Document | Contents |
|---|---|
| [Installation](docs/instalacao.en.md) | Base images, VM, bootstrap, options, Anaconda and first steps |
| [Installation ISO](docs/iso.en.md) | Optional netinst ISO with the msbos kickstart, fixed selection and limits |
| [Daily use](docs/uso.en.md) | niri/Noctalia shortcuts, wallpapers, default apps, theme and personal configs |
| [Architecture and steps](docs/arquitetura.en.md) | Script flow, the 7 base steps + migration (and the opt-in zoom), `lib/common.sh`, assets and verification |
| [Troubleshooting](docs/solucao-de-problemas.en.md) | dnf, VM/GPU, flatpak, Noctalia, greeter and recovery |
| [Credits](docs/creditos.en.md) | Projects and people that make msbos possible |
| [Index](docs/index.en.md) | Entry point for all documentation |

Every document has a Portuguese version without the `.en.md` suffix (for example,
[README.md](README.md) and [docs/index.md](docs/index.md)).

## Site

**<https://marcos2872.github.io/msbos/en/>** — project presentation and documentation as HTML,
in Portuguese and English, published by GitHub Pages on every push to `main`.

The [`web/`](web/) folder is the site's source; it is **generated** from the Markdown in
`docs/` (which stays the source of the text) and from [`web/landing.toml`](web/landing.toml),
which holds the landing page copy — the app catalog is read from `lib/common.sh`. No CDN, no
external dependencies:

```bash
python3 web/build.py       # regenerate the pages in web/
```

Open `web/index.html` in a browser. Edit the `.md` files (or `web/landing.toml` for the landing
page, and `web/assets/css/site.css` for the visuals) and run the build again; do not hand-edit
the generated `.html`.

## License

[MIT](LICENSE) — use, modify and redistribute as you wish.
