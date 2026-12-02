# Arquitetura e etapas

[Português](arquitetura.md) · [English](arquitetura.en.md)

O msbos é uma **suíte de scripts bash idempotentes** — não há código compilado, pacote ou
build. O `install.sh` é o orquestrador; `lib/common.sh` concentra os helpers; cada
`scripts/NN-*.sh` é uma etapa; e `assets/` é a fonte da verdade dos arquivos instalados.

## Fluxo de execução

```mermaid
flowchart TD
    A[install.sh] -->|descobre e ordena| B[scripts/NN-*.sh]
    B --> C[lib/common.sh]
    B --> D[assets/]
    C --> E["/etc, /usr, /var e home do usuário"]
    D --> E
```

O `install.sh` roda as etapas em ordem lexicográfica. Para adicionar uma etapa, basta criar
`scripts/60-foo.sh`; ela entra no fluxo automaticamente.

```mermaid
flowchart LR
    G[10-gpu] --> S[20-stack] --> D[25-devtools] --> SV[30-services] --> T[40-tuning] --> C[50-configs] --> A[60-agent-skill]
```

## Estrutura do repositório

```text
install.sh              # orquestrador: flags, sudo, ordem das etapas, estado
bootstrap.sh            # baixa o repositório (.tar.gz) e chama o install.sh
lib/common.sh           # logs, dry-run, backups, usuário-alvo, helpers de arquivo
scripts/00-migrate-names.sh # migração de instalação antiga (no-op em instalação nova)
scripts/10-gpu.sh       # detecção de GPU + drivers
scripts/20-stack.sh     # pacotes do stack, apps GNOME, ghostty + LinuxToys
scripts/25-devtools.sh  # gcc, Rust, Node/nvm, pnpm/yarn, virtualização
scripts/30-services.sh  # greetd, daemons, tuned/oomd, podman rootless, SELinux
scripts/40-tuning.sh    # zram, sysctl, btrfs, governor, oomd
scripts/50-configs.sh   # niri, Noctalia, tema dark, greetd, wallpapers, Zed, zsh
scripts/55-niri-zoom.sh # opt-in: compila o fork do niri com zoom por output
scripts/60-agent-skill.sh # helper privilegiado (polkit), listas de root e skill de agentes
scripts/99-cleanup-legacy.sh # remove artefatos das gerações anteriores (no-op em instalação nova)
assets/                 # arquivos instalados (configs, helpers, units, wallpapers)
tests/                  # regressões da base mínima, rename-guard, pacotes, agent-skill
kickstart/              # exemplo de %post para instalação desatendida
iso/                    # build.sh: ISO netinst com kickstart (assets/iso/msbos.ks.in)
.github/workflows/ci.yml # oito jobs: bash -n, shellcheck, dry-run, iso, pacotes, rebranding, skill e site
```

### O que cada arquivo faz

- **`install.sh`** — parseia as flags, exporta as variáveis, reexecuta com `sudo` quando
  necessário (exceto em `--dry-run`), descobre as etapas, executa uma a uma e registra o
  sucesso em `/var/lib/msbos/steps/`. Se uma etapa falhar, mostra o código, o histórico e
  como retomar.
- **`bootstrap.sh`** — baixa o repositório como `.tar.gz`, extrai em um diretório temporário
  e chama o `install.sh`. Não precisa de `git`; aceita `MSBOS_REF`, `MSBOS_REPO`,
  `MSBOS_URL` e `MSBOS_KEEP`.
- **`lib/common.sh`** — carregado por todas as etapas. Define logs, `run_cmd`/`run_sh`
  (respeitam `DRY_RUN`), `exige_ok` (portão de operações destrutivas), `require_fedora`,
  `resolve_target_user`, `user_home`, `install_file`, `install_file_once` e `render_file`.

## `lib/common.sh`

| Função | Papel |
|---|---|
| `log`, `ok`, `warn`, `err` | Mensagens padronizadas (com cor apenas em TTY) |
| `run_cmd` | Executa um comando; em `DRY_RUN=1`, apenas registra o que faria |
| `run_sh` | Executa uma string de shell; também respeita o dry-run |
| `exige_ok` | Bloqueia operação destrutiva sem `--yes` ou confirmação interativa |
| `require_fedora` | Valida `/etc/os-release`, `ID`/`ID_LIKE` e a presença do `dnf` |
| `resolve_target_user` | Resolve `--user`, `SUDO_USER` ou o primeiro UID ≥ 1000 |
| `user_home` | Lê o home do usuário via `getent passwd` |
| `install_file` | Copia um asset para o destino, com backup `.msbos-bak`; sempre sobrescreve |
| `install_file_once` | Só instala se o destino não existir — para configs pessoais |
| `render_file` | Copia um asset substituindo `__VAR__` e força modo `0644` |
| `_backup_dst` | Cria o backup da primeira versão de um arquivo sobrescrito |

Detalhes importantes:

- `install_file` usa `install -D -m` para criar diretórios-pai, definir dono/contexto SELinux
  do destino e preservar o modo do asset. Um `cp -a` herdaria o dono de quem clonou o repo.
- `install_file_once` é a garantia de que `~/.config/niri/config.kdl`, `~/.zshrc`, o
  `config.toml` do Noctalia e outros arquivos pessoais **nunca** são sobrescritos.
- `render_file` existe para arquivos que precisam de um valor calculado (por exemplo,
  `__MINFREE__` no sysctl e `__TU_HOME__` no widget do control center).
- `exige_ok` retorna sucesso com `--yes`; em dry-run, bloqueia e registra; em modo interativo,
  pergunta `[s/N]`.

## Variáveis de ambiente

Contrato entre `install.sh`, `bootstrap.sh` e as etapas:

| Variável | Padrão | Efeito |
|---|---|---|
| `DRY_RUN` | `0` | `1` simula tudo, sem escrever, remover ou acessar a rede |
| `YES` | `0` | `1` autoriza operações destrutivas sem perguntar |
| `NO_GREETER` | `0` | `1` não adiciona o repo Terra nem instala o Noctalia Greeter |
| `TARGET_USER` | vazio | Usuário-alvo; se vazio, resolve `SUDO_USER`/UID ≥ 1000 |
| `GPU_PROFILE` | `auto` | `auto`, `intel`, `amd`, `nvidia`, `hybrid` ou `none` |

O bootstrap acrescenta `MSBOS_REF`, `MSBOS_REPO`, `MSBOS_URL` e `MSBOS_KEEP`.
As etapas também leem `FEDORA_VERSION`, exportada por `require_fedora`.

## As sete etapas base + a opt-in de zoom + migração

Além das sete etapas base abaixo, o `install.sh` roda `55-niri-zoom.sh` quando chamado com
`--with-niri-zoom` (compila o fork do niri com zoom por output; sem a flag é no-op),
`00-migrate-names.sh` (prepara uma instalação
antiga, sem apagar nada) e `99-cleanup-legacy.sh` (remove os artefatos antigos depois que os
novos já existem). Em uma instalação nova, as duas de migração são no-op.

### `10-gpu.sh` — detecção e drivers

- Lê `/sys/bus/pci/devices/*` (classe `03xx`) e os módulos já carregados (`nvidia`, `amdgpu`,
  `i915`/`xe`).
- Perfis: `auto` (detecta), `intel`, `amd`, `nvidia`, `hybrid`, `none`.
- **NVIDIA**: exige o RPM Fusion (free + nonfree, pré-requisito fatal no caminho NVIDIA),
  instala o `akmod-nvidia`
  e compila o módulo antes do reboot. Adiciona `nvidia-drm.modeset=1` ao kernel via `grubby`
  e instala o `profile.d/msbos-nvidia.sh` com offload GLX. Em híbrido, mantém a iGPU com
  Mesa e microcódigo. Com Secure Boot ativo, avisa que a chave do akmod precisa ser enrolada.
- **Intel/AMD**: instala `mesa-dri-drivers` e o microcódigo (`microcode_ctl` ou
  `amd-ucode-firmware`).
- **none**: avisa que a renderização será por software (llvmpipe) — o niri não funciona nesse
  modo por design.

O driver efetivo só vale depois do reboot.

### `20-stack.sh` — stack, apps e terminal

- **RPM Fusion**: habilita `free` + `nonfree` sempre, antes de qualquer pacote
  (`enable_rpmfusion` em `lib/common.sh`, idempotente por `rpm -q`). É o repositório do sistema
  para driver proprietário, `freeworld`/VA-API e pacotes nonfree; falha aqui é aviso — só o
  caminho NVIDIA do `10-gpu` torna o repo obrigatório.
- **Núcleo**: `greetd`, `niri`, `noctalia`, `jemalloc`, PipeWire/WirePlumber, portais
  (`xdg-desktop-portal` + `-gtk` + `-gnome`), polkit, udisks2/gvfs (+ `gvfs-smb`), NetworkManager
  (+ `-wifi`), tuned, fontes Noto, cursor Breeze, `gnome-keyring` (+ `-pam`, que destranca o cofre
  no login), `flatpak`, `zram-generator`, plymouth e o tema
  Plymouth spinner.
- **Energia**: `tuned-ppd`; um `power-profiles-daemon` já presente é trocado (conflita com o tuned).
- **Utilitários**: fastfetch, brightnessctl, playerctl, ntfs-3g, exfatprogs, dosfstools, fonte
  de emoji, `xdg-user-dirs`, `swaybg`, `wlsunset`, `ddcutil`, `pipewire-alsa`, `alsa-sof-firmware` e
  `alsa-ucm` (áudio de notebooks recentes). Com driver Intel (`iwlwifi`/`btintel`), o firmware de
  Wi-Fi e Bluetooth da Intel, que fica fora do "Minimal Install".
- **Apps GNOME**: `nautilus`, `gnome-text-editor`, `papers`, `loupe`, `file-roller`,
  `gnome-calculator`, `baobab`, `gnome-disk-utility`, `gnome-system-monitor`,
  `seahorse`, `decibels`, `showtime` e `mate-polkit` (agente polkit da sessão), mais os codecs
  GStreamer e os thumbnailers do Nautilus (só recomendados pelos apps). Vão numa transação única
  com `--skip-unavailable`: pacote fora do repo gera aviso, não aborta. O
  `tests/pacotes-resolvem.sh` (job `pacotes` do CI) confere que todos existem e se resolvem. Sem o
  ghostty (COPR fora do ar), instala o `foot` como terminal de reserva.
- **Terminal**: o `ghostty` (repo COPR `scottames`, instalado como asset em
  `assets/yum.repos.d/copr-ghostty.repo`) mais zsh, autosuggestions, syntax highlighting, fzf,
  bash-completion e a fonte JetBrains Mono.
- **Galeria de apps**: o `linuxtoys` (COPR `psygreg`, asset `yum.repos.d/copr-linuxtoys.repo`),
  sempre instalado. É um app GTK3 que instala software da própria curadoria com root e registra
  handlers MIME de `.rpm`/`.deb`/AppImage; se o COPR cair, sai aviso.
- **Contêineres**: `lazydocker` (repo do Fedora ou binário da release com sha256 verificado) e
  `podman-docker`.
- **Bluetooth**: instala `bluez` sempre; o serviço só sobe quando existe adaptador (um dongle
  plugado depois funciona sem reinstalar).
- **Greeter**: sem `--no-greeter`, adiciona o repo Terra e instala `noctalia-greeter`; se
  falhar, avisa e o greetd usa o greeter padrão.
- **Apps opcionais**: vêm da tela de seleção (`MSBOS_WITH`). Brave e ONLYOFFICE pelos repos
  oficiais, SSH_Orchestrator pelo RPM da release no GitHub, LocalSend pelo flatpak oficial do
  Flathub.
- **Malcontent**: se o `accounts-daemon` expõe `com.endlessm.ParentalControls`, garante o
  pacote `malcontent` (sem ele todo `flatpak run` falha). Caso contrário, não instala.

### `25-devtools.sh` — ferramentas de desenvolvimento

- `gcc`, `gcc-c++`, `make`, `pkgconf-pkg-config`.
- GitHub CLI (`gh`), `python3-ipykernel` e `python3-matplotlib` (REPL/gráficos do Zed).
- **Rust** via `rustup` em `~/.cargo`.
- **nvm** (última release; fallback fixo) e **Node.js LTS**, com `pnpm` e `yarn` globais.
- **Virtualização**: grupo `@virtualization` (KVM/QEMU, libvirt, virt-manager), `libvirtd`
  habilitado no boot e usuário no grupo `libvirt`. Avisa se `/dev/kvm` não existir.

Tudo é idempotente: detecta o que já existe e pula.

### `30-services.sh` — serviços e login

- Mascara `gdm` e `sddm` (se existirem), habilita o `greetd` e põe o boot em
  `graphical.target` (o Minimal Install sobe em `multi-user.target`, e o greetd só é puxado pelo
  alvo gráfico). Nada é parado na sessão atual.
- Cria sempre o usuário `greeter` (o Noctalia Greeter e o fallback `agreety` rodam com ele), ajusta o contexto
  SELinux `xdm_var_lib_t` para `/var/lib/noctalia-greeter` e aplica `restorecon`.
- Instala o módulo SELinux local `msbos-loadkeys-dontaudit`, que silencia o falso positivo
  do `loadkeys` no VT da sessão.
- Habilita `avahi-daemon` quando impressão está selecionada ou CUPS já existe; caso contrário,
  desativa Avahi. Desativa `cups` (o `cups.socket` continua para impressão sob demanda),
  `sssd`, `fprintd`, `dnf-automatic` (+ timer, mascarado), `systemd-pstore`. O
  `bluetooth` fica habilitado: só sobe quando existe adaptador. As atualizações ficam com o DNF.
- Religa o `cups.socket` quando o CUPS está instalado (o `disable` do `cups.service` o remove).
- Habilita `tuned` (o `tuned-ppd` vem junto), `podman.socket` e `systemd-oomd`; com o
  `podman-docker`, cria o symlink de compatibilidade `/var/run/docker.sock` e habilita o socket
  rootless do Podman para o `lazydocker` rodar sem sudo.

### `40-tuning.sh` — memória e desempenho

- **zram**: `/etc/systemd/zram-generator.conf` com `min(ram * 0.75, 16384)` e compactação
  `zstd` (75% da RAM, com teto de 16 GiB — máquinas pequenas não recebem zram maior que a
  própria RAM). O próprio generator é executado como sanidade; uma config inválida aborta a
  instalação.
- **sysctl**: `vm.swappiness=60`, `vm.vfs_cache_pressure=50` e `vm.min_free_kbytes` calculado
  como 1/64 da RAM (limitado entre 8 MiB e 8 GiB).
- **btrfs**: adiciona `compress=zstd:1` ao `/etc/fstab` quando o root é btrfs (com backup).
- **Governor**: fixa `performance` no boot somente em desktops **sem bateria**; com bateria,
  deixa o perfil de energia cuidar.
- **oomd**: aplica `/etc/systemd/oomd.conf` conservador.
- **tuned**: com `tuned-ppd`, usa a API PPD para `performance` apenas sem bateria;
  sem `tuned-ppd`, aplica `latency-performance`.

### `50-configs.sh` — configuração final

- **niri**: instala `~/.config/niri/config.kdl` uma única vez e o fallback
  `/etc/niri/config.kdl` sempre (com backup).
- **Portal do niri**: `~/.config/xdg-desktop-portal/niri-portals.conf` usa o backend GNOME
  (ScreenCast e FileChooser pelo Nautilus) com o GTK como fallback, e roteia a interface
  Secret para o `gnome-keyring`.
- **Noctalia**: `config.toml` uma vez; `90-greeter-sync.toml` e
  `91-widget-control-center.toml` são atualizados; paletas com backup; `settings.toml` e
  plugins só se ausentes. O `settings.toml` embarcado declara `config_version = 16`
  (o maior schema que o noctalia 5.4.1 do F44 aceita — com 20 o shell recusa o arquivo
  inteiro no boot); o 5.6.0 do F45 migra para 20 mantendo o layout. Um `settings.toml`
  já instalado que peça schema maior que o nosso é substituído (o antigo vai para
  `.msbos-bak`), senão a sessão fica nos defaults.
- **Tema dark**: instala `gtk-3.0`/`gtk-4.0/settings.ini` e o padrão dconf
  (`color-scheme=prefer-dark`, cursor `breeze_cursors`) e aplica `gsettings` como o usuário.
  Não há tema próprio: libadwaita ignora tema de usuário por design.
- **Secret Service**: não instala nada — o `.service` de D-Bus vem do próprio pacote
  `gnome-keyring`, que publica `org.freedesktop.secrets` sob demanda.
- **Plymouth e marca**: cria o tema de boot `msbos` a partir do spinner, troca o watermark,
  instala logo e avatar (`~/.face`).
- **Identidade do sistema**: gera `/etc/os-release` a partir de `/usr/lib/os-release` trocando
  só `NAME`/`PRETTY_NAME` (vira `msbos (base Fedora <versão>`); `ID`, `ID_LIKE`, `VERSION_ID`,
  `CPE_NAME` e `REDHAT_*` ficam intactos porque o dnf, os repositórios e o `require_fedora`
  dependem deles. Não existe drop-in oficial — `os-release(5)` do systemd 262 não tem
  `/etc/os-release.d`. O `msbos-doctor` avisa quando os dois arquivos divergem (upgrade do
  Fedora) ou quando o symlink do fedora-release voltou.
- **Wallpapers**: instala o helper e as imagens em `/usr/share/msbos-walls/`.
- **greetd**: escolhe Noctalia Greeter (com bundle de mascote) ou o greeter padrão; preserva o
  `/etc/pam.d/greetd` do pacote quando ele já tem `pam_selinux`; habilita o sync sem prompt via
  Polkit e dispara o Sync Now (se já houver uma sessão Noctalia; em instalação limpa, o
  autostart `msbos-greeter-sync` faz o primeiro sync no login).
- **Zed**: instala `assets/zed/` uma vez e o kernelspec `zed-python` do REPL.
- **Agente de IA** (`--agents`, opcional): `pi` instala o Pi (`pi.dev/install.sh`) e clona o
  `agents-config` na branch `pi`; `opencode` instala a CLI v2 e clona a branch `main`. Nos dois
  casos roda o `sync.sh` do repo.
- **Padrões**: Brave como navegador; Nautilus, Editor de Texto, Loupe, Papers, Showtime, File
  Roller e Decibels por `xdg-mime`.
- **Terminal**: ghostty e `.zshrc` uma vez; define zsh como shell e garante o caminho em
  `/etc/shells` (necessário para o `pkexec` do sync do greeter).
- **Autostart**: instala o seapplet com patch e o `msbos-greeter-sync`, que sincroniza a
  aparência com o greeter no primeiro
  login (marcador em `~/.local/state/msbos/greeter-sync.done`).
- **Permissões**: ajusta o dono dos arquivos do usuário e, se houver sessão Noctalia, dispara
  o sync final do greeter.

### `55-niri-zoom.sh` — zoom por output (opt-in)

Só roda com `--with-niri-zoom` (`WITH_NIRI_ZOOM=1`); sem a flag é no-op. Compila o commit
fixado do PR niri-wm/niri#3246 + o patch local (`assets/niri-zoom/niri-zoom-anchored.patch`)
em um container Fedora 44 e instala `/usr/local/bin/niri` (o `/usr/bin/niri` do pacote fica
intacto), com marcador de versão para idempotência. Instala `~/.config/niri/zoom.kdl`
(`movement-mode "anchored"` + `pan-modifier "super"`, `Mod+Alt+scroll`, reset e trava) e
adiciona `include "zoom.kdl"` ao config do usuário com backup e validação; se o config ficar
inválido, restaura o backup. Também instala os helpers `msbos-zoom-reset` e
`msbos-niri-zoom-remove`. Em `--dry-run` não acessa a rede, não chama podman e não compila.

### `60-agent-skill.sh` — helper privilegiado e skill de agentes

- **Helper** `/usr/local/libexec/msbos-priv` (root, sem escrita de grupo/outros, rótulo
  SELinux `bin_t`): é a única porta para root de um agente de IA. Aceita só `dnf-install`,
  `dnf-simulate-remove`, `dnf-remove`, `dnf-upgrade [--refresh]` e
  `svc-enable|disable|restart`, com nomes validados por regex (sem glob, caminho, URL ou
  opção) e lista de pacotes protegidos. `dnf-upgrade` atualiza o sistema inteiro (sem nomes
  de pacote) e aborta se a transação removeria um protegido; **o helper nunca reinicia nem
  desliga a máquina**. O `--dry-run` valida argumentos e checa os protegidos sem privilégio.
- **Polkit**: instala `org.msbos.priv.policy` (auth_admin) e avisa se o agente mate-polkit
  não estiver rodando na sessão — sem ele o `pkexec` não abre a janela de senha.
- **Listas de root**: `/etc/msbos/{allowed-units,protected}.list`, instaladas uma vez; o
  agente não as edita.
- **Trilha**: `/var/log/msbos/actions.log` (0750 root) registra `EXEC`,
  `SIMULATE-REMOVE`, `DENY` e `RESULT rc=` de cada chamada.
- **Skills**: copia `assets/agents/skills/msbos/` para `~/.agents/skills/msbos/`
  (arquivos do projeto sempre atualizados, com backup; `references/local.md` uma vez), copia
  `assets/agents/skills/noctalia-plugin/` para `~/.agents/skills/noctalia-plugin/` (sempre
  atualizada) e cria `~/.local/state/msbos/agent-backups/`.

## Assets e propriedade dos arquivos

`assets/` espelha os caminhos de destino e é instalado por `install_file`,
`install_file_once` ou `render_file`. A pasta `assets/selinux/` é a exceção: contém módulos
CIL instalados via `semodule`, não arquivos copiados.

| Tipo | Exemplos | Política |
|---|---|---|
| Config pessoal | `niri/config.kdl`, `noctalia/config.toml`, `.zshrc`, `ghostty/config`, `zed/*` | `install_file_once` — nunca sobrescreve |
| Config do projeto | `/etc/niri/config.kdl`, tema GTK/dconf, wallpapers, helpers, `xdg-desktop-portal/niri-portals.conf` | `install_file` — atualiza com backup |
| Estado da GUI | `~/.local/state/noctalia/settings.toml`, plugins | Só instala se ausente |
| Módulos SELinux | `assets/selinux/*.cil` | Instalados via `semodule` |
| Helper e skills de agentes | `assets/libexec/msbos-priv`, `assets/polkit/*.policy`, `assets/agents/skills/{msbos,noctalia-plugin}/*` | `install_file` (helper 755 root com `bin_t`, política 644); `references/local.md` uma vez |

## Idempotência, backups e estado

- **Toda etapa pode rodar de novo.** A detecção é feita antes de agir (`rpm -q`, `command -v`,
  existência de arquivos/unidades).
- **Backups**: arquivos sobrescritos ganham `.msbos-bak` na primeira vez; um backup
  existente nunca é sobrescrito.
- **Estado**: `/var/lib/msbos/steps/<etapa>` guarda a data/hora da conclusão. Em dry-run
  nada é gravado.
- **Falha**: o `install.sh` interrompe, mostra o código e orienta a rodar tudo de novo ou só a
  etapa que falhou.
- **Dry-run**: não instala, não remove, não escreve e não acessa a rede. Use
  `DRY_RUN=1 bash scripts/NN-*.sh` para simular uma etapa isolada sem root.

## Segurança de sessão e SELinux

- **Nada é parado durante a instalação.** Mascarar gdm/sddm (se existirem) e habilitar o
  greetd só vale no próximo boot; nada é removido na sessão viva.
- **PAM**: o `/etc/pam.d/greetd` precisa de `pam_selinux`; sem ele o `systemctl --user` da
  sessão é negado e o niri volta para o login. O instalador preserva o arquivo do pacote e só
  restaura a versão do projeto se detectar uma versão antiga sem `pam_selinux`.
- **SELinux**: o contexto do home do greeter (`xdm_var_lib_t`) e o módulo
  `msbos-loadkeys-dontaudit` evitam AVCs/falsos positivos no login.

## Decisões de projeto

| Decisão | Motivo |
|---|---|
| **Rota C** (script sobre Fedora existente) | É o caminho principal: usa a base e o hardware já instalados, sem infraestrutura de build |
| **ISO opcional** (`iso/build.sh`) | Remaster do netinst com kickstart embutido: reaproveita o Anaconda do Fedora (assinado, Secure Boot intacto) em vez de manter um instalador próprio |
| **Apps GNOME** | Os apps do dia a dia vêm do GNOME (GTK/libadwaita), o que mantém o visual consistente e dispensa Qt/KIO no sistema |
| **Dark do GNOME** | libadwaita ignora tema de usuário por design; o que vale é o `color-scheme` |
| **Noctalia em duas camadas** | Estilo no `config.toml`, estado da GUI no `settings.toml`; personalização da GUI sobrevive |
| **Configs pessoais uma vez** | Uma reexecução do instalador não come atalhos, temas e ajustes do usuário |
| **Nada é parado na sessão viva** | Evita derrubar o instalador e a sessão no meio de uma transação dnf |
| **Sem atualização automática** | O usuário controla quando atualizar (o `dnf-automatic` é desativado) |

## Verificação e CI

Não há `package.json`, `Makefile` nem suíte de testes unitários; o que existe são scripts de
regressão em `tests/` (base mínima, `settings.toml` do Noctalia, pacotes do dnf, rebranding e a
skill de agentes). A verificação local é:

```bash
# bash -n com vários arquivos só valida o PRIMEIRO (os demais viram $1, $2...).
# Por isso o loop, e o filtro de shebang (assets/bin/msbos-seapplet é Python).
scripts=()
for f in install.sh bootstrap.sh lib/common.sh scripts/*.sh assets/bin/* assets/libexec/* assets/niri-zoom/*.sh; do
  first="$(head -n1 "$f")"
  case "$first" in
    *bash*|*'/sh'*|*dash*|*ksh*) scripts+=("$f") ;;
  esac
done
for f in "${scripts[@]}"; do bash -n "$f" || exit 1; done

shellcheck -S warning "${scripts[@]}"
bash tests/base-minima-regressoes.sh   # exige util-linux-script
./tests/noctalia-settings-guard.sh
./tests/pacotes-resolvem.sh           # consulta o dnf; lento, roda no CI
./install.sh --dry-run
```

O CI em `.github/workflows/ci.yml` roda oito jobs a cada push/PR — cinco em um container
`fedora:45`, um também em `fedora:45` para a skill de agentes, e o do rebranding e o do site
direto no runner:

1. **sintaxe** — `bash -n` em todos os arquivos com shebang shell (um por vez).
2. **lint** — `shellcheck -S warning`.
3. **dry-run** — cria um usuário `ci` (UID 1000) e roda `./install.sh --dry-run --user ci`,
   também com `--with-niri-zoom` (a etapa `55` valida os assets sem rede nem compilação).
4. **iso** — `bash iso/build.sh --dry-run`: renderiza o kickstart, valida com `ksvalidator` e
   confere que os ids da seleção existem no catálogo — sem rede e sem gerar a ISO.
5. **pacotes** — `tests/pacotes-resolvem.sh`: as listas do `20-stack.sh` (com os COPRs do
   ghostty e do linuxtoys) passam por um `dnf install --assumeno`, que acusa nome inexistente ou conflito.
6. **rebranding** — `tests/rename-guard.sh`: bloqueia os nomes antigos fora dos scripts de
   migração/detecção e da documentação histórica.
7. **agent-skill** — a fase 1 de `tests/agent-skill/run.sh`: valida os assets do helper
   privilegiado e a matriz de argumentos do `msbos-priv`, sem root.
8. **site** — roda `python3 web/build.py` (valida os links e âncoras das páginas geradas) e
   falha se os `.html` versionados em `web/` estiverem desatualizados em relação aos `.md`.

## Desenvolvimento: adicionar uma etapa

1. Crie `scripts/60-foo.sh` com `#!/usr/bin/env bash`, `set -euo pipefail` e o `source` do
   `lib/common.sh`:

   ```bash
   #!/usr/bin/env bash
   # 60-foo.sh — o que a etapa faz.
   set -euo pipefail
   source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"
   require_fedora
   ```

2. Use `run_cmd`/`run_sh` para qualquer ação que altere o sistema e `install_file`/
   `install_file_once`/`render_file` para arquivos. Nunca `cp` direto.
3. Respeite as variáveis `DRY_RUN`, `YES`, `TARGET_USER` e `GPU_PROFILE` quando
   fizer sentido.
4. Encerre com `ok "..."`; falhas essenciais usam `err ...; exit 1`; pacotes opcionais usam
   `|| warn ...`.
5. Teste:

   ```bash
   DRY_RUN=1 bash scripts/60-foo.sh
   bash -n scripts/60-foo.sh
   shellcheck -S warning scripts/60-foo.sh
   ./install.sh --dry-run
   ```

Convenções: tudo em português (comentários, logs e mensagens), Bash estrito, `dnf` com
`--setopt=install_weak_deps=0`, comandos como o usuário-alvo via `runuser -u ... -- env
HOME=...`, e `# shellcheck disable=SCxxxx` quando o lint reclamar de forma justificada. O
`install.sh` executa as etapas com `bash`, então o bit de execução não é obrigatório, mas os
scripts do repo são executáveis por convenção.
