# Installation ISO

msbos can also be installed from its **own ISO**: the Fedora Everything netinst with an embedded
kickstart that installs the base system and leaves msbos ready for its first boot. It **does not
replace** the normal path (`install.sh` on an already installed Fedora) — it is a shortcut for
when you do not want to install Fedora by hand.

[Português](iso.md)

## What the ISO does

- Boots the **Fedora Anaconda** (the official netinst, with signed shim and grub — Secure Boot
  keeps working), already filled in with `pt_BR.UTF-8`, `br-abnt2` keyboard, `America/Sao_Paulo`
  timezone, DHCP networking and SELinux enforcing.
- Stops at the hub with **two things deliberately pending**: the **disks** and the **user
  creation**. That is what keeps you from wiping the wrong disk and from ending up without a
  password — the password is typed there, never baked into the ISO.
- At the end of the installation the `%post` downloads `bootstrap.sh` from GitHub and arms
  `msbos-firstboot`: the real installation (niri, Noctalia, theme, apps) happens on the **first
  boot**, with networking and systemd running — the `%post` runs in a chroot, without systemd as
  PID 1.
- The app selection is **fixed in the ISO**: there is no question on first boot, and the
  "Software Selection" spoke is **hidden** in Anaconda (`hidden_spokes`) — changing it there
  swaps the package set and breaks the `%post`.
- The **root account stays enabled**: the "Root password" spoke shows up in the hub and the
  password is typed there — no password (not even a hash) inside the ISO.

## Fixed selection

| Item | Value |
|---|---|
| Optional apps (`--with`) | `brave, office, localsend, print, sshorch, kitcli, gcc, rust, node, python, gh, postgres, azcli, containers, terraform, virt, zed, datagrip` |
| AI agent (`--agents`) | `pi` |
| Base system | `@^custom-environment` (core + standard + networkmanager) — Fedora 45 no longer ships a `minimal-environment` |
| Disk | chosen by you in Anaconda (automatic + btrfs, **no swap**: zram handles it) |

`terraform` comes from the official HashiCorp repo (`assets/yum.repos.d/hashicorp.repo`, enabled
only when that item is selected) because Fedora stopped packaging it.

The first boot takes **about 40 minutes** with this list (dnf + downloads) and needs a network.
Follow it with `journalctl -u msbos-firstboot -f`.

## Building the ISO

```bash
sudo bash iso/build.sh          # downloads the Fedora 45 netinst and builds the ISO
bash iso/build.sh --dry-run     # renders and validates the kickstart, downloads nothing
```

| Option | Effect |
|---|---|
| `--release N` | Fedora release (default: 45) |
| `--with CSV\|all\|none` | catalog ids fixed in the ISO (default: the selection above) |
| `--agents pi\|opencode\|none` | AI agent fixed in the ISO (default: `pi`) |
| `--ref REF` | msbos ref on GitHub (default: `main`; pin a tag for a reproducible ISO) |
| `--repo OWNER/REPO` | msbos repository (default: `marcos2872/msbos`) |
| `--iso PATH` | use an already downloaded netinst (skips the official sha256) |
| `--out DIR` | where the ISO and its `.sha256` go (default: `iso/out`) |
| `--work DIR` | netinst and kickstart cache (default: `iso/work`) |
| `--dry-run` | renders the kickstart and validates it with `ksvalidator`; no download, no ISO |

The script takes the filename and sha256 from the release's official `CHECKSUM` (the compose
number changes: `45-1.4`, `45-1.5`…), verifies the download and only then calls `mkksiso`, which
injects the kickstart plus `inst.ks=` into the cmdline and runs `implantisomd5` on the output.
Requirements: `lorax` (`mkksiso`), `pykickstart` (`ksvalidator`), `curl`, `sha256sum` — the script
lists whatever is missing.

## Visual identity

The installer's look comes from `assets/iso/product/`, packed into `images/product.img` (squashfs)
that Anaconda unpacks over its own runtime:

| File | Effect |
|---|---|
| `.buildstamp` | `Product=msbos`, `Version=45` — the top of the hub stops saying "Fedora" |
| `etc/anaconda/anaconda.conf` | copy of the `anaconda-core` file with `hidden_spokes = SoftwareSelectionSpoke` |
| `usr/share/anaconda/pixmaps/fedora.css` | the Fedora profile points here: overriding the content repaints the installer (dark `#241f31`, accent `#3584e4`) |
| `usr/share/anaconda/pixmaps/{sidebar-bg,sidebar-logo,topbar-bg,anaconda_header}.png` | sidebar/topbar art, at the original sizes (406x767, 150x69, 1040x132, 119x36) |

The file **must** live at `/images/product.img`: dracut calls
`anaconda_auto_updates "$repodir/images"` and never looks at the ISO root — and passing an
`images/` directory to `mkksiso --add` **merges** with the existing one (the 900 MB
`install.img` survives). When Fedora bumps, copy the new `anaconda.conf` from the RPM and
reapply the `hidden_spokes` line.

## Testing in a virtual machine

```bash
sudo virt-install --name teste-msbos --memory 4096 --vcpus 2 \
  --disk size=24 --cdrom iso/out/msbos-45-x86_64.iso --os-variant fedora45 \
  --graphics spice,gl=on --video virtio,accel3d=yes
```

niri **refuses software rendering** (`llvmpipe`): without `virtio-gpu` with `accel3d=yes` and
Spice with `gl=on`, the session stays on a black screen (see
[troubleshooting](solucao-de-problemas.en.md)). If artifacts or an inverted cursor show up, the
workaround is the three `debug` flags commented out in `assets/niri/config.kdl`.

## Writing a USB stick

```bash
sudo dd if=iso/out/msbos-45-x86_64.iso of=/dev/sdX bs=8M status=progress oflag=sync
```

Check the target with `lsblk` first: `dd` asks nothing. The ISO is hybrid (boots through UEFI and
BIOS).

## Known limits

- **Not signed by us.** The netinst's shim, grub and kernel stay signed, so Secure Boot keeps
  booting — but the embedded kickstart is not verifiable. Building our own shim is a separate
  project.
- **Fedora branding.** Personal use is fine; publishing/distributing the ISO requires following
  the *Fedora Remix* policy (or dropping the marks).
- **Always online.** The netinst carries no packages: both the installation and the first boot
  need a network. An offline variant (local repo inside the ISO) is possible but weighs 4–8 GB.
- **It ages.** The ISO downloads msbos from `--ref` on first boot: for a reproducible ISO, pin a
  tag (`--ref v1.2.3`).
- **The first boot is long** and non-interactive (`--yes`): with no network the unit retries on
  the next boot up to three times and then disables itself — `journalctl -u msbos-firstboot`
  shows where it stopped.

## When to prefer the normal path

The ISO is convenient for a new machine and for a fast reinstall. `install.sh` is still better
for: installing on a Fedora you have already configured, picking apps in the selection screen,
changing the selection later (`./install.sh --with ...`), and any machine where you do not want to
reinstall the operating system.
