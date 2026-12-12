#!/usr/bin/env bash
# 50-configs.sh — configurações finais:
#   • niri (config.kdl do usuário + fallback do sistema)
#   • Noctalia (esqueleto de config do usuário)
#   • tema dark dos apps: dark padrão do GNOME (libadwaita) via dconf/GTK
#   • greetd + PAM (greeter Noctalia se disponível)
#   • papel de parede padrão + helpers msbos-wallpaper e msbos-doctor
#   • autostart do primeiro login que sincroniza a aparência com o greeter
#   • Brave como navegador padrão do usuário

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"

# Esta etapa grava em /etc, /usr/share, /var e no home do usuário. Sem root, o
# set -e aborta no primeiro install de sistema (ex.: Plymouth) DEPOIS de já ter
# alterado arquivos do usuário — deixando a configuração pela metade e sem o
# sync do greeter. Melhor falhar aqui, antes de qualquer escrita.
if [[ ${DRY_RUN} != 1 && ${EUID} -ne 0 ]]; then
  err "50-configs.sh precisa de root para escrever em /etc, /usr/share e /var"
  err "rode: sudo ./install.sh   (tudo)   ou   sudo bash scripts/50-configs.sh"
  err "simulação sem root: DRY_RUN=1 bash scripts/50-configs.sh"
  exit 1
fi

require_fedora

TU="$(resolve_target_user)" || exit 1
TU_HOME="$(user_home "${TU}")"
[[ -d ${TU_HOME} ]] || { err "home de ${TU} não encontrado (${TU_HOME})"; exit 1; }
# Ambiente dos comandos rodados como o usuário-alvo: sem XDG_RUNTIME_DIR o
# dconf/dbus do usuário tentam usar /run/user/0 quando o install roda com sudo.
TU_UID="$(id -u "${TU}")"
TU_ENV=("HOME=${TU_HOME}")
if [[ -d /run/user/${TU_UID} ]]; then
  TU_ENV+=("XDG_RUNTIME_DIR=/run/user/${TU_UID}")
else
  warn "config: /run/user/${TU_UID} ausente — dconf/dbus do usuário podem reclamar"
fi
log "config: configurando para o usuário: ${TU} (${TU_HOME})"
prepara_home "${TU}"

# ─── 1. niri ────────────────────────────────────────────────────────────────
# Config do USUÁRIO: só instala se não existir (install_file_once) — o niri
# substitui TODOS os binds default quando o config define qualquer bind, então
# esse arquivo é o "default set" completo do msbos; sobrescrevê-lo depois comeria
# a personalização de quem mexeu nos atalhos.
install_file_once "niri/config.kdl" "${TU_HOME}/.config/niri/config.kdl"
# Fallback de sistema: o msbos é dono dele, pode ser sempre atualizado.
install_file "niri/config.kdl" "/etc/niri/config.kdl"

# ─── 1a. Portal do niri: seletor de arquivos no GTK ─────────────────────────
# O niri usa default=gnome;gtk: o backend GNOME faz ScreenCast e FileChooser
# (via Nautilus, do stack); o GTK é o fallback.
install_file "xdg-desktop-portal/niri-portals.conf" \
  "${TU_HOME}/.config/xdg-desktop-portal/niri-portals.conf"

# ─── 2. Noctalia (esqueleto; padrões da instalação já funcionam) ────────────
install_file_once "noctalia/config.toml" "${TU_HOME}/.config/noctalia/config.toml"
# Auto-Sync do Greeter em arquivo separado: o Noctalia lê todos os .toml de
# ~/.config/noctalia/, então o msbos pode atualizar esta política sem
# tocar no config.toml personalizado do usuário.
install_file "noctalia/90-greeter-sync.toml" "${TU_HOME}/.config/noctalia/90-greeter-sync.toml"
# Ícone da Central de Controle na barra: aponta para a logo instalada no home
# pelo bloco 2d (render_file troca __TU_HOME__ pelo home do usuário-alvo).
render_file "noctalia/91-widget-control-center.toml" \
  "${TU_HOME}/.config/noctalia/91-widget-control-center.toml" \
  "__TU_HOME__" "${TU_HOME}"

# O msbos não embarca paleta: o tema usa a builtin do Noctalia e uma paleta
# escolhida na GUI fica no settings.toml (camada que vence o config.toml). Por
# isso esta etapa não copia mais nada para ~/.config/noctalia/palettes/.

# ─── 2b. Noctalia: defaults do msbos (settings + plugins) ────────────────────
# A config real do Noctalia v5 vive em ~/.local/state/noctalia/ (settings.toml
# + plugins/). Instalamos os defaults do repo SOMENTE se ainda não existirem —
# uma personalização existente nunca é sobrescrita.
NOCT_STATE="${TU_HOME}/.local/state/noctalia"
# O settings.toml embarcado declara config_version 16 — o maior schema que o
# noctalia 5.4.1 do F44 aceita (o 5.6.0 do F45 migra para 20 no boot). Um
# arquivo que peça schema acima do que o noctalia INSTALADO suporta é recusado
# inteiro no boot ("version 20 is newer than supported version 16") e o shell
# cai nos defaults: nesse caso (e no layout de barra antigo, abaixo) reinstalamos,
# com backup .msbos-bak.
NOCT_SCHEMA=16
NOCT_VER="$(rpm -q --qf '%{VERSION}' noctalia 2>/dev/null || true)"
if [[ -z ${NOCT_VER} ]] ||
  [[ "$(printf '%s\n5.6.0\n' "${NOCT_VER}" | sort -V | head -n1)" == 5.6.0 ]]; then
  NOCT_SCHEMA=20   # 5.6.0+ (ou noctalia ausente: não mexer no arquivo existente)
fi
if [[ -f ${NOCT_STATE}/settings.toml ]]; then
  NOCT_ATUAL="$(sed -n 's/^config_version *= *//p' "${NOCT_STATE}/settings.toml" | head -n1)"
  # A tabela `[[bar.default.capsule_group]]` marca o layout de barra anterior à
  # taskbar (fica sem taskbar e sem a cápsula do system-monitor). A marca é a
  # CHAVE, ancorada no início da linha: o asset cita o nome num comentário, e um
  # grep pela palavra solta reinstalava o arquivo em toda execução, apagando a
  # personalização da GUI. tests/noctalia-settings-guard.sh lê esta variável.
  NOCT_MARCA_ANTIGA='^[[:space:]]*\[+bar\.default\.capsule_group'
  if { [[ ${NOCT_ATUAL} =~ ^[0-9]+$ ]] && ((NOCT_ATUAL > NOCT_SCHEMA)); } ||
    { [[ -n ${NOCT_VER} ]] && grep -qE "${NOCT_MARCA_ANTIGA}" "${NOCT_STATE}/settings.toml"; }; then
    warn "noctalia: settings.toml com layout/schema antigo (config_version ${NOCT_ATUAL:-?}, schema suportado ${NOCT_SCHEMA} pelo noctalia ${NOCT_VER:-?}) — reinstalando, backup em .msbos-bak"
    install_file "noctalia/settings.toml" "${NOCT_STATE}/settings.toml"
  else
    log "noctalia: settings.toml já existe — mantendo a personalização atual"
  fi
else
  install_file "noctalia/settings.toml" "${NOCT_STATE}/settings.toml"
fi
if [[ ${DRY_RUN} == 1 ]]; then
  log "dry-run: copiaria assets/noctalia/plugins/* → ${NOCT_STATE}/plugins/ (somente os ausentes)"
  log "dry-run: copiaria assets/noctalia/plugins-local/* → ${TU_HOME}/.local/share/noctalia/plugins/ (somente os ausentes)"
else
  # copia_plugin <dir_do_plugin_no_repo> <dir_de_destino> — copia arquivo por
  # arquivo via install_file (nunca cp direto): garante modo, dono e contexto
  # SELinux corretos no destino, além do backup .msbos-bak. Se o destino já
  # existe, o plugin é mantido como está.
  copia_plugin() {
    local src_dir="$1" dst_dir="$2" rel f sub
    rel="${src_dir#"${MSBOS_ROOT}"/assets/}"
    if [[ -d ${dst_dir} ]]; then
      log "noctalia: plugin '${rel}' já instalado — mantido"
      return 0
    fi
    while IFS= read -r -d '' f; do
      sub="${f#"${src_dir}"/}"
      install_file "${rel}/${sub}" "${dst_dir}/${sub}" \
        || warn "noctalia: falha ao copiar ${rel}/${sub}"
    done < <(find "${src_dir}" -type f -print0 | sort -z)
    log "noctalia: plugin '${rel}' instalado"
  }

  for plug in "${MSBOS_ROOT}"/assets/noctalia/plugins/*/*/*; do
    [[ -d ${plug} ]] || continue
    rel="${plug#"${MSBOS_ROOT}"/assets/noctalia/plugins/}"
    copia_plugin "${plug}" "${NOCT_STATE}/plugins/${rel}"
  done
  # plugins locais (documentado: ~/.local/share/noctalia/plugins/<plugin>/ é
  # descoberto como "local source" — funciona sem rede e sem registro)
  for plug in "${MSBOS_ROOT}"/assets/noctalia/plugins-local/*; do
    [[ -d ${plug} ]] || continue
    name="$(basename "${plug}")"
    copia_plugin "${plug}" "${TU_HOME}/.local/share/noctalia/plugins/${name}"
  done
fi

# Plugins de chat/agente saíram do msbos: o widget 'agent-usage' não é mais
# instalado nem habilitado. Um diretório já instalado continua sendo descoberto
# pelo Noctalia, então ele é ARQUIVADO fora de plugins/ (reversível: basta mover
# de volta) e os ids saem do settings.toml, com backup.
NOCT_SETTINGS="${NOCT_STATE}/settings.toml"
for antigo in agent-usage opencode-go; do
  legacy_plugin="${TU_HOME}/.local/share/noctalia/plugins/${antigo}"
  [[ -d ${legacy_plugin} ]] || continue
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: arquivaria o plugin '${antigo}' (plugin de agente removido do msbos)"
  else
    run_cmd mkdir -p "${TU_HOME}/.local/share/noctalia/plugin-archives"
    run_cmd mv "${legacy_plugin}" \
      "${TU_HOME}/.local/share/noctalia/plugin-archives/${antigo}-$(date +%Y%m%d%H%M%S)"
    log "noctalia: plugin '${antigo}' arquivado (removido do msbos)"
  fi
done
# O id aparece como widget da barra (linha própria) e na lista `enabled`; as duas
# expressões cobrem os dois casos e deixam o resto da personalização intacto.
if [[ -f ${NOCT_SETTINGS} ]] && grep -qE 'msbos/(agent-usage|opencode-go)' "${NOCT_SETTINGS}"; then
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: removeria os ids 'msbos/agent-usage' do settings.toml"
  else
    run_cmd cp -a "${NOCT_SETTINGS}" "${NOCT_SETTINGS}.msbos-bak"
    run_cmd runuser -u "${TU}" -- sed -i \
      -e '/"msbos\/\(agent-usage\|opencode-go\)[^"]*",*$/d' \
      -e 's/"msbos\/\(agent-usage\|opencode-go\)[^"]*", \{0,1\}//g' \
      "${NOCT_SETTINGS}"
    log "noctalia: settings.toml limpo (backup em ${NOCT_SETTINGS}.msbos-bak)"
  fi
fi

# ─── 2c. Tema dark dos apps (GNOME/libadwaita) ──────────────────────────────
# Os apps são GTK/libadwaita: não há tema próprio do msbos, e libadwaita ignora
# tema de usuário por design. O que vale é o `color-scheme=prefer-dark`, que o
# portal org.freedesktop.appearance e os próprios apps leem. Três camadas dizem
# a mesma coisa:
#   • /etc/dconf/db/local.d/00-msbos-dark: padrão de SISTEMA (dconf update),
#     aplicado a qualquer usuário;
#   • ~/.config/gtk-3.0|4.0/settings.ini: fallback lido direto pelo GTK, sem
#     D-Bus (cobre diálogos no primeiro login);
#   • gsettings como TU: atualiza o banco dconf EXISTENTE do usuário (o padrão
#     de sistema sozinho não muda um user db já criado em claro).
# O cursor continua sendo o breeze_cursors (vale em GTK, Qt e Electron).
install_file "gtk-3.0/settings.ini" "${TU_HOME}/.config/gtk-3.0/settings.ini"
install_file "gtk-4.0/settings.ini" "${TU_HOME}/.config/gtk-4.0/settings.ini"
install_file "dconf/db/local.d/00-msbos-dark" "/etc/dconf/db/local.d/00-msbos-dark"
run_cmd dconf update || warn "dconf update falhou — padrão de sistema pode não aplicar"
if [[ ${DRY_RUN} == 1 ]]; then
  log "dry-run: definiria color-scheme=prefer-dark, cursor=breeze_cursors e fonte Noto Sans 10 para ${TU}"
else
  # dbus-run-session permite rodar o gsettings sem sessão gráfica ativa; o
  # dconf persiste em ~/.config/dconf/user, então vale no próximo login.
  GSET_BASE=(runuser -u "${TU}" -- env "${TU_ENV[@]}")
  if command -v dbus-run-session >/dev/null 2>&1; then
    GSET_BASE+=(dbus-run-session --)
  fi
  gset() {
    local chave="$1" valor="$2"
    local atual
    atual="$("${GSET_BASE[@]}" gsettings get org.gnome.desktop.interface "${chave}" 2>/dev/null || true)"
    [[ ${atual} == "${valor}" ]] \
      || run_cmd "${GSET_BASE[@]}" gsettings set org.gnome.desktop.interface "${chave}" "${valor}" \
      || warn "tema: falha ao definir ${chave}=${valor} para ${TU}"
  }
  gset color-scheme "'prefer-dark'"
  gset cursor-theme "'breeze_cursors'"
  gset cursor-size "24"
  gset font-name "'Noto Sans 10'"
fi

# ─── 2d. Plymouth — tema de boot do msbos ───────────────────────────────
# O splash do boot é do Plymouth (não do GRUB nem do greeter). O Fedora usa o
# tema bgrt, que mostra o watermark do Fedora quando a máquina não tem logo
# BGRT no firmware. O tema msbos reaproveita a animação do pacote
# plymouth-theme-spinner e troca o watermark pelo wordmark do projeto, com o
# fundo mSurface (#0B0B0D). O -R regenera o initramfs: sem ele o tema não
# entra no boot (e um rebuild é necessário sempre que os assets mudarem).
PLY_SRC="/usr/share/plymouth/themes/spinner"
PLY_DST="/usr/share/plymouth/themes/msbos"
if [[ -d ${PLY_SRC} || ${DRY_RUN} == 1 ]]; then
  # Uma execução interrompida da versão antiga podia deixar PLY_DST como
  # ARQUIVO (install -D com destino terminando em / falhava); remove para
  # recriar o diretório. Só remove se não for diretório.
  if [[ -e ${PLY_DST} && ! -d ${PLY_DST} ]]; then
    run_cmd rm -f "${PLY_DST}"
    log "plymouth: removendo arquivo inválido em ${PLY_DST}"
  fi
  run_cmd install -d -m 755 "${PLY_DST}"
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: copiaria ${PLY_SRC}/*.png (exceto watermark.png) → ${PLY_DST}/"
  else
    # cópia system→system: -t exige o diretório criado acima; o install
    # mantém modo/contexto e o watermark do Fedora fica de fora.
    run_cmd find "${PLY_SRC}" -maxdepth 1 -type f -name '*.png' ! -name watermark.png \
      -exec install -m 644 -t "${PLY_DST}" {} +
  fi
  install_file "plymouth/msbos/msbos.plymouth" "${PLY_DST}/msbos.plymouth"
  install_file "plymouth/msbos/watermark.png" "${PLY_DST}/watermark.png"
  if command -v plymouth-set-default-theme >/dev/null 2>&1; then
    if run_cmd plymouth-set-default-theme -R msbos; then
      ok "plymouth: tema de boot msbos aplicado (initramfs regenerado)"
    else
      warn "plymouth: falha ao aplicar o tema de boot msbos"
    fi
  else
    warn "plymouth: plymouth-set-default-theme ausente — tema de boot não aplicado"
  fi
else
  warn "plymouth: tema spinner ausente — instale plymouth-theme-spinner para o tema de boot"
fi

# Logo do sistema (mesma marca do watermark do boot): ícone hicolor + pixmap.
install_file "branding/msbos-logo.png" "/usr/share/icons/hicolor/512x512/apps/msbos.png"
install_file "branding/msbos-logo.png" "/usr/share/pixmaps/msbos-logo.png"
# A mesma marca como ícone do widget control-center da barra do Noctalia
# (config renderizado em ~/.config/noctalia/91-widget-control-center.toml).
install_file "branding/msbos-logo.png" "${TU_HOME}/.local/share/msbos/msbos-logo.png"
# Avatar padrão do usuário: o AccountsService lê ~/.face (IconFile) e o
# Control Center do Noctalia usa esse mesmo caminho. install_file_once: um
# avatar escolhido pelo usuário nunca é sobrescrito por uma reexecução.
install_file_once "branding/msbos-mascot.png" "${TU_HOME}/.face"
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  run_cmd gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor \
    || warn "ícones: falha ao atualizar o cache do hicolor"
fi

# ─── 2d-bis. Identidade do sistema: /etc/os-release ────────────────────────
# Trocam o nome da distro o hostnamectl, o "Sobre o sistema" do KDE, o
# fastfetch e os relatórios de bug — todos leem /etc/os-release ANTES de
# /usr/lib/os-release. No Fedora, /etc/os-release é só um symlink para
# /usr/lib/os-release, então NÃO existe drop-in oficial (o systemd 262 desta
# base não suporta /etc/os-release.d — conferido em os-release(5)).
#
# A troca é feita gerando um arquivo REAL em /etc/os-release a partir da base
# do Fedora e mexendo SÓ nos nomes visíveis (NAME/PRETTY_NAME). ID, ID_LIKE,
# VERSION_ID, CPE_NAME e REDHAT_* ficam intactos de propósito: o dnf, os
# repositórios, o require_fedora das etapas e o Bugzilla dependem deles.
#
# Limite conhecido: /etc/os-release não é %config do pacote, então um upgrade
# do fedora-release pode restaurar o symlink e trazer "Fedora Linux" de volta.
# É inofensivo — basta rodar esta etapa de novo (o msbos-doctor avisa quando
# os dois arquivos divergem). Reversão manual: rm /etc/os-release &&
# ln -s ../usr/lib/os-release /etc/os-release
OSR_BASE='/usr/lib/os-release'
if [[ -r ${OSR_BASE} ]]; then
  osr_ver="$(sed -n 's/^VERSION_ID="\{0,1\}\([0-9]*\)"\{0,1\}$/\1/p' "${OSR_BASE}" | head -n1)"
  osr_pretty="msbos"
  [[ -n ${osr_ver} ]] && osr_pretty="msbos (base Fedora Linux ${osr_ver})"
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: geraria /etc/os-release com NAME/PRETTY_NAME do msbos ('${osr_pretty}')"
  else
    osr_tmp="$(mktemp)"
    if sed -e 's/^NAME=.*/NAME="msbos"/' \
           -e "s|^PRETTY_NAME=.*|PRETTY_NAME=\"${osr_pretty}\"|" \
           "${OSR_BASE}" > "${osr_tmp}"; then
      # backup do conteúdo original UMA vez (-L segue o symlink: guardamos o texto)
      if [[ ! -f /etc/os-release.msbos-bak ]]; then
        run_cmd cp -L /etc/os-release /etc/os-release.msbos-bak 2>/dev/null || true
      fi
      if cmp -s "${osr_tmp}" /etc/os-release; then
        log "os-release: identidade do msbos já aplicada — mantida"
      elif run_cmd install -m 0644 "${osr_tmp}" /etc/os-release; then
        ok "os-release: sistema identificado como '${osr_pretty}'"
      else
        warn "os-release: não consegui reescrever /etc/os-release"
      fi
    else
      warn "os-release: falha ao gerar o arquivo a partir de ${OSR_BASE}"
    fi
    rm -f "${osr_tmp}"
  fi
fi

# ─── 2e. Secret Service no niri ─────────────────────────────────────────────
# Apps Electron/Tauri (Delta, VS Code etc.) leem credenciais via libsecret, que
# procura o nome org.freedesktop.secrets no barramento de sessão. O cofre do
# msbos é o gnome-keyring: o pacote já publica o .service em
# /usr/share/dbus-1/services, então qualquer app ativa o daemon sob demanda —
# não há nada para instalar aqui (o antigo .service do ksecretd saiu junto com
# o KWallet). O niri-portals.conf roteia a interface Secret para ele.
# Instalação antiga (msbos-KDE): o .service do USUÁRIO aponta para o ksecretd e
# vence o do pacote — os apps seguem no KWallet. Não apagamos: os segredos
# estão no KWallet, e removê-lo deixaria os apps sem as credenciais salvas.
SECRET_USR="${TU_HOME}/.local/share/dbus-1/services/org.freedesktop.secrets.service"
if grep -qs 'ksecretd' "${SECRET_USR}"; then
  warn "secret service: ${SECRET_USR} ainda aponta para o KWallet (ksecretd)"
  warn "  para usar o gnome-keyring: migre os segredos e apague esse arquivo (vale no próximo login)"
elif command -v gnome-keyring-daemon >/dev/null 2>&1 || [[ ${DRY_RUN} == 1 ]]; then
  ok "secret service: gnome-keyring ativável sob demanda (org.freedesktop.secrets)"
else
  warn "secret service: gnome-keyring ausente — instale o pacote (CORE do 20-stack)"
fi

# ─── 3. Papel de parede + helpers ───────────────────────────────────────────
install_file "bin/msbos-wallpaper" "/usr/local/bin/msbos-wallpaper"
run_cmd chmod 755 /usr/local/bin/msbos-wallpaper
# Alterna o niri entre tiling rolável e "desktop comum" (tudo flutuante).
# É chamado pelo atalho Mod+Shift+D; o estado vive em ~/.config/niri/float-all.kdl
# e o include desse fragmento é criado pelo próprio helper na primeira execução.
install_file "bin/msbos-niri-float" "/usr/local/bin/msbos-niri-float"
run_cmd chmod 755 /usr/local/bin/msbos-niri-float
# Atalhos do usuário do niri: grava ~/.config/niri/atalhos.kdl e inclui o
# fragmento no config.kdl na primeira execução.
install_file "bin/msbos-atalhos" "/usr/local/bin/msbos-atalhos"
run_cmd chmod 755 /usr/local/bin/msbos-atalhos
# Diagnóstico somente-leitura do sistema instalado (não altera nada).
install_file "bin/msbos-doctor" "/usr/local/bin/msbos-doctor"
run_cmd chmod 755 /usr/local/bin/msbos-doctor
for w in "${MSBOS_ROOT}"/assets/wallpapers/*; do
  [[ -f ${w} ]] || continue
  install_file "wallpapers/$(basename "${w}")" "/usr/share/msbos-walls/$(basename "${w}")"
done

# ─── 4. greetd — escolhe o greeter disponível ───────────────────────────────
GREETER_BIN=""
if [[ ${NO_GREETER} != 1 ]]; then
  GREETER_BIN="$(command -v noctalia-greeter-session 2>/dev/null || true)"
fi
if [[ -z ${GREETER_BIN} && ${DRY_RUN} == 1 && ${NO_GREETER} != 1 ]]; then
  GREETER_BIN="/usr/bin/noctalia-greeter-session"   # esperado após a instalação
fi
if [[ -n ${GREETER_BIN} ]]; then
  # Mascote na tela de login: o Noctalia Greeter desenha o logo de
  # <assets>/noctalia.svg e não expõe uma chave de configuração para trocá-lo.
  # Criamos um bundle próprio com o nosso SVG e os ícones/fontes do pacote
  # (symlink, para acompanhar atualizações) e apontamos o greeter para ele via
  # NOCTALIA_GREETER_ASSETS_DIR. O pacote original fica intacto e um upgrade
  # do noctalia-greeter não desfaz a marca.
  GREETER_SRC_ASSETS="/usr/share/noctalia-greeter/assets"
  GREETER_ASSETS="/usr/share/msbos/greeter-assets"
  if [[ -d ${GREETER_SRC_ASSETS}/fonts || ${DRY_RUN} == 1 ]]; then
    run_cmd install -d -m 755 "${GREETER_ASSETS}"
    if [[ -L ${GREETER_ASSETS}/fonts || ! -e ${GREETER_ASSETS}/fonts ]]; then
      run_cmd ln -sfn "${GREETER_SRC_ASSETS}/fonts" "${GREETER_ASSETS}/fonts"
    else
      warn "greeter: ${GREETER_ASSETS}/fonts existe e não é symlink — mantendo"
    fi
    install_file "branding/msbos-mascot.svg" "${GREETER_ASSETS}/noctalia.svg"
    # O greeter só aceita o bundle se achar as fontes de ícones e o SVG; se
    # algo faltar, mantém o comando original (logo padrão) em vez de apontar
    # para um bundle inválido.
    if [[ ${DRY_RUN} == 1 ]] ||
      [[ -f ${GREETER_ASSETS}/fonts/tabler.ttf && -f ${GREETER_ASSETS}/fonts/tabler.json &&
        -f ${GREETER_ASSETS}/noctalia.svg ]]; then
      GREETER_CMD="/usr/bin/env NOCTALIA_GREETER_ASSETS_DIR=${GREETER_ASSETS} ${GREETER_BIN} -- --session niri"
      ok "greeter: Noctalia (${GREETER_BIN}) com o mascote do msbos"
    else
      warn "greeter: bundle de assets incompleto — mantendo o logo padrão"
      GREETER_CMD="${GREETER_BIN} -- --session niri"
    fi
  else
    warn "greeter: assets do noctalia-greeter ausentes — mantendo o logo padrão"
    GREETER_CMD="${GREETER_BIN} -- --session niri"
    ok "greeter: Noctalia (${GREETER_BIN})"
  fi
else
  GREETER_CMD="agreety --cmd niri-session"
  log "greeter: agreety do greetd, em texto (noctalia-greeter não instalado)"
fi
render_file "greetd/config.toml" "/etc/greetd/config.toml" "__GREETER_CMD__" "${GREETER_CMD}"

# PAM do greetd: o pacote do Fedora já traz o arquivo correto (com pam_selinux —
# sem ele o SELinux em enforcing bloqueia o systemctl --user da sessão e o niri
# volta para a tela de login). NÃO sobrescrevemos; apenas restauramos se
# detectarmos uma versão antiga do msbos sem pam_selinux ou sem a fiação do
# gnome-keyring (um override antigo em /etc/pam.d pode ter a primeira e não a
# segunda — aí o cofre pede a senha a cada sessão).
#
# Desde o Fedora 45 o pacote instala esta config em /usr/lib/pam.d (vendordir)
# e deixou de criar /etc/pam.d/greetd. Um arquivo em /etc/pam.d VENCE o do
# pacote (pam.conf(5): "Files in /etc/pam.d override files with the same name
# in other directories"), então instalar o asset ali passaria a sobrepor — com
# conteúdo defasado — a config do pacote. Se o pacote já provê a config (em
# qualquer dos dois diretórios), não tocamos em nada.
PAM_PKG=''
for _pam in /etc/pam.d/greetd /usr/lib/pam.d/greetd; do
  [[ -f ${_pam} && -z ${PAM_PKG} ]] && PAM_PKG="${_pam}"
done
PAM_FALTA=''
if [[ -n ${PAM_PKG} ]]; then
  grep -q 'pam_selinux' "${PAM_PKG}" || PAM_FALTA='pam_selinux'
  grep -q 'pam_gnome_keyring' "${PAM_PKG}" ||
    PAM_FALTA="${PAM_FALTA:+${PAM_FALTA} e }pam_gnome_keyring"
fi
if [[ -n ${PAM_FALTA} ]]; then
  # Aceita o backup com o nome atual e o legado (instalações feitas antes do
  # rebranding omyfedora -> msbos).
  PAM_BAK=''
  for _bak in /etc/pam.d/greetd.msbos-bak /etc/pam.d/greetd.omyfedora-bak; do
    [[ -f ${_bak} ]] && { PAM_BAK="${_bak}"; break; }
  done
  if [[ -n ${PAM_BAK} ]]; then
    warn "greetd: ${PAM_PKG} sem ${PAM_FALTA} — restaurando backup do pacote"
    run_cmd cp -f "${PAM_BAK}" "${PAM_PKG}"
  else
    warn "greetd: ${PAM_PKG} sem ${PAM_FALTA} — instalando versão correta do msbos"
    # O asset do msbos é a config do pacote do F44 (%PAM do greetd). Escrever em
    # /etc/pam.d num sistema onde o pacote usa o vendordir o tornaria um override
    # permanente e defasado: nesse caso o destino é o próprio vendordir.
    if [[ ${PAM_PKG} == /usr/lib/pam.d/greetd ]]; then
      install_file "pam.d/greetd" "${PAM_PKG}"
    else
      install_file "pam.d/greetd" "/etc/pam.d/greetd"
    fi
  fi
elif [[ -z ${PAM_PKG} ]]; then
  install_file "pam.d/greetd" "/etc/pam.d/greetd"
else
  log "greetd: ${PAM_PKG} ok (mantendo o do pacote)"
fi

# ─── 4a. Noctalia Greeter — Auto-Sync sem prompt ────────────────────────────
# O [shell.greeter_sync] auto_sync (assets/noctalia/90-greeter-sync.toml) copia
# wallpaper, paleta, tema e layout para a tela de login quando mudam. A regra
# Polkit abaixo é restrita à ação org.noctalia.greeter.sync-appearance: o
# helper valida PKEXEC_UID e o staging em /run/user/<uid>, e a regra não
# libera sudo nem outros usos do helper.
GREETER_SYNC_READY=0
if [[ ${NO_GREETER} != 1 ]] && command -v noctalia-greeter >/dev/null 2>&1; then
  if run_cmd noctalia-greeter passwordless-sync enable "${TU}"; then
    GREETER_SYNC_READY=1
    ok "greeter: Auto-Sync sem prompt habilitado para ${TU}"
  else
    warn "greeter: falha ao liberar o sync sem prompt — o Auto-Sync pedirá autenticação"
  fi
else
  log "greeter: noctalia-greeter não instalado — Auto-Sync fica indisponível"
fi

# ─── 4b. Zed — configurações, temas e extensões ─────────────────────────────
# O Zed é instalado pelo script oficial em 25-devtools.sh; aqui replicamos o
# ambiente do editor:
#   • settings.json — tema, fontes, REPL/Jupyter, feature flags e a lista de
#     extensões em auto_install_extensions (o Zed baixa/atualiza sozinho no
#     primeiro start; a lista atual tem 15 extensões, incluindo temas de ícones)
#   • arquivos extras em assets/zed/ (keymap.json, tasks.json, snippets/,
#     themes/*.json) — qualquer arquivo presente é instalado no caminho espelho
#   • kernelspec "zed-python" do REPL (aponta para o python3 do sistema; o
#     pacote python3-ipykernel é instalado pelo 25-devtools.sh)
# install_file_once: são configs pessoais — uma personalização feita no Zed
# depois da instalação nunca é sobrescrita por uma reexecução do install.sh.
ZED_CONF="${TU_HOME}/.config/zed"
if [[ -d ${MSBOS_ROOT}/assets/zed ]]; then
  while IFS= read -r -d '' f; do
    rel="${f#"${MSBOS_ROOT}"/assets/zed/}"
    install_file_once "zed/${rel}" "${ZED_CONF}/${rel}"
  done < <(find "${MSBOS_ROOT}/assets/zed" -type f -print0 | sort -z)
fi
if rpm -q python3-ipykernel >/dev/null 2>&1 || [[ ${DRY_RUN} == 1 ]]; then
  install_file "jupyter/kernels/zed-python/kernel.json" \
    "${TU_HOME}/.local/share/jupyter/kernels/zed-python/kernel.json"
  ok "zed: settings, tema/extensões e kernel do REPL preparados"
else
  warn "zed: python3-ipykernel ausente — kernelspec do REPL não instalado (rode o 25-devtools.sh)"
fi

# ─── 6. Brave como navegador padrão (do usuário) ────────────────────────────
if command -v brave-browser >/dev/null 2>&1 || [[ ${DRY_RUN} == 1 ]]; then
  run_cmd runuser -u "${TU}" -- env "${TU_ENV[@]}" \
    xdg-settings set default-web-browser brave-browser.desktop >/dev/null 2>&1 || true
  run_cmd runuser -u "${TU}" -- env "${TU_ENV[@]}" \
    xdg-mime default brave-browser.desktop x-scheme-handler/https x-scheme-handler/http >/dev/null 2>&1 || true
  ok "Brave definido como navegador padrão (https/http)"
fi

# ─── 6b. Apps padrão (do usuário) ───────────────────────────────────────────
mime_default() {
  local desktop="$1"; shift
  run_cmd runuser -u "${TU}" -- env "${TU_ENV[@]}" \
    xdg-mime default "${desktop}" "$@" >/dev/null 2>&1 || true
}
if [[ -f /usr/share/applications/org.gnome.Nautilus.desktop ]] || [[ ${DRY_RUN} == 1 ]]; then
  mime_default org.gnome.Nautilus.desktop inode/directory application/x-gnome-saved-search
  ok "Arquivos (Nautilus) definido como gerenciador de arquivos padrão"
fi
if [[ -f /usr/share/applications/org.gnome.TextEditor.desktop ]] || [[ ${DRY_RUN} == 1 ]]; then
  mime_default org.gnome.TextEditor.desktop text/plain
  ok "Editor de Texto definido como editor padrão"
fi
if [[ -f /usr/share/applications/org.gnome.Loupe.desktop ]] || [[ ${DRY_RUN} == 1 ]]; then
  mime_default org.gnome.Loupe.desktop image/png image/jpeg image/webp
  ok "Loupe definido como visualizador de imagens padrão"
fi
if [[ -f /usr/share/applications/org.gnome.Papers.desktop ]] || [[ ${DRY_RUN} == 1 ]]; then
  mime_default org.gnome.Papers.desktop application/pdf
  ok "Papers definido como leitor de PDF padrão"
fi
if [[ -f /usr/share/applications/org.gnome.Showtime.desktop ]] || [[ ${DRY_RUN} == 1 ]]; then
  mime_default org.gnome.Showtime.desktop video/mp4 video/x-matroska
  ok "Showtime definido como player de vídeo padrão"
fi
if [[ -f /usr/share/applications/org.gnome.FileRoller.desktop ]] || [[ ${DRY_RUN} == 1 ]]; then
  mime_default org.gnome.FileRoller.desktop application/zip application/x-tar
  ok "File Roller definido como compactador padrão"
fi
if [[ -f /usr/share/applications/org.gnome.Decibels.desktop ]] || [[ ${DRY_RUN} == 1 ]]; then
  mime_default org.gnome.Decibels.desktop audio/mpeg audio/flac audio/x-wav audio/ogg
  ok "Decibels definido como player de áudio padrão"
fi

# ─── 7. Terminal: ghostty + zsh com autocomplete + fastfetch ───────────────
# Também install_file_once: .zshrc, o config do ghostty e o do fastfetch são
# configs pessoais. O do fastfetch só mostra as informações que descrevem o
# msbos (niri, zram, monitores) — ver assets/fastfetch/config.jsonc.
install_file_once "ghostty/config" "${TU_HOME}/.config/ghostty/config"
install_file_once "zsh/zshrc" "${TU_HOME}/.zshrc"
install_file_once "fastfetch/config.jsonc" "${TU_HOME}/.config/fastfetch/config.jsonc"
# superfile: config mínima do msbos (liga o zoxide e desliga os ícones de Nerd
# Font, que a base não traz). install_file_once: personalização nunca é
# sobrescrita.
if selecao_contem superfile; then
  install_file_once "superfile/config.toml" "${TU_HOME}/.config/superfile/config.toml"
fi

# shell do usuário → zsh (caminho canônico /usr/bin/zsh)
if command -v zsh >/dev/null 2>&1 || [[ ${DRY_RUN} == 1 ]]; then
  ZSH_BIN="$(command -v zsh 2>/dev/null || true)"
  [[ -n ${ZSH_BIN} ]] || ZSH_BIN='/usr/bin/zsh'   # valor esperado pós-instalação
  ZSH_RAW="${ZSH_BIN}"
  # Rodando como root, command -v pode devolver /usr/sbin/zsh. O pkexec (usado
  # pelo sync do greeter e outros helpers) exige que o shell do usuário esteja
  # no /etc/shells, que lista o caminho canônico /usr/bin/zsh.
  if [[ ${ZSH_BIN} == /usr/sbin/* && -x /usr/bin/${ZSH_BIN##*/} ]]; then
    ZSH_BIN="/usr/bin/${ZSH_BIN##*/}"
  fi
  # A sessão já aberta mantém SHELL=<shell antigo>; o pkexec olha essa variável
  # (não só o /etc/passwd). Garante o shell atual, o resolvido e o canônico no
  # /etc/shells para o sync funcionar antes do próximo login.
  OLD_SHELL="$(getent passwd "${TU}" | cut -d: -f7)"
  # SHELL é o shell da sessão atual (o pkexec valida essa variável, não o
  # /etc/passwd); OLD_SHELL cobre o valor antes do chsh e ZSH_RAW o caminho
  # que o root resolve para o zsh. Qualquer um deles pode estar no processo
  # gráfico que chama o helper do greeter.
  SHELLS_TO_ADD=("${OLD_SHELL}" "${ZSH_BIN}" "${SHELL:-}")
  [[ ${ZSH_RAW} != "${ZSH_BIN}" ]] && SHELLS_TO_ADD+=("${ZSH_RAW}")
  for sh_path in "${SHELLS_TO_ADD[@]}"; do
    [[ -n ${sh_path} && -x ${sh_path} && ${sh_path} != */nologin ]] || continue
    grep -qxF "${sh_path}" /etc/shells 2>/dev/null && continue
    if [[ ${DRY_RUN} == 1 ]]; then
      log "dry-run: adicionaria ${sh_path} ao /etc/shells (necessário para pkexec)"
    else
      run_cmd sh -c 'printf "%s\n" "$1" >> /etc/shells' _ "${sh_path}" \
        || warn "shell: falha ao adicionar ${sh_path} ao /etc/shells"
      log "shell: ${sh_path} adicionado ao /etc/shells (necessário para pkexec)"
    fi
  done
  run_cmd chsh -s "${ZSH_BIN}" "${TU}" || warn "chsh: falha ao definir o zsh como shell padrão"
  ok "shell padrão: zsh (sugestões inline + syntax highlight + fzf no Ctrl+R)"
fi

# ─── 8. Autostart do usuário (XDG) ─────────────────────────────────────────
# O systemd (xdg-autostart-generator) lê ~/.config/autostart, e o arquivo do
# usuário tem precedência sobre o de /etc/xdg/autostart (mesmo nome).
# install_file_once nesses dois: apagar o arquivo reverte para o padrão.
if [[ -f /etc/xdg/autostart/sealertauto.desktop || ${DRY_RUN} == 1 ]]; then
  # seapplet: o applet do setroubleshoot fechava notificações órfãs tratando só
  # IOError, mas o Noctalia responde GLib.GError ("NotFound") — a exceção
  # escapava para o abrt (popup "uncaught exception" a cada AVC). Aponta para a
  # cópia com patch em /usr/local/bin/msbos-seapplet.
  install_file "bin/msbos-seapplet" "/usr/local/bin/msbos-seapplet"
  run_cmd chmod 755 /usr/local/bin/msbos-seapplet
  install_file_once "autostart/sealertauto.desktop" "${TU_HOME}/.config/autostart/sealertauto.desktop"
  ok "autostart: seapplet com patch (notificação órfã não derruba mais o applet)"
fi
if [[ ${GREETER_SYNC_READY} == 1 ]]; then
  # Instalação limpa: o Noctalia só sobe no primeiro login, então o Sync Now
  # do fim desta etapa não tem sessão para rodar. O helper espera o IPC do
  # Noctalia e faz o sync uma vez; o marcador evita repetir a cada login.
  install_file "bin/msbos-greeter-sync" "/usr/local/bin/msbos-greeter-sync"
  run_cmd chmod 755 /usr/local/bin/msbos-greeter-sync
  install_file_once "autostart/msbos-greeter-sync.desktop" "${TU_HOME}/.config/autostart/msbos-greeter-sync.desktop"
  ok "autostart: sync da aparência com o greeter no primeiro login"
fi

# ─── 9. Permissões dos arquivos do usuário ──────────────────────────────────
# Só o que existe: zed/jupyter/applications dependem da seleção, e chown num
# caminho ausente derrubaria a etapa (set -e) numa instalação limpa.
for d in .config/niri .config/noctalia .config/ghostty .config/fastfetch .config/superfile \
  .config/autostart \
  .config/gtk-3.0 .config/gtk-4.0 .config/xdg-desktop-portal .config/zed \
  .local/state/noctalia .local/share/noctalia .local/share/jupyter \
  .local/share/msbos .local/share/applications .zshrc; do
  if [[ -e ${TU_HOME}/${d} ]]; then
    run_cmd chown -R "${TU}:${TU}" "${TU_HOME}/${d}"
  fi
done
# o avatar padrão (~/.face) é instalado root:root pelo install_file_once
if [[ -f ${TU_HOME}/.face ]]; then
  run_cmd chown "${TU}:${TU}" "${TU_HOME}/.face"
fi
# o banco dconf do usuário pode ter sido criado agora pelo gsettings acima
if [[ -e ${TU_HOME}/.config/dconf ]]; then
  run_cmd chown -R "${TU}:${TU}" "${TU_HOME}/.config/dconf"
fi

# ─── 10. Greeter: primeira sincronização da aparência ───────────────────────
# O Auto-Sync só reage a MUDANÇAS de wallpaper/paleta/tema/fonte. Numa
# reexecução em que nada mudou desde o último sync — ou numa instalação em que
# o sync nunca rodou — a tela de login fica com a aparência antiga (ou sem
# wallpaper) mesmo com o Auto-Sync ligado. O "Sync Now" abaixo entrega a
# aparência atual ao greeter já para o próximo boot.
#
# Só dispara quando o passwordless-sync foi habilitado nesta execução: sem a
# regra Polkit, o pkexec abriria um diálogo de autenticação e o script ficaria
# preso esperando alguém clicar (o timeout evita, mas não há por que arriscar).
# Numa instalação limpa não há sessão Noctalia: o autostart instalado na
# seção 8 (msbos-greeter-sync) faz esse primeiro sync após o login.
if [[ ${DRY_RUN} == 1 ]]; then
  log "dry-run: dispararia 'noctalia msg greeter-sync' para ${TU} (se a sessão estiver aberta)"
elif [[ ${GREETER_SYNC_READY} == 1 ]] && pgrep -u "${TU}" -x noctalia >/dev/null 2>&1; then
  # O CLI do Noctalia localiza o socket IPC pelo WAYLAND_DISPLAY (ex.:
  # noctalia-wayland-1.sock); o sudo/runuser não o preserva. Lê o valor do
  # processo do shell em execução, que é a sessão que queremos sincronizar.
  NOCTALIA_PID="$(pgrep -u "${TU}" -x noctalia | head -n1 || true)"
  NOCTALIA_DISPLAY="$(tr '\0' '\n' < "/proc/${NOCTALIA_PID}/environ" 2>/dev/null |
    sed -n 's/^WAYLAND_DISPLAY=//p' | head -n1 || true)"
  SYNC_ENV=("${TU_ENV[@]}")
  [[ -n ${NOCTALIA_DISPLAY} ]] && SYNC_ENV+=("WAYLAND_DISPLAY=${NOCTALIA_DISPLAY}")
  log "greeter: sincronizando a aparência atual (wallpaper) com a tela de login"
  if run_cmd timeout 90 runuser -u "${TU}" -- env "${SYNC_ENV[@]}" \
       noctalia msg greeter-sync; then
    ok "greeter: aparência sincronizada com a tela de login"
  else
    warn "greeter: sync falhou — rode 'noctalia msg greeter-sync' na sessão de ${TU} e autentique"
  fi
  if [[ -f /var/lib/noctalia-greeter/sync.toml ]] &&
    grep -qE '^[[:space:]]*\[appearance\.wallpaper\]' /var/lib/noctalia-greeter/sync.toml; then
    ok "greeter: wallpaper presente em /var/lib/noctalia-greeter/sync.toml"
  else
    warn "greeter: sync.toml ainda sem wallpaper — confira o caminho da imagem no Noctalia"
  fi
elif [[ ${GREETER_SYNC_READY} == 1 ]]; then
  log "greeter: sessão de ${TU} não está aberta — rode 'noctalia msg greeter-sync' depois de entrar"
else
  log "greeter: sync automático indisponível (regra Polkit não habilitada nesta execução)"
fi

cat <<EOF

──────────────────────────────────────────────────────────────
 msbos instalado. O que esperar no próximo boot:

   • Tela de login do greetd (Noctalia Greeter, se instalado)
     com a sessão "niri" já disponível; no primeiro login o msbos
     sincroniza a aparência automaticamente (se não aparecer:
     noctalia msg greeter-sync)
   • Shell: Noctalia v5 (barra, launcher, notificações, lock, OSD)
   • Apps: GNOME (Arquivos, Editor de Texto, Papers, Loupe, File Roller,
     Monitor do Sistema, Calculadora, Discos...)
   • Tema dos apps: dark padrão do GNOME (libadwaita); Noctalia como está
   • Atalhos: Super+T terminal (ghostty) · Super+Space launcher · Super+S control center
              Super+B Brave · Super+E Zed · Super+P monitores · Alt+Tab switcher
              Print screenshot (o restante são os defaults oficiais do niri)
   • Apps opcionais: escolhidos na tela do instalador (ou por --with)
     Agente de IA: --agents (pi | opencode | nenhum)
     Arquivos na LAN: LocalSend · VMs: virt-manager (libvirt no próximo login)

 Verificações pós-reboot:
   msbos-doctor                  # diagnóstico completo (somente leitura)
   systemctl status greetd
   journalctl -u greetd -n 30
   free -h ; zramctl                 # swap comprimido ativo

 Dica: apps pesados (Brave/ONLYOFFICE/Zed) só consomem RAM quando abertos.
──────────────────────────────────────────────────────────────
EOF
ok "configuração concluída"
