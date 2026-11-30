#!/usr/bin/env bash
# 57-macshell.sh — instala o shell do msbos: MacShell (menu bar + Dock do macOS).
#
# O shell é um projeto de terceiro (0-ss/MacShell, MIT) escrito em Quickshell:
# menu bar com os menus do app em foco, Dock com previews, Spotlight, Control
# Center, notificações, widgets (calendário, clima, relógio, player), troca de
# wallpaper e a tela de bloqueio (MacLock).
#
# Regras do msbos que esta etapa respeita:
#   • o código é BAIXADO de um commit FIXO e conferido por sha256 (nada de
#     "última versão"); sem rede em --dry-run;
#   • quem escreve no home é o USUÁRIO-ALVO, não root (o instalador do MacShell
#     roda com runuser);
#   • o instalador do projeto é chamado em modo não interativo e SEM tocar no
#     Hyprland: o autostart, as layer rules e os atalhos são do msbos
#     (assets/hypr/hyprland.lua), então o msbom é dono dessa parte.
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"
require_fedora

TU="$(resolve_target_user)" || exit 1
TU_HOME="$(user_home "${TU}")"
log "macshell: usuário-alvo: ${TU} (${TU_HOME})"

# ─── versão fixada ─────────────────────────────────────────────────────────
MACSHELL_VER='0.5.3'
MACSHELL_SHA='a4144b3db29f9c075545524efc268e6f66e77ba5'
MACSHELL_TARBALL_SHA256='e5a469a6a98c77718395598ee2ce75931b759a869c1c74ebcad2ac4b6d5b1372'
MACSHELL_URL="https://codeload.github.com/0-ss/MacShell/tar.gz/${MACSHELL_SHA}"
DEST="${TU_HOME}/.config/quickshell/MacShell"
BIN_QS='/usr/bin/qs'

# ─── 1. pré-requisitos ─────────────────────────────────────────────────────
if [[ ${DRY_RUN} != 1 ]]; then
  if ! command -v qs >/dev/null 2>&1 && [[ ! -x ${BIN_QS} ]]; then
    err "macshell: 'qs' (quickshell-git) não está no PATH — rode a etapa 20-stack.sh antes"
    exit 1
  fi
  for p in qt6-qtshadertools qt6-qtsvg; do
    rpm -q "${p}" >/dev/null 2>&1 || warn "macshell: ${p} ausente — o vidro do shell cai no blur simples"
  done
fi

# ─── 2. já instalado na mesma versão? ──────────────────────────────────────
instalada=''
[[ -f ${DEST}/VERSION ]] && instalada="$(tr -d '[:space:]' < "${DEST}/VERSION")"
if [[ -n ${instalada} && ${instalada} == "${MACSHELL_VER}" ]]; then
  log "macshell: ${MACSHELL_VER} já instalado em ${DEST} — mantido"
  exit 0
fi
[[ -n ${instalada} ]] && log "macshell: versão instalada ${instalada} → instalando ${MACSHELL_VER}"

# ─── 3. baixar e conferir ──────────────────────────────────────────────────
tmp=''
limpa() { if [[ -n ${tmp} ]]; then rm -rf "${tmp}"; fi; return 0; }
trap limpa EXIT

if [[ ${DRY_RUN} == 1 ]]; then
  log "dry-run: baixaria ${MACSHELL_URL} (MacShell ${MACSHELL_VER}, sha256 ${MACSHELL_TARBALL_SHA256:0:12}…)"
else
  # mktemp -d cria 0700 do root: o instalador roda como o usuário-alvo e
  # precisa LER a árvore extraída (senão "Permission denied" no install.sh)
  tmp="$(mktemp -d)"
  run_cmd chmod 755 "${tmp}"
  log "macshell: baixando MacShell ${MACSHELL_VER} (commit ${MACSHELL_SHA:0:7})"
  if ! curl -fsSL --retry 3 --retry-delay 2 "${MACSHELL_URL}" -o "${tmp}/macshell.tar.gz"; then
    err "macshell: falha ao baixar ${MACSHELL_URL}"
    exit 1
  fi
  obtido="$(sha256sum "${tmp}/macshell.tar.gz" | cut -d' ' -f1)"
  if [[ ${obtido} != "${MACSHELL_TARBALL_SHA256}" ]]; then
    err "macshell: sha256 do tarball não confere (esperado ${MACSHELL_TARBALL_SHA256}, veio ${obtido})"
    err "macshell: NADA foi instalado"
    exit 1
  fi
  ok "macshell: tarball conferido (sha256 OK)"
  run_cmd tar -xzf "${tmp}/macshell.tar.gz" -C "${tmp}" || exit 1
  run_cmd chmod -R a+rX "${tmp}/MacShell-${MACSHELL_SHA}" || exit 1
fi

# ─── 4. instalador do projeto, como o usuário-alvo ─────────────────────────
# --no-deps: as dependências são do msbos (20-stack), não do instalador deles.
# --no-autostart/--no-rules: o Hyprland é nosso (hyprland.lua).
# --no-start/--no-gui: nada de processo nem interface gráfica durante o install.
INSTALADOR="${tmp}/MacShell-${MACSHELL_SHA}"
args=(-y --local --from-dir "${INSTALADOR}" --no-deps --no-services --no-autostart
      --no-rules --no-start --no-verify --no-gui --no-auto-update)
if [[ ${DRY_RUN} == 1 ]]; then
  log "dry-run: rodaria (como ${TU}) bash ${INSTALADOR}/install.sh ${args[*]}"
else
  [[ -d ${INSTALADOR} ]] || { err "macshell: diretório extraído não encontrado (${INSTALADOR})"; exit 1; }
  # HOME/XDG explícitos: o runuser não herda a sessão do usuário
  XDG_DIRS=("HOME=${TU_HOME}" "USER=${TU}" "LOGNAME=${TU}")
  if [[ -d /run/user/$(id -u "${TU}") ]]; then
    XDG_DIRS+=("XDG_RUNTIME_DIR=/run/user/$(id -u "${TU}")")
  fi
  if run_cmd runuser -u "${TU}" -- env "${XDG_DIRS[@]}" \
       bash "${INSTALADOR}/install.sh" "${args[@]}"; then
    ok "macshell: ${MACSHELL_VER} instalado em ${DEST}"
  else
    err "macshell: o instalador do MacShell falhou — o desktop fica sem shell até corrigir"
    exit 1
  fi
fi

# ─── 5. Dock do msbos (menor que o padrão do MacShell) ─────────────────────
# O MacShell lê ~/.config/macdock/settings.json; sem o arquivo vale o padrão
# dele (ícone de 52 px). O msbos entrega um Dock discreto (26 px) — install_file_once:
# quem já ajustou pela GUI (Desktop & Dock) nunca perde a escolha.
install_file_once "macdock/settings.json" "${TU_HOME}/.config/macdock/settings.json"
run_cmd chown "${TU}:${TU}" "${TU_HOME}/.config/macdock/settings.json" 2>/dev/null || true

# ─── 6. conferências ───────────────────────────────────────────────────────
if [[ ${DRY_RUN} != 1 ]]; then
  [[ -f ${DEST}/shell.qml ]] || { err "macshell: ${DEST}/shell.qml ausente"; exit 1; }
  if [[ -x ${TU_HOME}/.local/bin/macshell-start ]]; then
    ok "macshell: macshell-start presente (é o que o hyprland.lua chama no login)"
  else
    warn "macshell: ~/.local/bin/macshell-start ausente — confira o log da instalação"
  fi
  # o msbos é dono do Hyprland: se o instalador deles criou um arquivo de config,
  # ele NÃO deve ser carregado (duas fontes de autostart/atalho brigam)
  if [[ -f ${TU_HOME}/.config/hypr/macshell.lua ]]; then
    if [[ ${DRY_RUN} == 1 ]]; then
      log "dry-run: removeria ~/.config/hypr/macshell.lua (config é do msbos)"
    else
      run_cmd mv "${TU_HOME}/.config/hypr/macshell.lua" \
        "${TU_HOME}/.config/hypr/macshell.lua.msbos-off"
      log "macshell: macshell.lua arquivado em .msbos-off (autostart/rules são do msbos)"
    fi
  fi
  cat <<EOF

  O shell entra no próximo login (o hyprland.lua chama macshell-start).
  Para testar agora, na sessão: sh ${TU_HOME}/.local/bin/macshell-start

EOF
fi
ok "macshell: configuração concluída"
