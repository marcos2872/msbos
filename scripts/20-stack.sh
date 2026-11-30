#!/usr/bin/env bash
# 20-stack.sh — stack base (Hyprland + quickshell + greetd + áudio + utilitários)
# sobre a base Fedora KDE: apps KDE essenciais, o que foi marcado na seleção de
# apps opcionais, tema dark do KDE (Breeze Dark) e curadoria do LibreOffice.
#
# Métodos de instalação:
#   Hyprland/ecossistema hypr*   → COPR comunitário nett00n/hyprland (o Fedora
#                                  44/45 não empacota o compositor)
#   quickshell/greetd/áudio      → dnf (repos oficiais do Fedora)
#   Brave                        → repo oficial RPM da Brave Software
#   ONLYOFFICE                   → repo oficial RPM da ONLYOFFICE
#   LocalSend                    → flatpak oficial do Flathub (o Fedora não empacota; a release não tem RPM)
#   SSH_Orchestrator             → RPM da release oficial no GitHub
#   Editores (Zed/VS Code) e agente de IA → 25-devtools.sh (itens da seleção)
#   Itens opcionais              → catálogo em lib/common.sh (tela do install.sh)
#
# A base é o Fedora KDE: os apps KDE essenciais e os plasma-discover* instalados
# ficam quando o item "discover" é marcado. O shell do Plasma sai de cena com
# remoção AGENDADA para o próximo boot (seção 8); quem loga é o Hyprland.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"
require_fedora

TU="$(resolve_target_user)" || exit 1
TU_HOME="$(user_home "${TU}")"
TU_SHELL="$(getent passwd "${TU}" | cut -d: -f7)"
[[ -n ${TU_SHELL} ]] || TU_SHELL=/bin/bash
log "stack: usuário-alvo: ${TU} (${TU_HOME})"

DNFOPT='--setopt=install_weak_deps=0'

# ─── 0. Apps opcionais ───────────────────────────────────────────────────────
# O que instalar dos apps opcionais vem da tela de seleção do install.sh
# (MSBOS_WITH) — sem tela, valem os padrões do catálogo em lib/common.sh.
# Aqui só instalamos o que foi marcado; nada é removido por causa da escolha,
# exceto o Discover/PackageKit, que sai quando o item "discover" não foi marcado.
log "stack: apps opcionais escolhidos: ${MSBOS_WITH:-padrões do catálogo}"

# Captura a loja e todos os pacotes plasma-discover* instalados para marcá-los e protegê-los da
# remoção do shell. A query não instala pacotes e falha fechada: sem a lista
# completa, não é seguro continuar e agendar a remoção.
DISCOVER_INSTALLED=''
if ! DISCOVER_INSTALLED="$(rpm -qa --qf '%{NAME}\n' 'plasma-discover*' 2>/dev/null)"; then
  err "stack: não consegui listar os pacotes plasma-discover — abortando por segurança"
  exit 1
fi
DISCOVER_PKGS=()
while IFS= read -r p; do
  case "${p}" in
    '') continue ;;
    plasma-discover*) DISCOVER_PKGS+=("${p}") ;;
  esac
done <<< "${DISCOVER_INSTALLED}"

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
# O Hyprland vem do COPR: o repo precisa existir ANTES do dnf resolver o
# núcleo. O excludepkgs do asset impede que o COPR substitua o quickshell
# (oficial do Fedora); as libs do ecossistema (aquamarine, hyprtoolkit...) vêm
# dele, porque é a versão que casa com o compositor.
# O repo Terra era do msbos e só existia pelo noctalia-greeter: numa instalação
# anterior ele continua em /etc/yum.repos.d e o dnf seguiria baixando metadados
# de um repo sem uso. É um arquivo nosso (prefixo msbos-), então a remoção é
# segura e idempotente.
if [[ -f /etc/yum.repos.d/msbos-terra.repo ]]; then
  run_cmd rm -f /etc/yum.repos.d/msbos-terra.repo
  log "stack: repo Terra (noctalia-greeter) removido — o greeter agora é o tuigreet"
fi
install_file "yum.repos.d/hyprland-copr.repo" "/etc/yum.repos.d/msbos-hyprland.repo"
warn "COPR nett00n/hyprland habilitado (Hyprland + ecossistema hypr*)"
# O shell (MacShell) precisa do quickshell 0.3.x e do binário `qs`; o pacote do
# Fedora é 0.2.1 e não tem o `qs`.
install_file "yum.repos.d/quickshell-copr.repo" "/etc/yum.repos.d/msbos-quickshell.repo"
warn "COPR errornointernet/quickshell habilitado (quickshell-git, que traz o qs)"

# breeze-icon-theme/breeze-cursor-theme: ícones (breeze-dark) e cursor
# (breeze_cursors) do KDE — entram no CORE para sobreviverem a qualquer
# limpeza/remoção (a cascata do dnf não leva pacotes instalados como user).
CORE=(
  greetd tuigreet cage gtkgreet jemalloc
  # tuigreet é o fallback de texto do greeter; cage + gtkgreet dão a tela
  # de login gráfica (CSS do repo, wallpaper do msbos ao fundo)
  hyprland hyprshot hypridle hyprlock hyprpolkitagent hyprpicker
  # quickshell-git vem do COPR (traz /usr/bin/qs, exigido pelo MacShell)
  quickshell-git xdg-desktop-portal-hyprland
  # dependências do shell: shader do vidro (qsb), svg, clipboard/emoji, gravação,
  # pickers e notificações
  qt6-qtshadertools qt6-qtsvg inotify-tools cliphist wf-recorder zenity kdialog libnotify
  pipewire pipewire-pulse wireplumber
  # o portal do Hyprland cobre ScreenCast/Screenshot; o GTK fica de fora dos
  # backends e só o FileChooser dele é usado (ver hyprland-portals.conf).
  xdg-desktop-portal xdg-desktop-portal-gtk
  polkit polkit-kde udisks2 gvfs gvfs-mtp
  NetworkManager
  tuned
  curl git xdg-utils
  google-noto-sans-fonts google-noto-sans-mono-fonts
  # Inter: fonte do shell (o mais próximo do SF Pro do macOS entre as livres)
  rsms-inter-fonts
  # grim/slurp: backend do hyprshot (captura de tela do Hyprland)
  grim slurp wl-clipboard
  breeze-icon-theme breeze-cursor-theme
  # assets do spinner usados pelo tema de boot msbos (ver 50-configs.sh)
  plymouth-theme-spinner
)
# Numa instalação anterior o `quickshell` do Fedora está instalado e conflita em
# arquivos com o `quickshell-git`: troca explícita antes do núcleo.
if rpm -q quickshell >/dev/null 2>&1 && ! rpm -q quickshell-git >/dev/null 2>&1; then
  log "stack: trocando quickshell (Fedora 0.2.1) por quickshell-git (COPR, traz o qs)"
  run_cmd dnf -y "${DNFOPT}" swap quickshell quickshell-git \
    || warn "stack: falha ao trocar quickshell por quickshell-git — o shell pode não subir"
fi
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

# perfis de energia: Fedora 44+ traz tuned-ppd (mesma API do power-profiles-daemon);
# instalar os dois causa conflito de provides (ppd-service)
if rpm -q tuned-ppd >/dev/null 2>&1; then
  log "stack: perfis de energia: tuned-ppd (API PPD do tuned)"
elif rpm -q power-profiles-daemon >/dev/null 2>&1; then
  log "stack: perfis de energia: power-profiles-daemon"
else
  run_cmd dnf -y "${DNFOPT}" install power-profiles-daemon \
    || warn "sem gerenciador de perfis de energia (tuned-ppd/PPD indisponíveis)"
fi

# ─── 2. Utilitários leves ───────────────────────────────────────────────────
# dolphin + gvfs/ntfs-exfat: sem eles o erro é "Not authorized to perform
# operation" (udisks2 sem gvfs) ou volume ilegível (NTFS/exFAT de SSDs externos).
# spectacle: capturas/anotações; no Hyprland os atalhos Print usam o
# hyprshot (grim+slurp), instalado no núcleo acima.
# Cofre: a base KDE usa o KWallet (kwalletd + pam-kwallet — destrava no login
# pelo PAM do greetd); não há seahorse/gnome-keyring no stack.
UTILS=(alacritty fastfetch brightnessctl playerctl ntfs-3g exfatprogs dosfstools)
for p in "${UTILS[@]}"; do
  run_cmd dnf -y "${DNFOPT}" install "${p}" || warn "utilitário '${p}' indisponível — ignorado"
done
for p in swaybg wlsunset ddcutil pipewire-alsa; do
  run_cmd dnf -y "${DNFOPT}" install "${p}" || warn "opcional '${p}' indisponível — ignorado"
done

# ─── 2b. Tema dark do KDE (Breeze) + apps garantidos ────────────────────────
# O msbos não entrega tema próprio: os apps usam o "Breeze Dark", o dark padrão
# do KDE (o mesmo que o Plasma usa). Nada de Kvantum/qt6ct/qt5ct — o visual vem
# de:
#   • ~/.config/kdeglobals (ColorScheme=BreezeDark, widgetStyle=Breeze,
#     ícones breeze-dark, cursor breeze_cursors) — preenchido na etapa
#     50-configs via kwriteconfig6 (o System Settings mexe no MESMO arquivo e
#     o msbos só preenche chaves ainda vazias);
#   • plasma-integration: platform theme Qt6 "kde" (QT_QPA_PLATFORMTHEME em
#     /etc/profile.d/msbos-theme.sh) — sem ele os apps Qt ficam sem o Breeze;
#   • breeze-gtk-common: tema GTK Breeze/Breeze-Dark (lido pelo settings.ini);
#   • pam-kwallet: destrava o cofre KWallet no login (o PAM do greetd no
#     Fedora já chama o pam_kwallet5.so);
#   • redhat-menus: fornece /etc/xdg/menus/applications.menu. Sem ele o
#     kbuildsycoca6 gera um cache KSycoca sem NENHUM .desktop, o KIO não
#     resolve handler padrão e o Dolphin abre "Abrir com" vazio (o kde-open
#     trava). A base mínima do Fedora KDE nem sempre o traz;
#   • kio-extras/kio-admin/thumbnailers: protocolos (SFTP, MTP), "abrir como
#     administrador" e miniaturas do Dolphin. Sem eles o dnf os leva na
#     limpeza de órfãos da remoção do shell.
# Todos são exigidos (ou levados) pelo Plasma: por isso são marcados como
# user-installed ANTES da curadoria (2c), para a cascata do dnf não levá-los.
SUPORTE=(
  plasma-integration plasma-breeze breeze-gtk-common pam-kwallet
  kde-cli-tools dconf polkit-kde breeze-icon-theme breeze-cursor-theme
  redhat-menus kio-extras kio-admin kdegraphics-thumbnailers ffmpegthumbs
  kglobalacceld kf6-kwallet
)
# Apps KDE SEMPRE instalados: os que resolvem os MIME padrão de um desktop
# (arquivos, terminal, texto, PDF, imagem, compactado) e as Configurações do
# sistema — sem eles o duplo-clique abre "Abrir com" vazio e o KIO não resolve
# handler. Todo o resto (Spectacle, KCalc, Filelight, Elisa, Dragon…) está no
# catálogo de apps opcionais e só entra se for marcado na instalação.
# plasma-workspace-libs: traz o kcm_users; os módulos (KCMs) são abertos pelo
# kcmshell6 do kf6-kcmutils, NÃO pelo app System Settings — o shell (MacShell)
# tem as configurações dele, e o System Settings do KDE era só um casco de KCMs
# sem o compositor do Plasma. O app, se estiver instalado, fica; o msbos não o
# exige mais (o kinfocenter, se marcado na seleção, o traz como dependência).
KDE_APPS=(dolphin dolphin-plugins konsole kwrite okular gwenview ark
  kf6-kcmutils plasma-workspace-libs)
# Opcionais do grupo "Apps do dia a dia" (id do catálogo -> pacote)
KDE_OPCIONAIS=(
  'spectacle:spectacle'
  'kcalc:kcalc'
  'filelight:filelight'
  'kinfocenter:kinfocenter'
  'sysmonitor:plasma-systemmonitor'
  'partitionmanager:kde-partitionmanager'
  'elisa:elisa-player'
  'dragon:dragon'
  'kwalletgui:kwalletmanager5'
)
KDE_SEL=()
for _item in "${KDE_OPCIONAIS[@]}"; do
  selecao_contem "${_item%%:*}" && KDE_SEL+=("${_item##*:}")
done
if ((${#KDE_SEL[@]} > 0)); then
  log "stack: apps KDE opcionais marcados: ${KDE_SEL[*]}"
  KDE_APPS+=("${KDE_SEL[@]}")
fi
# Instala tudo numa lista só e guarda o que não existir no repo para um resumo
# no fim (o warn individual sumiria no meio de dezenas de pacotes).
FALHAS_KDE=()
for p in "${SUPORTE[@]}" "${KDE_APPS[@]}"; do
  run_cmd dnf -y "${DNFOPT}" install "${p}" \
    || { warn "kde: '${p}' indisponível — ignorado"; FALHAS_KDE+=("${p}"); }
done
if ((${#FALHAS_KDE[@]} > 0)); then
  warn "kde: ${#FALHAS_KDE[@]} pacote(s) não instalado(s): ${FALHAS_KDE[*]}"
fi
# Marca como user-installed (uma única chamada do dnf) os apps garantidos, o
# suporte de tema/KIO e o CORE. Sem isso, um pacote que veio como dependência
# do Plasma (ex.: o Konsole ou o plasma-integration) poderia ser levado na
# cascata da remoção do shell no próximo boot (clean_requirements_on_remove).
# Marcar como user-installed protege da cascata, mas o pacote continua removível
# se o usuário quiser.
KDE_INSTALADOS=()
for p in "${CORE[@]}" "${SUPORTE[@]}" "${KDE_APPS[@]}"; do
  rpm -q "${p}" >/dev/null 2>&1 && KDE_INSTALADOS+=("${p}")
done
if ((${#KDE_INSTALADOS[@]} > 0)); then
  run_cmd dnf -y mark user "${KDE_INSTALADOS[@]}" \
    || warn "kde: falha ao marcar os apps garantidos como user-installed"
fi
# A loja (item "discover" da seleção): marcada, o Discover/notifier e os
# backends plasma-discover* já instalados ficam e são protegidos da cascata —
# o msbos não instala pacotes Discover ausentes. Desmarcada, eles saem e a
# atualização fica só com o dnf (o Welcome sai junto; só a página de novidades
# pós-update era desativada em 50-configs.sh). Respeita --skip-remove.
if selecao_contem discover; then
  KDE_MARK_PKGS=(PackageKit plasma-welcome)
  if ((${#DISCOVER_PKGS[@]} > 0)); then
    KDE_MARK_PKGS+=("${DISCOVER_PKGS[@]}")
  fi
  for p in "${KDE_MARK_PKGS[@]}"; do
    if rpm -q "${p}" >/dev/null 2>&1; then
      run_cmd dnf -y mark user "${p}" \
        || warn "stack: falha ao marcar '${p}' como user-installed"
    fi
  done
elif [[ ${SKIP_REMOVE:-0} == 1 ]]; then
  log "stack: Discover/PackageKit: remoção desativada (--skip-remove)"
elif ((${#DISCOVER_PKGS[@]} > 0)) || rpm -q PackageKit >/dev/null 2>&1; then
  log "curadoria: removendo Discover/PackageKit (atualizações ficam com o dnf)"
  run_cmd dnf -y "${DNFOPT}" remove "${DISCOVER_PKGS[@]}" PackageKit plasma-welcome \
    || warn "discover: falha na remoção"
fi
# Baloo (indexador do Dolphin): come RAM/CPU — desligado de propósito.
if command -v balooctl6 >/dev/null 2>&1; then
  run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" balooctl6 disable \
    || warn "baloo: falha ao desligar o indexador"
fi

# ─── 2c. Curadoria: apps KDE e LibreOffice que o msbos não usa ───────────────
# A base KDE já traz os apps padrão; o msbos remove só o que não se usa num
# desktop de dev: jogos, a suíte PIM/e-mail (substituível por webmail), o
# pacote de ajuda/acessibilidade e o LibreOffice (a suíte de escritório do
# msbos é o ONLYOFFICE, instalado na seção 7). Discover, notifier e backends
# permanecem disponíveis; notificações/atualizações via Discover continuam, e
# atualizações também podem ser feitas manualmente via DNF. Remoção ao vivo é
# segura — são apps, sem scriptlet que derruba a sessão (o SHELL do Plasma sai no
# próximo boot, agendado na seção 8: esse sim derrubaria a sessão). A marcação
# user-installed da 2b roda antes para a cascata não levar tema/KIO/apps.
if [[ ${SKIP_REMOVE:-0} == 1 ]]; then
  log "stack: curadoria: remoções desativadas (--skip-remove)"
else
  KDE_REMOVE=(
    kmahjongg kmines kpat                            # jogos
    kmail kontact korganizer kaddressbook akregator  # PIM/e-mail (cascata kdepim-*)
    neochat                                          # cliente Matrix
    kmouth kcharselect khelpcenter                   # fala/char picker/ajuda
  )
  for p in "${KDE_REMOVE[@]}"; do
    if rpm -q "${p}" >/dev/null 2>&1; then
      run_cmd dnf -y "${DNFOPT}" remove "${p}" || warn "manter '${p}': falha na remoção"
    fi
  done
  # LibreOffice inteiro (writer/calc/impress... + langpacks): o glob leva junto
  # as dependências exclusivas dele (ex.: java headless) pela cascata padrão do
  # dnf. Idempotente: só age se a suíte estiver instalada.
  if rpm -q libreoffice-core >/dev/null 2>&1; then
    log "curadoria: removendo o LibreOffice (escritório do msbos = ONLYOFFICE)"
    run_cmd dnf -y "${DNFOPT}" remove 'libreoffice*' || warn "libreoffice: falha na remoção"
  fi
fi

# ─── 3. Terminal: zsh com autocomplete + fonte ──────────────────────────────
TERM_PKGS=(zsh zsh-autosuggestions zsh-syntax-highlighting fzf bash-completion jetbrains-mono-fonts)
for p in "${TERM_PKGS[@]}"; do
  run_cmd dnf -y "${DNFOPT}" install "${p}" || warn "terminal: '${p}' indisponível — ignorado"
done

# ─── 4. Contêineres: lazydocker (TUI) + compat docker/podman ────────────────
# Item "containers" da seleção. Idempotente: se o binário já existe, não faz nada.
if ! selecao_contem containers; then
  log "stack: contêineres fora da seleção — lazydocker/podman-docker ignorados"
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
  run_cmd dnf -y "${DNFOPT}" install podman-docker \
    || warn "contêineres: 'podman-docker' indisponível — ignorado"
fi

# ─── 5. Bluetooth (só se houver adaptador) ──────────────────────────────────
if [[ -n "$(ls /sys/class/bluetooth 2>/dev/null)" ]]; then
  run_cmd dnf -y "${DNFOPT}" install bluez || warn "bluez: falha na instalação"
else
  log "stack: sem adaptador Bluetooth — bluez não será instalado"
fi

# ─── 6. Greeter: gráfico (gtkgreet + cage), com tuigreet de reserva ─────────
# O msbos não usa mais o repo Terra: o único pacote que vinha de lá era o
# de terceiro. O greeter é o gtkgreet (com cage) ou o tuigreet, apontado
# para o Hyprland na etapa 50-configs.
log "stack: greeter: gtkgreet + cage (gráfico) e tuigreet (reserva), repo do Fedora"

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

# ─── 8. Shell do Plasma (remoção AGENDADA para o próximo boot) ──────────────
# NUNCA removemos o desktop em uso: o %preun do plasmalogin/plasma-* mexe nos
# serviços systemd (remove-system-units para/desabilita o plasmalogin), o que
# derruba a sessão gráfica atual — matando o instalador no meio da transação
# dnf (o mesmo valia para o gdm). A remoção é agendada via systemd para rodar
# no próximo boot, ANTES do login (msbos-remove-plasma.service).
# Sai só o SHELL do Plasma (desktop/workspace/login manager + wizard de
# primeiro login). Os apps KDE ficam (Discover/PackageKit só com o item
# "discover" marcado).
# 50-configs desativa só a página de novidades pós-update do Welcome.
if [[ ${SKIP_REMOVE:-0} == 1 ]]; then
  log "stack: remoções desativadas (--skip-remove)"
  REMOVE_PKGS=()
  for heavy in plasma-desktop plasma-workspace plasma-login-manager plasma-setup; do
    if rpm -q "${heavy}" >/dev/null 2>&1; then
      REMOVE_PKGS+=("${heavy}")
    fi
  done
  # Pacotes que a remoção NUNCA pode levar na cascata
  # (clean_requirements_on_remove). Manter em sincronia com KEEP_PKGS + APP_PKGS
  # de assets/libexec/msbos-remove-plasma. A remoção real usa --no-autoremove
  # para manter as dependências, como plasma-workspace-libs (kcm_users).
  KDE_KEEP=(
    NetworkManager tuned tuned-ppd
    PackageKit plasma-welcome
    dolphin konsole kwrite okular gwenview ark kcalc spectacle
    dragon elisa-player plasma-systemmonitor kinfocenter filelight
    plasma-integration plasma-breeze plasma-workspace-libs kf6-kcmutils polkit-kde
    xdg-desktop-portal-kde pam-kwallet kde-gtk-config kde-cli-tools dconf
    breeze-icon-theme breeze-cursor-theme redhat-menus
    kio-extras kio-admin kdegraphics-thumbnailers ffmpegthumbs kglobalacceld
    kf6-kwallet
  )
  if ((${#DISCOVER_PKGS[@]} > 0)); then
    KDE_KEEP+=("${DISCOVER_PKGS[@]}")
  fi
  # preflight_remocao — simula a transação e aborta se um pacote mantido
  # aparecer no plano de remoção. O formato da tabela do dnf não é uma API:
  # o grep exige o nome seguido de espaço (a coluna do nome), o que evita
  # casar 'dolphin' com 'dolphin-plugins'. Erra para o lado seguro (abortar).
  # O plasma-desktop é protegido por /etc/dnf/protected.d/*.conf na base KDE:
  # sem afastar o arquivo, o dnf aborta a simulação com "protected packages" e
  # nunca imprime o plano (falso negativo). O subshell restaura sempre, mesmo
  # em erro ou Ctrl+C.
  preflight_remocao() {
    local sim='' p conflitos=() pf_rc=0
    sim="$(
      moved=()
      cleanup_prot() {
        local f
        for f in "${moved[@]}"; do
          [[ -e ${f}.msbos-off ]] && mv -f "${f}.msbos-off" "${f}"
        done
      }
      trap 'exit 130' INT TERM
      trap cleanup_prot EXIT
      # limpa sobra de uma execução interrompida (SIGKILL) antes de mover de novo
      for f in /etc/dnf/protected.d/plasma-desktop.conf /etc/dnf/protected.d/fedora-workstation.conf; do
        [[ -e ${f}.msbos-off ]] && mv -f "${f}.msbos-off" "${f}"
      done
      for f in /etc/dnf/protected.d/plasma-desktop.conf /etc/dnf/protected.d/fedora-workstation.conf; do
        [[ -e ${f} ]] || continue
        mv -f "${f}" "${f}.msbos-off" && moved+=("${f}") \
          || warn "preflight: não consegui afastar ${f} — a simulação pode falhar"
      done
      LC_ALL=C dnf remove --no-autoremove --assumeno "${REMOVE_PKGS[@]}" 2>&1
    )" || pf_rc=$?
    if ((pf_rc == 130)); then
      err "preflight interrompido (Ctrl+C) — instalação abortada"
      exit 130
    fi
    if ! grep -q '^Removing' <<<"${sim}"; then
      warn "preflight: não consegui simular a remoção — remoção NÃO agendada"
      return 1
    fi
    for p in "${KDE_KEEP[@]}"; do
      rpm -q "${p}" >/dev/null 2>&1 || continue
      grep -Eq "(^|[[:space:]])${p}[[:space:]]" <<<"${sim}" && conflitos+=("${p}")
    done
    if ((${#conflitos[@]} > 0)); then
      warn "a remoção do Plasma levaria junto: ${conflitos[*]}"
      return 1
    fi
    return 0
  }
  if ((${#REMOVE_PKGS[@]} > 0)); then
    if [[ ${DRY_RUN} == 1 ]]; then
      log "dry-run: simularia a remoção (${REMOVE_PKGS[*]}) e verificaria se algum pacote mantido sairia junto"
    elif ! preflight_remocao; then
      warn "remoção do shell do Plasma NÃO agendada — corrija os conflitos e rode a etapa de novo"
    elif exige_ok "agendar a remoção do shell do Plasma (${REMOVE_PKGS[*]}) para o próximo boot?"; then
      install_file "libexec/msbos-remove-plasma" "/usr/local/libexec/msbos-remove-plasma"
      run_cmd chmod 755 /usr/local/libexec/msbos-remove-plasma
      install_file "msbos-remove-plasma.service" "/etc/systemd/system/msbos-remove-plasma.service"
      run_cmd systemctl enable msbos-remove-plasma.service >/dev/null 2>&1 || true
      ok "shell do Plasma será removido no PRÓXIMO BOOT (antes do login, sem sessão em uso)"
    else
      warn "shell do Plasma mantido — será apenas mascarado em 30-services.sh"
    fi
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

# Reconstrói o cache KSycoca do usuário (já com os .desktop de todos os apps
# desta etapa). Numa instalação existente o cache gerado antes, sem
# applications.menu, continuaria vazio: o Dolphin seguiria com o "Abrir com"
# vazio e o kde-open travado até algo reindexar. Sem sessão gráfica o
# kbuildsycoca6 roda normalmente (só precisa do HOME do usuário).
if command -v kbuildsycoca6 >/dev/null 2>&1; then
  run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" kbuildsycoca6 --noincremental \
    || warn "kde: falha ao reconstruir o cache KSycoca (o Dolphin pode não abrir arquivos)"
fi

run_cmd dnf clean all || true
ok "stack instalado"
