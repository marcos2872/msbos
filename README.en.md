<p align="center">
  <img src="assets/branding/msbos-logo.png" alt="msbos logo" width="120" height="120">
  &nbsp;&nbsp;&nbsp;
  <img src="assets/branding/msbos-mascot.png" alt="msbos mascot" width="120" height="120">
</p>

<h1 align="center">msbos</h1>

<p align="center">
  <strong>My personal Fedora-based distro, with Hyprland + quickshell.</strong><br>
  <a href="README.md">Português</a> ·
  <a href="https://marcos2872.github.io/msbos/en/">Website</a> ·
  <a href="docs/index.en.md">Documentation</a> ·
  <a href="docs/solucao-de-problemas.en.md">Troubleshooting</a>
</p>

**msbos** is my personal Fedora-based distribution: a set of idempotent bash scripts that
turns an **already installed Fedora 44/45** into a lean desktop, without its own ISO.
Installation follows **route C**: instead of building an ISO, a bootstrap script replaces the
Plasma shell with **Hyprland** (a Wayland compositor) and **MacShell** (macOS-style menu bar and
Dock, on top of Quickshell), installs the right GPU driver, and applies the memory and performance tuning. The **KDE apps stay**, and
applications keep the **Breeze Dark** theme, KDE's default dark theme.

The focus is a lean, low-consumption desktop without giving up the everyday apps. There is no
numeric RAM target: usage varies with the kernel, drivers, GPU and hardware.

> **Thanks to everyone who makes this possible.** msbos is just the personal glue
> between excellent projects: the [Fedora Project](https://fedoraproject.org) and the
> [KDE community](https://kde.org) provide the base and the applications;
> [Hyprland](https://hypr.land) provides the compositor; [MacShell](https://github.com/0-ss/MacShell)
> (on [quickshell](https://quickshell.org)) draws the menu bar and Dock; and
> [greetd](https://github.com/kennylevinsen/greetd), by **Kenny Levinsen**, handles login.
> Thanks also to every upstream project listed in the
> [full credits](docs/creditos.en.md). msbos is a personal project, not affiliated with
> Fedora, KDE, Hyprland or quickshell.

## What it is

| Layer | Choice |
|---|---|
| Base | Fedora 44/45 KDE Plasma Desktop (or a minimal install) |
| Graphical session | **Hyprland** — a dynamic-tiling Wayland compositor (from a COPR; Fedora does not package it) |
| Shell | **MacShell** — macOS-style menu bar and Dock (Quickshell), installed from a pinned commit with sha256 |
| Login | **greetd** + tuigreet (replaces Plasma Login Manager) |
| Apps | **KDE** essential apps + whatever you pick in the installer's **selection screen** (editors, office, browser, databases, cloud…) |
| App theme | **Breeze Dark** (Qt via `kdeglobals`, GTK via dconf/`settings.ini`) |
| Terminal | translucent **alacritty** with blur + **zsh** with autocomplete + lean **fastfetch** |
| Dev | Rust (rustup), Node LTS via nvm, gcc/make, GitHub CLI, CLI kit (rg/fd/bat/jq/delta/btop/direnv…), KVM/libvirt, optional AI agent (`--agents`) |

## Requirements

- Fedora **44 or 45** already installed, **x86_64**, with internet access and `sudo`.
- Recommended base: **Fedora KDE** (the script removes the Plasma shell and keeps KDE apps).
- Leaner alternative: a **minimal** Fedora install (the script adds everything else).
- On a VM, you need **virtio-gpu with 3D acceleration** and GL on Spice — without it the
  session is slow or black. See [VM and GPU](docs/instalacao.en.md#testing-in-a-vm).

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
./install.sh             # install (asks before removing the Plasma shell)
sudo reboot
```

The installer asks before scheduling the Plasma shell removal; nothing is stopped in the
current session. The switch to greetd/Hyprland takes effect on the **next boot**. Do **not**
run `install.sh` from Anaconda's `%post` — see [installation](docs/instalacao.en.md).

After rebooting, tuigreet asks for the user and password and starts the **Hyprland** session.
Basic shortcuts: `Super+Space` launcher · `Super+Return` terminal · `Super+Q` close window ·
`Super+1..5` workspaces · `Super+L` lock. The full list is in [daily use](docs/uso.en.md).

## Documentation

| Document | Contents |
|---|---|
| [Installation](docs/instalacao.en.md) | Base images, VM, bootstrap, options, Anaconda and first steps |
| [Daily use](docs/uso.en.md) | Hyprland/MacShell shortcuts, wallpapers, default apps, theme and personal configs |
| [Architecture and steps](docs/arquitetura.en.md) | Script flow, the 8 base steps + migration, `lib/common.sh`, assets and verification |
| [Troubleshooting](docs/solucao-de-problemas.en.md) | dnf, VM/GPU, flatpak, MacShell, greeter and recovery |
| [Credits](docs/creditos.en.md) | Projects and people that make msbos possible |
| [Index](docs/index.en.md) | Entry point for all documentation |

Every document has a Portuguese version without the `.en.md` suffix (for example,
[README.md](README.md) and [docs/index.md](docs/index.md)).

## Site

**<https://marcos2872.github.io/msbos/en/>** — project presentation and documentation as HTML,
in Portuguese and English, published by GitHub Pages on every push to `main`.

The [`web/`](web/) folder is the site's source; it is **generated** from the Markdown in
`docs/`, which stays the source of the text — no CDN, no external dependencies:

```bash
python3 web/build.py       # regenerate the pages in web/
```

Open `web/index.html` in a browser. Edit the `.md` files (or `web/assets/css/site.css` for the
visuals) and run the build again; do not hand-edit the generated `.html`.

## License

[MIT](LICENSE) — use, modify and redistribute as you wish.
