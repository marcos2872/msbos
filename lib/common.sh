#!/usr/bin/env bash
# Funções e utilidades compartilhadas pela suíte de instalação do msbos.
# Este arquivo é carregado (source) pelos scripts/NN-*.sh.
#
# Variáveis de ambiente reconhecidas:
#   DRY_RUN    1 = simula (loga ações, não executa)
#   YES        1 = autoriza operações destrutivas sem interagir
#   NO_GREETER 1 = não adiciona o repo do greeter Noctalia
#   TARGET_USER usuário-alvo para configuração (opcional)
#   GPU_PROFILE auto|intel|amd|nvidia|hybrid|none
#   SKIP_REMOVE 1 = nunca remove pacotes
#   WITH_NIRI_ZOOM 1 = instala o niri com zoom por output (fork opt-in)
#   EXTRAS      all|none|ask — apps opcionais (escritório, navegador, LocalSend,
#               SSH_Orchestrator, Discover); ask pergunta quando há terminal
#   AGENTS      pi|opencode|none|ask — agente de IA instalado (CLI + agents-config)

: "${DRY_RUN:=0}"
: "${YES:=0}"
: "${NO_GREETER:=0}"
: "${GPU_PROFILE:=auto}"
: "${WITH_NIRI_ZOOM:=0}"
: "${EXTRAS:=ask}"
: "${AGENTS:=ask}"

# Cores (apenas se stdout for tty)
if [[ -t 1 ]]; then
  C_OK=$'\033[0;32m' C_WARN=$'\033[0;33m' C_ERR=$'\033[0;31m' C_INFO=$'\033[0;36m' C_RST=$'\033[0m'
else
  C_OK='' C_WARN='' C_ERR='' C_INFO='' C_RST=''
fi

log()  { printf '%s[  ]%s %s\n' "${C_INFO}" "${C_RST}" "$1"; }
ok()   { printf '%s[OK ]%s %s\n' "${C_OK}" "${C_RST}" "$1"; }
warn() { printf '%s[AV ]%s %s\n' "${C_WARN}" "${C_RST}" "$1" >&2; }
err()  { printf '%s[ER ]%s %s\n' "${C_ERR}" "${C_RST}" "$1" >&2; }

# raiz do repositório msbos (parente de lib/)
MSBOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# run_cmd — executa um comando respeitando DRY_RUN (apenas registra)
run_cmd() {
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: seria executado: $*"
    return 0
  fi
  "$@"
}

# run_sh — executa uma string de shell respeitando DRY_RUN
run_sh() {
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: seria executado: $1"
    return 0
  fi
  bash -c "$1"
}

# exige_ok — bloqueia operações destrutivas sem --yes (ou aprovação interativa)
exige_ok() {
  local msg="$1"
  if [[ ${YES} == 1 ]]; then
    return 0
  fi
  if [[ ${DRY_RUN} == 1 ]]; then
    log "ok: '${msg}' — bloqueado neste modo (use --yes para executar)"
    return 1
  fi
  local ans=''
  # shellcheck disable=SC2059
  read -r -p "${C_WARN}[? ]${C_RST} ${msg} [s/N] " ans || ans=''
  [[ ${ans} =~ ^[sSyY] ]]
}

# pergunta_sn <mensagem> — pergunta sim/não com padrão NÃO (o msbos é enxuto).
# Sem terminal (CI, firstboot, --yes) não pergunta e responde "não".
# EXTRAS=all responde "sim" a tudo; EXTRAS=none, "não".
pergunta_sn() {
  local msg="$1"
  case "${EXTRAS}" in
    all)  return 0 ;;
    none) return 1 ;;
  esac
  if [[ ${YES} == 1 || ! -t 0 ]]; then
    log "sem terminal interativo: '${msg}' fica de fora (use --extras=all)"
    return 1
  fi
  local ans=''
  # shellcheck disable=SC2059
  read -r -p "${C_WARN}[? ]${C_RST} ${msg} [s/N] " ans || ans=''
  [[ ${ans} =~ ^[sSyY] ]]
}

# pergunta_escolha <mensagem> <opção...> — menu numerado; devolve a opção
# escolhida em stdout. Sem terminal, devolve a ÚLTIMA opção (a de menor
# instalação em todos os usos deste repositório). Com AGENTS definido, não
# pergunta. Entrada inválida repete a pergunta.
pergunta_escolha() {
  local msg="$1" ; shift
  local opts=("$@")
  local n=${#opts[@]} i ans=''
  if [[ ! -t 0 ]]; then
    log "sem terminal interativo: '${msg}' → ${opts[n - 1]}"
    echo "${opts[n - 1]}"
    return 0
  fi
  while :; do
    printf '%s[? ]%s %s\n' "${C_WARN}" "${C_RST}" "${msg}" >&2
    for i in "${!opts[@]}"; do
      printf '      %d) %s\n' "$((i + 1))" "${opts[i]}" >&2
    done
    read -r -p "      escolha [${n}]: " ans || ans=''
    ans="${ans:-${n}}"
    if [[ ${ans} =~ ^[0-9]+$ ]] && ((ans >= 1 && ans <= n)); then
      echo "${opts[ans - 1]}"
      return 0
    fi
    warn "opção inválida: '${ans}'"
  done
}

# require_fedora — valida que estamos num Fedora (ou derivada) com dnf
require_fedora() {
  [[ -r /etc/os-release ]] || { err "não encontrei /etc/os-release"; exit 1; }
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ "${ID:-}" != "fedora" && ! "${ID_LIKE:-}" =~ fedora ]]; then
    err "este script exige Fedora (detectado: ${PRETTY_NAME:-desconhecido})"
    exit 1
  fi
  FEDORA_VERSION="${VERSION_ID:-?}"
  command -v dnf >/dev/null 2>&1 || { err "dnf não encontrado no PATH"; exit 1; }
  log "base: ${PRETTY_NAME:-Fedora} (versão ${FEDORA_VERSION}) — OK"
  export FEDORA_VERSION
}

# resolve_target_user — resolve o usuário normal que receberá a configuração
resolve_target_user() {
  local u=''
  if [[ -n ${TARGET_USER:-} ]]; then
    if id "${TARGET_USER}" >/dev/null 2>&1; then
      echo "${TARGET_USER}"
    else
      err "usuário alvo '${TARGET_USER}' não existe"
      return 1
    fi
    return 0
  fi
  if [[ -n ${SUDO_USER:-} && "${SUDO_USER}" != "root" ]]; then
    if id "${SUDO_USER}" >/dev/null 2>&1; then
      echo "${SUDO_USER}"
      return 0
    fi
  fi
  u="$(awk -F: '$3>=1000 && $3<65000 {print $1; exit}' /etc/passwd)" || u=''
  if [[ -z ${u} ]]; then
    err "nenhum usuário normal (UID >= 1000) encontrado; use --user NOME"
    return 1
  fi
  echo "${u}"
}

# user_home <usuário> — imprime o home do usuário
user_home() {
  getent passwd "$1" | cut -d: -f6
}

# _backup_dst <dst> — guarda a 1ª versão de um arquivo que vamos sobrescrever
# (sufixo .msbos-bak; nunca sobrescreve um backup já existente).
# Respeita DRY_RUN: em simulação não tocamos no disco.
_backup_dst() {
  local dst="$1"
  [[ -f ${dst} && ! -f ${dst}.msbos-bak ]] || return 0
  [[ ${DRY_RUN} == 1 ]] && return 0
  # cp -a aqui é correto: o backup deve ser uma cópia fiel do original
  # (dono, modo, timestamps). Quoteado para não quebrar com path com espaços.
  run_cmd cp -a "${dst}" "${dst}.msbos-bak" 2>/dev/null || true
}

# install_file <asset_rel> <dst> — copia asset do repositório para o sistema
# (faz backup .msbos-bak da primeira vez que sobrescrever um arquivo existente).
# Sempre sobrescreve: use para arquivos que o msbos é dono (wallpapers, helpers,
# fallback de sistema). Para configs que o USUÁRIO pode personalizar, prefira
# install_file_once.
#
# Usa `install -D -m` (não `cp`): além de criar os diretórios-pai, define o
# DONO e o contexto SELinux do destino conforme o sistema (root:root / padrão
# do destino). Um `cp -a` preservaria o dono de quem clonou o repo e o contexto
# user_home_t — o que deixaria, por exemplo, uma unit systemd em
# /etc/systemd/system editável por usuário comum (e legível só no contexto do
# home). O modo vem do asset (644 configs, 755 scripts).
install_file() {
  local src="${MSBOS_ROOT}/assets/$1" dst="$2"
  if [[ ! -r ${src} ]]; then
    err "asset ausente no repositório: ${src}"
    return 1
  fi
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: copiaria ${src} → ${dst}"
    return 0
  fi
  _backup_dst "${dst}"
  run_cmd install -D -m "$(stat -c %a "${src}")" "${src}" "${dst}"
}

# install_file_once <asset_rel> <dst> — instala o asset SOMENTE se o destino
# ainda não existir (idempotência para configurações pessoais: uma
# personalização do usuário nunca é sobrescrita por uma reexecução do install).
install_file_once() {
  local src="${MSBOS_ROOT}/assets/$1" dst="$2"
  if [[ ! -r ${src} ]]; then
    err "asset ausente no repositório: ${src}"
    return 1
  fi
  if [[ -f ${dst} ]]; then
    log "config: ${dst} já existe — mantido (para restaurar o padrão msbos, apague o arquivo e rode a etapa de novo)"
    return 0
  fi
  install_file "$1" "$2"
}

# render_file <asset_rel> <dst> <VAR> <valor> — copia asset substituindo __VAR__
# Usa install -m 0644 (modo explícito): o destino é sempre um arquivo de
# configuração e precisa ser legível por outros usuários — ex.: o /etc/greetd/
# config.toml é lido pelo usuário 'greeter'. Um cp simples herdaria o modo 600
# do mktemp e o greeter falharia.
render_file() {
  local src="${MSBOS_ROOT}/assets/$1" dst="$2" var="$3" val="$4"
  if [[ ! -r ${src} ]]; then
    err "asset ausente no repositório: ${src}"
    return 1
  fi
  local tmp
  tmp="$(mktemp)" || return 1
  sed "s|${var}|${val}|g" "${src}" > "${tmp}"
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: renderizaria ${src} (${var}=${val}) → ${dst}"
    rm -f "${tmp}"
    return 0
  fi
  _backup_dst "${dst}"
  # install -D -m 0644: dono root, contexto do destino e 0644 explícito. O
  # alvo é sempre um arquivo de configuração lido por outros usuários — ex.: o
  # /etc/greetd/config.toml é lido pelo usuário 'greeter'. (Um cp a partir de
  # um mktemp herdaria modo 600 e o greeter falharia.)
  run_cmd install -D -m 0644 "${tmp}" "${dst}"
  rm -f "${tmp}"
}
