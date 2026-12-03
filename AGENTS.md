# AGENTS.md — msbos

Distro pessoal baseada no **Fedora 44/45 mínimo** (Everything, "Minimal Install") que transforma
um sistema já instalado (rota C; a ISO de `iso/` é opcional) num desktop com **niri** (compositor Wayland) +
**Noctalia v5**, focada em um desktop enxuto e de baixo consumo — o consumo de RAM varia com o
kernel, os drivers, a GPU e o hardware, então não há meta numérica. Usa **apps GNOME**
(GTK/libadwaita), o tema dark padrão do GNOME nos aplicativos e o terminal **ghostty** (COPR
`scottames`). O repositório é uma suíte de **scripts bash idempotentes** —
não há código compilado, pacote ou build. A documentação do usuário fica no `README.md` (enxuto)
e em `docs/` (PT), com versões em inglês `*.en.md`.

## Nome e convenções

- O nome do projeto é **msbos** (minúsculo em comandos, paths, units e skill);
  variáveis de ambiente usam `MSBOS_` e o `install.sh` exporta `MSBOS_ROOT`.
- Nomes anteriores ao msbos só podem aparecer nos scripts de migração/detecção
  (`scripts/00-*`, `scripts/99-*`, `scripts/40-tuning.sh`, `scripts/50-configs.sh`,
  `assets/bin/msbos-doctor`), nas notas de release históricas e em `docs/historico*`/
  `docs/migracao-msbos*`. O CI roda `tests/rename-guard.sh` para garantir isso.
- Não use compatibilidade simbólica para os nomes antigos: a migração é feita pelos scripts
  `00`/`99` e o restante do código usa apenas `msbos`.

## Comandos

Não existe `package.json` nem `Makefile`. O ponto de entrada é o `install.sh`, que descobre e roda
`scripts/NN-*.sh` em ordem; o CI em `.github/workflows/ci.yml` roda oito jobs (bash -n,
shellcheck, dry-run, iso, pacotes e a skill de agentes em `fedora:45`; rebranding e build do site no runner).
Não há suíte de testes unitários — a verificação disponível é sintaxe, lint, `--dry-run`, os
testes de `tests/` (regressões da base mínima, rename-guard, guarda do settings.toml do
Noctalia e pacotes Fedora das etapas 10/20/25 resolvendo no dnf em F44/F45), o build do site e os
checks pós-instalação.

```bash
./install.sh --help        # ajuda (extraída do cabeçalho do próprio install.sh)
./install.sh --dry-run     # simula tudo, sem alterar nada (7 etapas base + migração; a 55-niri-zoom.sh é opt-in; 1ª verificação recomendada)
./install.sh               # instala de verdade (reexecuta com sudo)
./install.sh --yes         # sem perguntas (VMs descartáveis / CI)
```

| Opção | Efeito |
|---|---|
| `--dry-run` | Simula tudo (não instala, não remove, não escreve) |
| `--yes`, `-y` | Autoriza operações destrutivas (limpeza de artefatos antigos) sem perguntar |
| `--no-greeter` | Não adiciona o repo Terra (login em texto pelo `agreety` do greetd) |
| `--user NOME` | Usuário-alvo da configuração (padrão: quem chamou o sudo) |
| `--gpu-profile P` | Força `auto\|intel\|amd\|nvidia\|hybrid\|none` |
| `--with LISTA` | Apps opcionais a instalar: csv de ids do catálogo, `all` ou `none`. Sem `--with` e com terminal, abre a tela de seleção |
| `--agents ask\|pi\|opencode\|none` | Agente de IA do usuário; define a branch do `agents-config` (`pi` → `pi`, `opencode` → `main`) |
| `--with-niri-zoom` | Instala o niri com zoom por output (fork opt-in do PR niri#3246; compila em podman e usa `/usr/local/bin/niri`) |

Rodar uma etapa isolada (as etapas leem as mesmas variáveis de ambiente do `install.sh`):

```bash
DRY_RUN=1 bash scripts/40-tuning.sh   # simula uma etapa (não muta; roda sem root)
sudo bash scripts/40-tuning.sh        # aplica de verdade (precisa de root)
```

Verificação local (os jobs de sintaxe/lint da CI rodam os mesmos comandos):

```bash
# assets/bin/msbos-seapplet é Python: filtre só arquivos com shebang shell.
scripts=()
for f in install.sh bootstrap.sh lib/common.sh scripts/*.sh assets/bin/* assets/libexec/* assets/niri-zoom/*.sh; do
  first="$(head -n1 "$f")"
  case "$first" in
    *bash*|*'/sh'*|*dash*|*ksh*) scripts+=("$f") ;;
  esac
done
# bash -n com vários arquivos só valida o PRIMEIRO (os demais virariam $1, $2...)
for f in "${scripts[@]}"; do bash -n "$f" || exit 1; done
shellcheck -S warning "${scripts[@]}"
bash tests/base-minima-regressoes.sh # exige util-linux-script; permissões: contêiner root + TARGET_USER
bash iso/build.sh --dry-run          # renderiza e valida o kickstart da ISO (sem rede, sem root)
./tests/noctalia-settings-guard.sh   # o reparo do settings.toml só casa com o layout antigo
./tests/pacotes-resolvem.sh          # pacotes Fedora das etapas 10/20/25 (dnf --assumeno)
./install.sh --dry-run           # simula tudo, sem alterar nada
```

Na CI, o job dry-run cria um usuário `ci` e roda `./install.sh --dry-run --user ci`; localmente,
use `./install.sh --dry-run` (ou `--user NOME`). Depende de `shellcheck`
(`dnf install ShellCheck`); o `bash -n` e o `--dry-run` não dependem de nada além do próprio
Fedora.

Variáveis de ambiente — contrato entre `install.sh` e as etapas: `DRY_RUN`, `YES`, `NO_GREETER`,
`TARGET_USER`, `GPU_PROFILE`, `WITH_NIRI_ZOOM`, `MSBOS_WITH` (csv da seleção) e
`AGENTS` (`ask|pi|opencode|none`), todas exportadas pelo orquestrador. As perguntas são feitas
pelos helpers `exige_ok` (operações destrutivas) e `pergunta_escolha` (menu) de `lib/common.sh`, que não
perguntam quando não há terminal ou com `--yes` — nesse caso valem os **padrões do catálogo** (o
perfil de dev; para o enxuto, passe `--with none`) e o último item do menu, `nenhum`, para `AGENTS`.

Checks pós-instalação (no sistema instalado): `msbos-doctor` (inclui o **snapshot de
desempenho**: boot, serviços rodando/habilitados, zram e top 5 por RSS), `systemctl status greetd`,
`free -h ; zramctl`, `journalctl -u greetd -n 30`.

## Arquitetura

Fluxo: `install.sh` (orquestrador) → `lib/common.sh` (helpers) → `scripts/NN-*.sh` (etapas) →
`assets/**` (arquivos instalados no sistema).

- `lib/common.sh` também guarda o **catálogo de apps opcionais** (`MSBOS_CATALOGO`:
  `id|grupo|padrão|rótulo`), a **tela de seleção** (`tela_selecao`, checklist navegável em bash
  puro — setas movem, Espaço marca, `a`/`n`/Enter, sem `dialog`/`newt`; funciona em SSH/serial/VT)
  e `escolha_radio` (escolha única com o mesmo teclado, usada para o **agente de IA** e para o
  **niri** — padrão ou fork com zoom). A tela define `MSBOS_WITH`, `AGENTS` e `WITH_NIRI_ZOOM`. O `install.sh` mostra a tela quando há
  terminal e não veio `--with`/`--yes`; as etapas só consultam `selecao_contem <id>`. Sem
  `MSBOS_WITH` (etapa rodada avulsa), valem os padrões do catálogo; `MSBOS_WITH=none` desliga
  tudo.
- `install.sh` — parseia flags, exporta as variáveis, reexecuta via `sudo` (exceto em `--dry-run`)
  e executa `scripts/[0-9][0-9]-*.sh` em ordem lexicográfica. Basta criar `scripts/60-foo.sh` para
  entrar no fluxo automaticamente.
- `bootstrap.sh` — baixa o repositório como `.tar.gz`, extrai em diretório temporário e chama o
  `install.sh` (sem `git`); aceita as mesmas flags e `MSBOS_REF`/`REPO`/`URL`/`KEEP`. Com
  `--firstboot --user NOME` (usado no `%post` de um kickstart) não instala nada agora: instala
  `msbos-firstboot`/unit e habilita a instalação no primeiro boot (veja `kickstart/`).
  Persiste `--with`, `--agents`, `--gpu-profile`, `--no-greeter` e `--with-niri-zoom` no
  `firstboot.conf`; `--firstboot --dry-run` é recusado antes de baixar ou gravar.
- `kickstart/msbos-firstboot.ks` — exemplo de `%post` para instalação desatendida; o `%post`
  não roda o `install.sh` (chroot sem systemd como PID 1), só prepara o `--firstboot`.
- `iso/` — não entra no fluxo do instalador: `iso/build.sh` gera uma ISO **opcional** (netinst do
  Fedora com o kickstart `assets/iso/msbos.ks.in` embutido via `mkksiso`); o `%post` baixa o
  `bootstrap.sh` e arma o primeiro boot, então a ISO não carrega o msbos, só o gatilho.
  `iso/out/` e `iso/work/` ficam no `.gitignore`; a CI roda `iso/build.sh --dry-run` (renderiza +
  `ksvalidator` + monta o `product.img` + confere os ids do `--with` no catálogo).
  `--offline` embute um repo local (`msbos-repo`, com os RPMs de terceiro também) e o payload
  (`msbos-payload`), e o `%post` copia os dois para `/var/lib/msbos/` + registra
  `/etc/yum.repos.d/msbos-local.repo` — a ISO é desmontada depois do reboot, então o primeiro
  boot precisa da cópia local; o helper apaga no fim (falha preserva para o retry).
  `assets/iso/product/` é a **identidade visual** do instalador (`.buildstamp` com `Product=msbos`,
  `anaconda.conf` com `hidden_spokes = SoftwareSelectionSpoke`, o `fedora.css` e os 4 PNGs da
  sidebar): vira `images/product.img`, que o dracut procura em `$repodir/images` — na raiz da ISO
  ele é ignorado.
- `lib/common.sh` — carregado (`source`) por toda etapa. Fornece: `log/ok/warn/err`,
  `run_cmd`/`run_sh` (respeitam `DRY_RUN`), `exige_ok` (portão de operações destrutivas),
  `require_fedora`, `resolve_target_user`, `user_home`, `install_file` (com backup `.msbos-bak`),
  `prepara_home` (cria/repara apenas os diretórios-pai XDG, sem chown recursivo),
  `install_file_once` (só instala se o destino não existir — para configs pessoais) e
  `render_file` (substituição de `__VAR__` em assets, instalando com modo 0644 explícito).
- Etapas:
  - `00-migrate-names.sh` — prepara uma instalação antiga (nomes/paths/estado) para o msbos;
    não remove arquivos e não para a sessão. É no-op em instalação nova.
  - `10-gpu.sh` — detecta GPUs (PCI: vendor `10de`/`1002`/`8086` + módulos carregados); perfis
    `auto/intel/amd/nvidia/hybrid/none`; NVIDIA (binário ou `akmod`, `nvidia-drm.modeset=1`,
    offload GL via `/etc/profile.d/msbos-nvidia.sh`); exige o RPM Fusion (habilitado pelo `20`).
  - `20-stack.sh` — **RPM Fusion** (`free` + `nonfree`, sempre habilitado via `enable_rpmfusion`
    de `lib/common.sh`; falha só avisa), núcleo (niri, Noctalia, greetd, PipeWire, portais, `gnome-keyring`, `flatpak`,
    `zram-generator`, `plymouth`), utilitários, zsh + fonte, **apps GNOME** sempre instalados
    (`nautilus`, `gnome-text-editor`, `papers`, `loupe`, `file-roller`, `gnome-calculator`,
    `baobab`, `gnome-disk-utility`, `gnome-system-monitor`, `seahorse`, `decibels`, `showtime`,
    `mate-polkit` + codecs GStreamer e thumbnailers; Wi-Fi e `upower` porque o `@core` não traz), o terminal **ghostty** (repo COPR
    `assets/yum.repos.d/copr-ghostty.repo`), a **galeria de apps LinuxToys** (COPR
    `assets/yum.repos.d/copr-linuxtoys.repo`) e **apps opcionais da seleção** (`MSBOS_WITH`: Brave,
    ONLYOFFICE, SSH_Orchestrator, LocalSend, impressão/CUPS). Não há nada para remover: a base mínima não traz
    shell nem apps.
  - `25-devtools.sh` — todos os itens abaixo são **da seleção** (`gcc`, `kitcli`, `python`,
    `gh`, `rust`, `node`, `postgres`, `azcli`, `awscli`, `containers`, `terraform`, `virt`, `zed`, `vscode`,
    `datagrip`): gcc/make, **kit CLI** (ripgrep, fd, bat, jq, git-delta, btop, direnv, strace,
    hyperfine, shellcheck, tig, tmux, toolbox), o **Python** (uv + ipykernel/matplotlib), gh,
    cliente PostgreSQL (psql/pg_dump/pg_restore), Azure CLI (repo do Fedora), AWS CLI v2 (zip
    oficial), Rust (rustup), Node LTS via nvm, pnpm/yarn, QEMU/KVM + libvirt + virt-manager,
    DataGrip (`/opt/datagrip`, tarball do JetBrains), **config base do git** (só preenche chaves vazias),
    **agente de IA opcional** (`--agents`: pergunta na instalação; `pi` instala o Pi pela
    `pi.dev/install.sh` + `agents-config` na branch `pi`, `opencode` instala a CLI v2 + branch
    `main`, e ambos rodam o `sync.sh` do repo). Se o pi **já** tem esse repo registrado como
    pacote, o msbos reaproveita aquele checkout em vez de clonar uma segunda cópia (duas cópias
    registradas = colisão de skills/prompts no startup do pi) e nunca troca a branch de um
    checkout de trabalho do usuário. Mais virtualização (@virtualization + libvirtd no boot +
    usuário no grupo libvirt) — idempotente.
  - `30-services.sh` — greetd assume o boot (gdm/sddm mascarados, se existirem), desativa daemons
    dispensáveis (`abrt*` mascarado, rsyslog, atd, mcelog, stratisd, systemd-homed, smartd sem
    config; mantém auditd/ModemManager/switcheroo/pcscd sob demanda — nada de hardware ou
    auditoria), habilita
    tuned/tuned-ppd/oomd/podman.socket e instala
    o módulo SELinux local que silencia o falso positivo do `loadkeys` no VT da sessão;
    **nada é parado na sessão atual**.
  - `40-tuning.sh` — zram zstd, sysctl de memória (`__MINFREE__` calculado), `compress=zstd:1` no
    `/etc/fstab` (se btrfs), governor `performance` (só sem bateria), oomd e perfil de energia:
    com `tuned-ppd` o perfil vai para `performance` via `powerprofilesctl` (só o ppd manda no
    perfil — `tuned-adm` ali seria sobrescrito), sem `tuned-ppd` aplica `latency-performance`.
  - `50-configs.sh` — configurações finais: niri (config uma vez + fallback de sistema), Noctalia
    (`config.toml` uma vez; `settings.toml`/plugins só se ausentes; `90`/`91` e paleta atualizados),
    tema dark do GNOME (GTK/dconf/gsettings: `color-scheme=prefer-dark`, cursor `breeze_cursors`),
    greetd/PAM e
    sync do greeter, Plymouth/branding, wallpapers, apps padrão
    (Nautilus/Editor de Texto/Loupe/Papers/Showtime/File Roller/Decibels), ghostty/zsh/fastfetch,
    **autostart do usuário**
    (seapplet com patch e sync do greeter no primeiro login), a **identidade do sistema** em `/etc/os-release`
    (arquivo real derivado de `/usr/lib/os-release`, mexendo só em `NAME`/`PRETTY_NAME` — `ID`,
    `VERSION_ID`, `CPE_NAME` e `REDHAT_*` ficam intactos; não existe drop-in oficial) e Zed. Os
    plugins de chat/agente saíram do msbos: um
    `agent-usage` já instalado é arquivado em `plugin-archives/` e os ids saem do `settings.toml`
    (com backup).
  - `55-niri-zoom.sh` — **opt-in** (`--with-niri-zoom`): compila o commit fixado do PR
    niri-wm/niri#3246 + patch local (`assets/niri-zoom/niri-zoom-anchored.patch`) em um
    container Fedora 44 e instala `/usr/local/bin/niri` (o `/usr/bin/niri` do pacote fica
    intacto). Instala `assets/niri/zoom.kdl` e o include no config do usuário, além dos
    helpers `msbos-zoom-reset`/`msbos-niri-zoom-remove`. Sem a flag é no-op; em `--dry-run`
    não acessa rede nem compila.
  - `60-agent-skill.sh` — helper privilegiado `/usr/local/libexec/msbos-priv`
    (root, `bin_t`), política polkit `org.msbos.priv.policy`, listas de root em
    `/etc/msbos/`, trilha em `/var/log/msbos/actions.log` e a skill `msbos`
    em `~/.agents/skills/msbos` (`references/local.md` só uma vez) e a skill
    `noctalia-plugin` em `~/.agents/skills/noctalia-plugin` (sempre atualizada).
  - `99-cleanup-legacy.sh` — depois que os arquivos novos existem, remove binários, units,
    políticas e temas das gerações anteriores; arquiva backups e exige `--yes`.
    É no-op em instalação nova.
- Documentação do usuário: `README.md`/`README.en.md` e `docs/*.md`/`*.en.md`; não participa da
  instalação. O README é enxuto (o que é + instalação básica + créditos); os detalhes ficam em
  `docs/`.
- `assets/` espelha os caminhos de destino e é instalado via `install_file`/`render_file`:
  `niri/` (config.kdl + zoom.kdl), `greetd/`, `pam.d/` (não sobrescrever o pam_selinux do pacote!),
  `ghostty/`, `zsh/`, `fastfetch/` (config.jsonc: só o que descreve o msbos — niri, zram, monitores),
  `gtk-3.0/` + `gtk-4.0/` (settings.ini com Adwaita dark), `dconf/db/local.d/00-msbos-dark`,
  `sysctl.d/`, `oomd.conf`, `zram-generator.conf`, `yum.repos.d/{terra,copr-ghostty,copr-linuxtoys,hashicorp}.repo`,
  `tmpfiles.d/` (→ `/etc/tmpfiles.d/`; hoje só o dono do home do greeter, que o pacote
  declara como `greetd` e o tmpfiles do boot reaplicava — sem isso o greeter não lê o
  wallpaper sincronizado),
  `wallpapers/` (→ `/usr/share/msbos-walls/`), `plugins-local/`
  (→ `~/.local/share/noctalia/plugins/`; hoje só `niri-displays` — o plugin de agente saiu),
  `autostart/` (→ `~/.config/autostart/`),
  `applications/` (→ `~/.local/share/applications/`),
  `xdg-desktop-portal/` (→ `~/.config/xdg-desktop-portal/`).
  `assets/niri-zoom/` não é copiado para o sistema: guarda o patch do fork e o
  `build-in-container.sh` usados só pela etapa `55-niri-zoom.sh`.
  `assets/bin/` e `assets/libexec/` trazem helpers (`msbos-wallpaper`, `msbos-niri-float` —
  alterna o niri entre tiling e tudo flutuante reescrevendo `~/.config/niri/float-all.kdl`,
  incluído pelo config, com `niri msg action load-config-file` para valer na hora e conversão das
  janelas já abertas via `toggle-window-floating --id` —,
  `msbos-cpu-governor`,
  `msbos-atalhos` — atalhos do usuário do niri em `~/.config/niri/atalhos.kdl`, validados com
  `niri validate` e incluídos pelo config —,
  `msbos-seapplet` — cópia do applet do setroubleshoot com patch do GLib.GError —,
  `msbos-doctor` — diagnóstico somente-leitura do sistema instalado —,
  `msbos-greeter-sync` — sync da aparência com o greeter no primeiro login —,
  `msbos-firstboot` — instalação desatendida no primeiro boot, só habilitada pelo
  `bootstrap.sh --firstboot`/kickstart: escreve os marcos na splash do plymouth
  (`plymouth update --status`) e a unit roda `Before=getty@tty1.service plymouth-quit.service`,
  então o login de texto nem aparece durante a instalação; o `%post` grava um
  `/etc/issue` de aviso e, ao concluir, ele restaura o issue e **reinicia sozinho** (falha não
  reinicia: troca o issue por um aviso e mantém o log na tela) —) e units systemd
  (`msbos-cpu-governor.service`, `msbos-firstboot.service`).
  O `%packages` da ISO é **gerado** por `iso/build.sh` a partir das listas das etapas
  (`CORE`/`UTILS`/`APPS_GNOME`/`TERM_PKGS`/`DEV_CLI`), então o primeiro boot cuida só do que é de
  terceiro + configuração.
  `assets/selinux/` não é copiado: contém módulos CIL instalados via `semodule` (ex.:
  `msbos-loadkeys-dontaudit`, que suprime o AVC benigno do `loadkeys` no VT da sessão).
- Segurança de sessão: nada é parado durante a instalação e **nada é removido** — a base mínima
  não traz shell para tirar. Os efeitos valem no próximo boot (greetd assume o login).
- Malcontent (condicional): o `flatpak` consulta parental controls via AccountsService; **se** o
  `accountsservice` da versão expõe a interface `com.endlessm.ParentalControls` (build com
  malcontent) e o pacote `malcontent` for removido, todo `flatpak run` falha ("Not allowed to
  query parental controls data for user N" — flatpak/flatpak#6142). A última seção do
  `20-stack.sh` só instala/repara quando o daemon tem o suporte (checagem compile-time via
  `strings`); no Fedora 45 ele não tem, então nada é instalado.
- PAM do greetd e o vendordir (Fedora 45+): o `greetd` passou a instalar a config em
  `/usr/lib/pam.d/greetd` e não cria mais `/etc/pam.d/greetd`. Como `/etc/pam.d` **vence** o
  vendordir (`pam.conf(5)`: "Files in `/etc/pam.d` override files with the same name in other
  directories"), escrever o asset em `/etc` num sistema assim o transforma num override
  permanente e defasado. O bloco do PAM em `50-configs.sh` detecta os dois diretórios, nunca
  sobrescreve a config do pacote e, quando precisa reparar, mira o diretório que o pacote usa.
  Não sobe o PAM sem `pam_selinux`: sem ele o SELinux em enforcing nega o `systemctl --user` da
  sessão e o niri volta para o login.
- Secret Service × oo7 (Fedora 45+): o `xdg-desktop-portal-gnome` arrasta `oo7-daemon`, que
  também declara `org.freedesktop.secrets`. O cofre do msbos é o **gnome-keyring** (entrada
  `Secret=gnome-keyring` do `niri-portals.conf`; o `.service` de D-Bus vem do pacote). O
  preset disabled não impede ativação por PAM/D-Bus. Nos RPMs consultados do F45, `pam_oo7`
  não é dependência obrigatória; a chamada opcional no PAM não prova que o módulo existe.
  O portal Secret e o nome `org.freedesktop.secrets` são interfaces distintas: trocar a rota
  do portal não escolhe o dono do nome. O `msbos-doctor` reporta o processo real; não troque
  nem desative cofres sem verificar a origem e preservar os segredos existentes.
- `/etc/os-release` **não é `%config`** do `fedora-release-common` (o pacote entrega um symlink
  para `/usr/lib/os-release`) e o systemd 262 não suporta `/etc/os-release.d` como drop-in. Por
  isso o `50-configs.sh` grava um arquivo REAL em `/etc` derivado da base: um upgrade do
  `fedora-release` pode restaurar o symlink e um upgrade do Fedora deixa a versão citada
  defasada — o `msbos-doctor` detecta os dois casos e manda rodar a etapa de novo. Reverter:
  `rm /etc/os-release && ln -s ../usr/lib/os-release /etc/os-release` (o original fica em
  `/etc/os-release.msbos-bak`).
- `assets/oomd.conf` só vale em `[OOM]`: as chaves são `SwapUsedLimit`,
  `DefaultMemoryPressureLimit` e `DefaultMemoryPressureDurationSec`. Com qualquer outra grafia
  (ex.: `[oomd]`/`SwapFull`) o systemd descarta o arquivo inteiro no boot com
  "Unknown section ... Ignoring." — e o tuning não vale sem nenhum aviso visível.
- VM de teste: o niri **rejeita renderização por software** (`llvmpipe`) por design — a VM
  precisa de virtio-gpu com `accel3d=yes` + `gl=on` no Spice, senão a sessão fica em tela preta
  (só aparece o aviso de depreciação do `systemd` no VT). Com o GL ligado ainda podem surgir
  artefatos/cursor invertido (bug do QEMU — qemu#2315): o bloco `debug` comentado no
  `assets/niri/config.kdl` (`disable-cursor-plane`, `disable-direct-scanout`,
  `wait-for-frame-completion-before-queueing`) é o contorno — flags confirmadas no niri 26.04.

## Convenções

- Bash estrito: `set -euo pipefail` em todo script; cada etapa começa com
  `source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"` (robusto ao cwd) e
  chama `require_fedora` quando depende de dnf.
- Tudo em português: comentários, logs e mensagens de erro.
- Toda ação que altera o sistema passa por `run_cmd`/`run_sh` (para o `--dry-run` funcionar);
  nunca execute comando mutante direto.
- Escrita de arquivos via `install_file`/`install_file_once`/`render_file` (garante backup
  `.msbos-bak` e respeito ao `DRY_RUN`) — nunca `cp` direto. Use `install_file_once` para
  configs que o usuário pode personalizar e `install_file` para o que o msbos é dono.
- Comandos: prefira `run_cmd` com argumentos em array (`run_cmd dnf -y "${DNFOPT}" install
  "${pkgs[@]}"`); `run_sh` (string) só quando houver pipe/redirect/`&&`. Nunca interpole
  variáveis dentro da string do `run_sh` — passe via `env` (ex.: `runuser -u "${TU}" -- env
  "HOME=${TU_HOME}"`).
- Dry-run não acessa a rede: consulte APIs/baixe assets apenas quando `DRY_RUN == 0`.
- Operações destrutivas passam por `exige_ok` (bloqueadas sem `--yes`).
- Idempotência: detecte antes de agir (`rpm -q`, `command -v`, existência de paths) e nunca
  sobrescreva personalização existente (ex.: `settings.toml` do Noctalia).
- Pacote opcional: falha vira aviso (`|| warn ...`); pacote essencial: `err ... ; exit 1`.
- dnf com `--setopt=install_weak_deps=0`; comandos como o usuário-alvo via
  `runuser -u ${TU} -- env HOME=... SHELL=...`.
- Comentários `# shellcheck disable=SCxxxx` onde o lint reclamaria (SC1091, SC2059 etc.).
- Commits em Conventional Commits, em português (ex.: `feat(noctalia): ...`, `fix: ...`,
  `docs: ...`).
- `assets/` é a fonte da verdade (configs, plugins, wallpapers); as etapas não geram arquivos.

## Memória do projeto

- Ao aprender algo durável sobre este projeto (decisão, convenção, armadilha, preferência do usuário), salve com a tool `memory_write` — uma frase objetiva por memória.
- As memórias são injetadas automaticamente no seu contexto (bloco `<project-memory>`); siga-as.
- Liste com `memory_list` e remova memórias obsoletas com `memory_delete`; o usuário também gerencia via `/memory`.
