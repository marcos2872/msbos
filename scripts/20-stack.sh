#!/usr/bin/env bash
# 20-stack.sh — stack base (niri + Noctalia + greetd + áudio + utilitários)
# sobre uma instalação mínima do Fedora: apps GNOME essenciais, o que foi
# marcado na seleção de apps opcionais e o terminal ghostty.
#
# Métodos de instalação:
#   niri/Noctalia/greetd/áudio   → dnf (repos oficiais do Fedora)
#   RPM Fusion                   → repo oficial (free + nonfree), sempre habilitado
#   ghostty                      → COPR scottames (não há pacote oficial no Fedora)
#   LinuxToys                    → COPR psygreg (galeria de apps do sistema)
#   noctalia-greeter             → repo comunitário Terra (--no-greeter p/ pular)
#   Brave                        → repo oficial RPM da Brave Software
#   ONLYOFFICE                   → repo oficial RPM da ONLYOFFICE
#   LocalSend                    → flatpak oficial do Flathub (o Fedora não empacota; a release não tem RPM)
#   SSH_Orchestrator             → RPM da release oficial no GitHub
#   Editores (Zed/VS Code) e agente de IA → 25-devtools.sh (itens da seleção)
#   Itens opcionais              → catálogo em lib/common.sh (tela do install.sh)
#
# A base é o Fedora Everything com "Minimal Install": não há shell, apps KDE nem
# loja para remover — esta etapa só instala.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"
require_fedora

TU="$(resolve_target_user)" || exit 1
TU_HOME="$(user_home "${TU}")"
TU_SHELL="$(getent passwd "${TU}" | cut -d: -f7)"
[[ -n ${TU_SHELL} ]] || TU_SHELL=/bin/bash
log "stack: usuário-alvo: ${TU} (${TU_HOME})"

DNFOPT='--setopt=install_weak_deps=0'

# ─── 0a. Repositórios: RPM Fusion ───────────────────────────────────────────
# Habilitado sempre (não só com GPU NVIDIA): é o repositório do sistema para
# driver proprietário, aceleração de vídeo e pacotes nonfree. Tolerante: sem
# ele o resto da instalação continua (só o caminho NVIDIA do 10-gpu exige).
enable_rpmfusion \
  || warn "RPM Fusion indisponível — seguindo sem ele (NVIDIA, VA-API nonfree e codecs ficam de fora)"

# ─── 0b. Apps opcionais ─────────────────────────────────────────────────────
# O que instalar dos apps opcionais vem da tela de seleção do install.sh
# (MSBOS_WITH) — sem tela, valem os padrões do catálogo em lib/common.sh.
# Aqui só instalamos o que foi marcado.
log "stack: apps opcionais escolhidos: ${MSBOS_WITH:-padrões do catálogo}"

# install_lazydocker_verified — baixa o binário do lazydocker da última release
# oficial e só instala se o sha256 do tarball bater com o checksums.txt da MESMA
# release. Substitui o antigo "curl | bash" (que executa código remoto sem
# verificação nenhuma). Falha = não instala (nunca instala algo não verificado).
install_lazydocker_verified() {
  local dest='/usr/local/bin/lazydocker'
  local base='https://github.com/jesseduffield/lazydocker/releases/latest/download'
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: baixaria ${base}/checksums.txt + tarball Linux_x86_64, verificaria o sha256 e instalaria em ${dest}"
    return 0
  fi
  if ! command -v sha256sum >/dev/null 2>&1; then
    warn "lazydocker: sha256sum indisponível — não é possível verificar o binário"
    return 1
  fi
  local tmp asset esperado
  tmp="$(mktemp -d)" || return 1
  # 1) checksums oficiais da release
  if ! curl -fsSL --retry 2 --max-time 60 "${base}/checksums.txt" -o "${tmp}/checksums.txt"; then
    warn "lazydocker: falha ao baixar checksums.txt"
    rm -rf "${tmp}"; return 1
  fi
  # 2) nome do tarball linux/x86_64 dentro do checksums.txt
  asset="$(awk '$2 ~ /_Linux_x86_64\.tar\.gz$/ {print $2; exit}' "${tmp}/checksums.txt")"
  if [[ -z ${asset} ]]; then
    warn "lazydocker: tarball Linux_x86_64 não encontrado no checksums.txt"
    rm -rf "${tmp}"; return 1
  fi
  esperado="$(awk -v f="${asset}" '$2 == f {print $1}' "${tmp}/checksums.txt")"
  # sanidade: hash tem de ser sha256 em hex (evita instalar algo valendo-se de
  # uma linha malformada do checksums.txt)
  if [[ ! ${esperado} =~ ^[0-9a-fA-F]{64}$ ]]; then
    warn "lazydocker: hash inválido no checksums.txt para ${asset}"
    rm -rf "${tmp}"; return 1
  fi
  # 3) baixa o tarball
  if ! curl -fsSL --retry 2 --max-time 180 "${base}/${asset}" -o "${tmp}/${asset}"; then
    warn "lazydocker: falha ao baixar ${asset}"
    rm -rf "${tmp}"; return 1
  fi
  # 4) VERIFICA — hash divergente aborta a instalação
  printf '%s  %s\n' "${esperado}" "${tmp}/${asset}" > "${tmp}/sha256sum"
  if ! run_cmd sha256sum -c "${tmp}/sha256sum" >/dev/null; then
    warn "lazydocker: checksum de ${asset} NÃO confere — instalação abortada"
    rm -rf "${tmp}"; return 1
  fi
  # 5) extrai e instala (busca o binário em qualquer nível do archive — o
  # layout da release já mudou de formato no passado)
  run_cmd tar -xzf "${tmp}/${asset}" -C "${tmp}" || { rm -rf "${tmp}"; return 1; }
  local bin
  bin="$(find "${tmp}" -type f -name lazydocker -print -quit 2>/dev/null || true)"
  if [[ -z ${bin} ]]; then
    warn "lazydocker: binário não encontrado dentro de ${asset}"
    rm -rf "${tmp}"; return 1
  fi
  run_cmd install -m 0755 "${bin}" "${dest}" || { rm -rf "${tmp}"; return 1; }
  rm -rf "${tmp}"
  ok "lazydocker ${asset} instalado e verificado (sha256 OK) em ${dest}"
}

# ─── 1. Núcleo (obrigatório) ────────────────────────────────────────────────
# breeze-cursor-theme: cursor breeze_cursors, compartilhado por todos os apps
# (inclusive os GTK; continua sendo o cursor do projeto).
CORE=(
  greetd niri noctalia jemalloc
  pipewire pipewire-pulseaudio wireplumber
  # -gnome é o backend do ScreenCast (compartilhar janela/tela) que o niri
  # recomenda; com install_weak_deps=0 a recomendação não vem sozinha.
  xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-gnome
  polkit udisks2 gvfs gvfs-mtp gvfs-smb gvfs-fuse
  # -wifi (puxa o wpa_supplicant, ativado sob demanda): sem ele não há Wi-Fi,
  # nem de um dongle USB plugado depois
  NetworkManager NetworkManager-wifi
  # upower: bateria e aviso de bateria fraca no Noctalia (só recomendado por ele)
  upower
  tuned
  curl git xdg-utils
  # rsync: o auto-update do Zed baixa e aplica a versão nova com ele; sem o
  # pacote o editor avisa a cada checagem e a atualização não é aplicada
  rsync
  google-noto-sans-fonts google-noto-sans-mono-fonts
  breeze-cursor-theme
  # cofre (Secret Service): gnome-keyring ativa org.freedesktop.secrets no bus;
  # o -pam (pam_gnome_keyring.so, chamado pelo PAM do greetd) destranca o
  # cofre no login — sem ele, todo app libsecret pede a senha do keyring
  gnome-keyring gnome-keyring-pam
  # flatpak: LocalSend e a checagem de malcontent dependem dele
  flatpak
  # zram-generator: o 40-tuning.sh só escreve a config; sem o pacote ela não vale
  zram-generator
  # plymouth: o tema de boot msbos (50-configs) reaproveita o spinner
  plymouth plymouth-theme-spinner
  # fuse-libs (FUSE 2): o Fedora só traz a libfuse3, e AppImage precisa de
  # libfuse.so.2 — sem ela o mouse duplo no arquivo só mostra "dlopen()"
  fuse-libs
)
log "stack: instalando núcleo: ${CORE[*]}"
if ! run_cmd dnf -y "${DNFOPT}" install "${CORE[@]}"; then
  # espelho fora de sincronia (checksum de repomd/404 de repodata) é
  # transitório: limpa o cache e tenta UMA vez de novo antes de desistir
  warn "núcleo: falha na 1ª tentativa (espelho fora de sincronia?) — limpando cache e tentando de novo"
  run_cmd dnf clean all || true
  if ! run_cmd dnf -y "${DNFOPT}" install "${CORE[@]}"; then
    err "falha ao instalar o núcleo do stack — abortando"
    exit 1
  fi
fi
ok "núcleo instalado"

# niri: o CORE instala se faltar, mas 'dnf install' não sobe a versão de um
# pacote já instalado — sem isso o compositor fica congelado na versão da
# instalação original. É um upgrade SÓ do niri (e das dependências dele), não
# do sistema; vale no próximo login.
run_cmd dnf -y "${DNFOPT}" upgrade niri \
  || warn "niri: falha ao atualizar (segue a versão instalada)"

# openssl3-libs: o Fedora 45 passou a trazer o OpenSSL 4 (libssl.so.4) e os
# binários pré-compilados que o Zed baixa (o package-version-server do
# package.json) ainda pedem libssl.so.3. No Fedora 44 quem fornece esse .so é o
# próprio openssl-libs e o pacote de compat não existe — por isso a checagem
# pelo arquivo, não pela versão do Fedora.
if [[ ! -e /usr/lib64/libssl.so.3 ]]; then
  run_cmd dnf -y "${DNFOPT}" install openssl3-libs \
    || warn "openssl3-libs indisponível — o LSP de package.json do Zed não sobe"
fi

# perfis de energia: tuned-ppd (a API do power-profiles-daemon servida pelo
# tuned, padrão do Fedora 41+). O power-profiles-daemon conflita com o tuned na
# unit (Conflicts=tuned.service) e no pacote (ppd-service): com os dois, o PPD
# sobe, o tuned do CORE fica parado e o tuning do 40-tuning não vale. O Minimal
# Install não traz nenhum dos dois; uma base que já tenha o PPD é trocada.
if rpm -q tuned-ppd >/dev/null 2>&1; then
  log "stack: perfis de energia: tuned-ppd (API PPD do tuned)"
elif rpm -q power-profiles-daemon >/dev/null 2>&1; then
  log "stack: perfis de energia: trocando power-profiles-daemon por tuned-ppd (conflita com o tuned)"
  run_cmd dnf -y "${DNFOPT}" swap power-profiles-daemon tuned-ppd \
    || warn "perfis de energia: falha na troca — o tuned segue parado pelo PPD"
else
  run_cmd dnf -y "${DNFOPT}" install tuned-ppd \
    || warn "sem gerenciador de perfis de energia (tuned-ppd indisponível)"
fi

# ─── 2. Utilitários leves ───────────────────────────────────────────────────
# instala_tolerante <rótulo> <pacotes...> — UMA transação dnf (cada dnf relê os
# metadados; um por pacote custava minutos). --skip-unavailable pula nome
# inexistente; se a transação falhar por outro motivo (conflito), cai para um
# pacote por vez. Pacote ausente vira aviso, nunca aborta.
instala_tolerante() {
  local rotulo="$1" p faltando=(); shift
  if ! run_cmd dnf -y "${DNFOPT}" install --skip-unavailable "$@"; then
    warn "${rotulo}: transação única falhou — tentando pacote por pacote"
    for p in "$@"; do
      run_cmd dnf -y "${DNFOPT}" install "${p}" || true
    done
  fi
  [[ ${DRY_RUN} == 1 ]] && return 0
  for p in "$@"; do
    rpm -q --whatprovides "${p}" >/dev/null 2>&1 || faltando+=("${p}")
  done
  if ((${#faltando[@]} > 0)); then
    warn "${rotulo}: ${#faltando[@]} pacote(s) não instalado(s): ${faltando[*]}"
  fi
}

# gvfs/ntfs-exfat: sem eles o erro é "Not authorized to perform operation"
# (udisks2 sem gvfs) ou volume ilegível (NTFS/exFAT de SSDs externos).
# Cofre: o gnome-keyring (CORE) é o Secret Service da sessão.
# A base mínima (@core) não traz fonte de emoji nem xdg-user-dirs (pastas
# Documentos/Downloads/... criadas no login pelo autostart dele).
UTILS=(
  fastfetch brightnessctl playerctl ntfs-3g exfatprogs dosfstools
  google-noto-color-emoji-fonts xdg-user-dirs
  swaybg wlsunset ddcutil pipewire-alsa
  # wl-clipboard: wl-copy/wl-paste no Wayland (o niri não tem o do X11)
  wl-clipboard
  # áudio: firmware SOF (Intel 10ª ger.+ e alguns AMD; fica no grupo
  # hardware-support, fora do Minimal Install) e os perfis UCM (fone/HDMI)
  alsa-sof-firmware alsa-ucm
)
instala_tolerante utilitários "${UTILS[@]}"

# Firmware Intel: o linux-firmware recomenda o das outras marcas (Realtek,
# Atheros, MediaTek, Broadcom), mas o da Intel fica no grupo hardware-support,
# fora do "Minimal Install". O driver carrega sem ele e a placa fica muda
# ("Direct firmware load for iwlwifi-... failed"). Vale no próximo boot.
FW_INTEL=()
[[ -d /sys/module/iwlwifi ]] && FW_INTEL+=(iwlwifi-mvm-firmware iwlwifi-mld-firmware iwlwifi-dvm-firmware)
[[ -d /sys/module/btintel ]] && FW_INTEL+=(iwlbluetooth-firmware)
if ((${#FW_INTEL[@]} > 0)); then
  instala_tolerante firmware-intel "${FW_INTEL[@]}"
fi

# ─── 2b. Apps GNOME + terminal ghostty ──────────────────────────────────────
# A base mínima não traz app nenhum: esta lista é o desktop do msbos. O tema é
# o dark padrão do GNOME (libadwaita) — não há tema próprio, e o Breeze/KDE saiu
# junto com os apps Qt.
#   • nautilus: arquivos (MIME inode/directory) · gnome-text-editor: texto
#   • papers: PDF · loupe: imagens · file-roller: archives
#   • gnome-calculator · baobab (uso de disco) · gnome-disk-utility (discos)
#   • gnome-system-monitor · seahorse (GUI do cofre)
#   • decibels (áudio: abre o arquivo, sem indexador — o GNOME Música depende
#     do localsearch residente) · showtime (vídeo)
#   • captura de tela: a do próprio niri (Print); o gnome-screenshot depende da
#     API do GNOME Shell e não funciona no niri
#   • codecs GStreamer (mp4/mkv/mp3/flac) e thumbnailers do Nautilus: só são
#     recomendados pelos apps e não vêm com install_weak_deps=0
#   • mate-polkit: agente de autenticação polkit para o niri (o polkit-kde saiu);
#     o binário é spawnado pelo config do niri
#   • ghostty: terminal padrão, do COPR scottames (o Fedora não empacota). O repo
#     entra como asset, no mesmo padrão do Terra do greeter: se o COPR sumir, o
#     dnf falha, sai aviso e o resto da instalação segue.
install_file "yum.repos.d/copr-ghostty.repo" "/etc/yum.repos.d/msbos-copr-ghostty.repo"

APPS_GNOME=(
  nautilus gnome-text-editor papers loupe file-roller
  gnome-calculator baobab gnome-disk-utility
  gnome-system-monitor seahorse
  decibels gjs showtime mate-polkit ghostty  # gjs: o decibels do F45 não declara o interpretador (script gjs)
  gstreamer1-plugins-good gstreamer1-plugins-bad-free gstreamer1-plugins-ugly-free gstreamer1-plugin-openh264
  glycin-thumbnailer gst-thumbnailers
)
instala_tolerante apps "${APPS_GNOME[@]}"
# Sem o ghostty (COPR fora do ar) a base mínima fica sem terminal nenhum — nem
# para rodar o msbos-doctor. O foot (~1 MiB) aparece no launcher (Super+D).
if [[ ${DRY_RUN} == 0 ]] && ! rpm -q ghostty >/dev/null 2>&1; then
  warn "ghostty ausente — instalando o foot como terminal de reserva (abra pelo launcher)"
  run_cmd dnf -y "${DNFOPT}" install foot || warn "foot: falha na instalação — sistema sem terminal gráfico"
fi

# ─── 2c. Galeria de apps: LinuxToys (COPR psygreg) ──────────────────────────
# App GTK3 que instala software da própria curadoria (dnf, Flatpak, AppImage) e
# puxa gtk3/vte291/zenity. O Fedora não o empacota; o repo entra como asset, no
# mesmo padrão do ghostty, com includepkgs para o COPR não substituir o Fedora.
install_file "yum.repos.d/copr-linuxtoys.repo" "/etc/yum.repos.d/msbos-copr-linuxtoys.repo"
run_cmd dnf -y "${DNFOPT}" install linuxtoys \
  || warn "LinuxToys: falha ao instalar (COPR psygreg) — instale depois com 'dnf install linuxtoys'"

# ─── 3. Terminal: zsh com autocomplete + fonte ──────────────────────────────
TERM_PKGS=(zsh zsh-autosuggestions zsh-syntax-highlighting fzf bash-completion jetbrains-mono-fonts)
instala_tolerante terminal "${TERM_PKGS[@]}"

# ─── 4. Contêineres: lazydocker (TUI) + compat docker/podman ────────────────
# Item "containers" da seleção. Idempotente: se o binário já existe, não faz nada.
if ! selecao_contem containers; then
  log "stack: contêineres fora da seleção — lazydocker/podman-docker/docker-compose ignorados"
elif command -v lazydocker >/dev/null 2>&1; then
  ok "lazydocker já instalado"
else
  # 1ª tentativa: repo do Fedora
  if ! run_cmd dnf -y "${DNFOPT}" install lazydocker; then
    # 2ª tentativa: binário da release oficial COM verificação de sha256.
    # Não usamos o instalador oficial (curl | bash): baixamos o tarball e o
    # checksums.txt da mesma release e só instalamos se o hash bater.
    warn "lazydocker fora dos repos — instalando binário verificado (sha256) da release oficial"
    install_lazydocker_verified || warn "lazydocker: falha na instalação verificada"
  fi
fi
if selecao_contem containers; then
  # docker-compose é o provider que o `podman compose` procura em
  # /usr/libexec/docker/cli-plugins; sem ele o comando só falha.
  run_cmd dnf -y "${DNFOPT}" install podman-docker docker-compose \
    || warn "contêineres: 'podman-docker'/'docker-compose' indisponível — ignorado"
fi

# ─── 5. Bluetooth ───────────────────────────────────────────────────────────
# Sempre instalado: o bluetooth.service só sobe quando o udev vê um adaptador
# (bluetooth.target + ConditionPathIsDirectory=/sys/class/bluetooth), então sem
# hardware não custa RAM — e um dongle USB plugado depois funciona sem
# reinstalar. Áudio BT (SBC/AAC/LDAC/LC3) já vem no pipewire-libs; o agente de
# pareamento é o do Noctalia.
run_cmd dnf -y "${DNFOPT}" install bluez || warn "bluez: falha na instalação"

# ─── 6. Greeter do Noctalia (repo comunitário Terra) ────────────────────────
if [[ ${NO_GREETER} == 1 ]]; then
  log "stack: greeter Noctalia desativado (--no-greeter)"
else
  install_file "yum.repos.d/terra.repo" "/etc/yum.repos.d/msbos-terra.repo"
  warn "repo comunitário Terra (fyralabs) habilitado para o pacote noctalia-greeter"
  run_cmd dnf -y "${DNFOPT}" install noctalia-greeter \
    || warn "noctalia-greeter indisponível — o greetd usará o greeter padrão"
fi

# ─── 7. Aplicativos do usuário ──────────────────────────────────────────────
# Os editores (Zed e VS Code) e o agente de IA são itens da seleção e vivem no
# 25-devtools.sh, junto do resto do ferramental de programação.

# Apps opcionais (marcados na seleção): navegador, escritório, cliente SSH e
# LocalSend só entram se o item correspondente foi escolhido.
BRAVE_OK=0; OFFICE_OK=0; SSHORCH_OK=0; LOCALSEND_OK=0
selecao_contem brave && BRAVE_OK=1
selecao_contem office && OFFICE_OK=1
selecao_contem sshorch && SSHORCH_OK=1
selecao_contem localsend && LOCALSEND_OK=1
if ((BRAVE_OK + OFFICE_OK + SSHORCH_OK + LOCALSEND_OK > 0)); then
  log "stack: extras marcados (brave=${BRAVE_OK} office=${OFFICE_OK} sshorchestrator=${SSHORCH_OK} localsend=${LOCALSEND_OK})"
fi
if ((BRAVE_OK)); then
# Brave — repo oficial da Brave Software (dnf5 em F41+; fallback dnf4)
if ! rpm -q brave-browser >/dev/null 2>&1; then
  log "stack: Brave (repo oficial RPM)"
  if command -v dnf5 >/dev/null 2>&1; then
    run_cmd dnf config-manager addrepo --from-repofile=https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo \
      || warn "Brave: falha ao adicionar o repo (dnf5)"
  else
    run_cmd dnf config-manager --add-repo=https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo \
      || warn "Brave: falha ao adicionar o repo (dnf4)"
  fi
  run_cmd dnf -y "${DNFOPT}" install brave-browser || warn "Brave: falha na instalação"
else
  ok "Brave já instalado"
fi
fi  # BRAVE_OK

if ((OFFICE_OK)); then
# ONLYOFFICE — repo oficial
if ! rpm -q onlyoffice-desktopeditors >/dev/null 2>&1; then
  log "stack: ONLYOFFICE Desktop Editors (repo oficial RPM)"
  run_cmd dnf -y install https://download.onlyoffice.com/repo/centos/main/noarch/onlyoffice-repo.noarch.rpm \
    || warn "ONLYOFFICE: falha ao adicionar o repo"
  run_cmd dnf -y "${DNFOPT}" install onlyoffice-desktopeditors \
    || warn "ONLYOFFICE indisponível — instale manualmente o RPM oficial"
else
  ok "ONLYOFFICE já instalado"
fi
fi  # OFFICE_OK

if ((SSHORCH_OK)); then
# SSH_Orchestrator — cliente SSH/SFTP (Tauri), RPM da release oficial no GitHub
if rpm -qa | grep -qi '^ssh-orchestrator'; then
  ok "SSH_Orchestrator já instalado"
else
  log "stack: SSH_Orchestrator (RPM da release mais recente no GitHub)"
  SSH_ORCH_API="https://api.github.com/repos/marcos2872/SSH_Orchestrator/releases/latest"
  SSH_ORCH_URL=""
  if [[ ${DRY_RUN} == 0 ]]; then
    SSH_ORCH_URL="$(curl -fsSL "${SSH_ORCH_API}" 2>/dev/null \
      | grep -oE '"browser_download_url":[[:space:]]*"[^"]*x86_64\.rpm"' \
      | head -n1 | sed -E 's/.*"([^"]+)"$/\1/' || true)"
  fi
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: baixaria o RPM x86_64 da última release (${SSH_ORCH_API}) e instalaria com dnf"
  elif [[ -n ${SSH_ORCH_URL} ]]; then
    run_cmd dnf -y "${DNFOPT}" install "${SSH_ORCH_URL}" \
      || warn "SSH_Orchestrator: falha ao instalar o RPM da release"
  else
    warn "SSH_Orchestrator: não encontrei asset .x86_64.rpm na última release"
  fi
fi
fi  # SSHORCH_OK

if ((LOCALSEND_OK)); then
# LocalSend — compartilhamento de arquivos na LAN (alternativa ao AirDrop).
# O Fedora não empacota e a release oficial não publica RPM: instalamos o
# flatpak OFICIAL do desenvolvedor no Flathub (org.localsend.localsend_app —
# o mesmo canal indicado no site oficial). O remote flathub é criado se faltar.
# Idempotente: se o app já está instalado, não faz nada.
LOCALSEND_ID='org.localsend.localsend_app'
if ! command -v flatpak >/dev/null 2>&1; then
  warn "LocalSend: flatpak ausente — instale pelo Flathub (${LOCALSEND_ID})"
elif flatpak list --app --columns=application 2>/dev/null | grep -qx "${LOCALSEND_ID}"; then
  ok "LocalSend já instalado (flatpak)"
else
  log "stack: LocalSend (flatpak oficial do Flathub)"
  flatpak remotes --columns=name 2>/dev/null | grep -qx flathub \
    || run_cmd flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo \
    || warn "LocalSend: falha ao adicionar o remote flathub"
  run_cmd flatpak install -y flathub "${LOCALSEND_ID}" \
    || warn "LocalSend: falha na instalação pelo flatpak"
fi
fi  # LOCALSEND_OK

# Impressão (item "print"): o @core não traz CUPS, então ONLYOFFICE/Brave não
# imprimem. O socket sobe o cupsd sob demanda (nada residente sem uso) e vale
# no próximo boot; as impressoras são adicionadas em http://localhost:631.
# Reexecução também repara a descoberta de uma instalação anterior do CUPS.
if selecao_contem print || rpm -q cups >/dev/null 2>&1; then
  if run_cmd dnf -y "${DNFOPT}" install cups cups-filters avahi; then
    run_cmd systemctl enable cups.socket || warn "impressão: falha ao habilitar cups.socket"
    ok "impressão: CUPS instalado (sob demanda via cups.socket)"
  else
    warn "impressão: falha ao instalar o CUPS"
  fi
fi

# ─── 9. Flatpak × controle parental (malcontent) ────────────────────────────
# Só importa quando o accounts-daemon desta versão do Fedora tem o suporte a
# parental controls compilado (interface com.endlessm.ParentalControls). Nesse
# caso, se o pacote malcontent (dono da regra polkit da consulta) for removido,
# TODO `flatpak run` falha com "Not allowed to query parental controls data
# for user N" (flatpak/flatpak#6142). A checagem abaixo é compile-time: sem a
# interface no daemon, o flatpak usa o fallback e o malcontent é dispensável.
if command -v flatpak >/dev/null 2>&1; then
  if grep -qs 'com\.endlessm\.ParentalControls' /usr/libexec/accounts-daemon 2>/dev/null; then
    if rpm -q malcontent >/dev/null 2>&1; then
      run_cmd dnf -y mark user malcontent \
        || warn "malcontent: falha ao marcar como user-installed"
    else
      warn "flatpak + parental controls: malcontent ausente — reparando (sem ele nenhum flatpak abriria)"
      run_cmd dnf -y "${DNFOPT}" install malcontent \
        || warn "malcontent: falha na instalação — flatpaks podem não abrir"
      # o accounts-daemon expõe as interfaces de parental controls ao subir;
      # o try-restart recarrega (não faz nada se o serviço estiver parado)
      run_cmd systemctl try-restart accounts-daemon || true
    fi
  else
    log "stack: accounts-daemon sem parental controls — malcontent não é necessário"
  fi
else
  log "stack: flatpak ausente — malcontent não é necessário"
fi

run_cmd dnf clean all || true
ok "stack instalado"
