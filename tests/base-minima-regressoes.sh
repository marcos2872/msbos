#!/usr/bin/env bash
# Regressões sem instalar o sistema: trechos reais, dependências externas simuladas.
# Exige util-linux-script (TTY); o teste de dono exige root + TARGET_USER em contêiner.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT}/lib/common.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
falha() { echo "FALHOU: $*" >&2; exit 1; }

export YES=1
[[ "$(pergunta_escolha teste pi opencode nenhum)" == nenhum ]] || falha stdout-menu
# script fornece um TTY real: --yes não pode abrir o menu nem ler a opção 1.
if command -v script >/dev/null 2>&1; then
  printf 'source "$1/lib/common.sh"\nYES=1\nprintf "RESULT=%%s\\n" "$(pergunta_escolha teste pi opencode nenhum)"\n' >"${tmp}/menu.sh"
  printf '1\n' | timeout 10 script -qec "bash '${tmp}/menu.sh' '${ROOT}'" /dev/null >"${tmp}/menu.log"
  grep -q 'RESULT=nenhum' "${tmp}/menu.log" || falha menu-tty
  ! grep -q 'escolha \[' "${tmp}/menu.log" || falha menu-tty-perguntou
else
  falha 'script (util-linux-script) ausente para testar TTY'
fi
MSBOS_WITH=all
valida_opcoes
selecao_contem print || falha selecao-all
for lista in 'brave,,zed' 'brave zed' 'brave,' ',zed' inexistente; do
  (MSBOS_WITH="${lista}"; valida_opcoes) >/dev/null 2>&1 && falha "lista aceita: ${lista}"
done
(MSBOS_WITH=none; GPU_PROFILE=errado; valida_opcoes) >/dev/null 2>&1 && falha gpu-invalida

# Um systemctl malsucedido não pode produzir mensagem de sucesso.
(
  DRY_RUN=0
  systemctl() { return 1; }
  eval "$(awk '/^on\(\)/,/^}/' "${ROOT}/scripts/30-services.sh")"
  on inexistente
) >"${tmp}/on.log" 2>&1 && falha enable-sem-erro
! grep -q 'habilitado no boot' "${tmp}/on.log" || falha enable-mentiroso

# Simula um greeter instalado: --no-greeter precisa vencer command -v.
printf '#!/bin/sh\nexit 0\n' >"${tmp}/noctalia-greeter-session"
chmod +x "${tmp}/noctalia-greeter-session"
(
  export PATH="${tmp}:${PATH}"
  DRY_RUN=1
  for NO_GREETER in 1 0; do
    eval "$(awk '/^GREETER_BIN=""/{p=1} /^render_file "greetd\//{p=0} p' "${ROOT}/scripts/50-configs.sh")"
    if [[ ${NO_GREETER} == 1 ]]; then
      [[ ${GREETER_CMD} == 'agreety --cmd niri-session' ]] || falha no-greeter
    else
      [[ ${GREETER_CMD} == *noctalia-greeter-session* ]] || falha greeter
    fi
  done
) >/dev/null

# Impressão já instalada não perde descoberta ao reexecutar com --with none.
(
  on() { echo "on $1"; }
  off() { echo "off $1"; }
  rpm() { [[ ${CUPS_INSTALADO} == 1 ]]; }
  bloco="$(awk '/^if selecao_contem print \|\|/{p=1} p{print} p && /^fi$/{exit}' "${ROOT}/scripts/30-services.sh")"
  MSBOS_WITH=print CUPS_INSTALADO=0
  [[ "$(eval "${bloco}")" == 'on avahi-daemon' ]] || falha avahi-print
  MSBOS_WITH=none CUPS_INSTALADO=1
  [[ "$(eval "${bloco}")" == 'on avahi-daemon' ]] || falha avahi-reexecucao
  CUPS_INSTALADO=0
  [[ "$(eval "${bloco}")" == 'off avahi-daemon' ]] || falha avahi-none
  # A etapa de pacotes precisa reparar Avahi mesmo com CUPS de execução anterior.
  bloco="$(awk '/^if selecao_contem print \|\|/{p=1} p{print} p && /^fi$/{exit}' "${ROOT}/scripts/20-stack.sh")"
  run_cmd() { printf '%s\n' "$*"; }
  export DNFOPT=--setopt=install_weak_deps=0
  CUPS_INSTALADO=1
  [[ "$(eval "${bloco}")" == *'install cups cups-filters avahi'* ]] || falha avahi-pacote-reexecucao
  CUPS_INSTALADO=0
  [[ -z "$(eval "${bloco}")" ]] || falha cups-fora-da-selecao
)

# Bootstrap: validação incompatível com firstboot deve falhar antes da rede.
if bash "${ROOT}/bootstrap.sh" --firstboot --dry-run --user teste >"${tmp}/bootstrap.log" 2>&1; then
  falha firstboot-dry-run
fi
grep -q 'opção incompatível' "${tmp}/bootstrap.log" || falha firstboot-validacao

# Usa o parser real do bootstrap e o serializador, sem download nem /etc.
(
  set -- --firstboot --user teste --with none --agents pi --gpu-profile intel --no-greeter --with-niri-zoom
  eval "$(awk '/^FIRSTBOOT=0/{p=1} /^cleanup\(\)/{p=0} p' "${ROOT}/bootstrap.sh")"
  [[ ${FIRSTBOOT} == 1 && ${MSBOS_WITH} == none && ${AGENTS} == pi &&
     ${GPU_PROFILE} == intel && ${NO_GREETER} == 1 && ${WITH_NIRI_ZOOM} == 1 ]] || falha parser-firstboot
  # shellcheck disable=SC2034 # usados pelo serializador extraído abaixo
  REF=main REPO=marcos2872/msbos
  eval "$(awk '/^      echo "# msbos — instalação/{p=1} /^    } >/{p=0} p' "${ROOT}/bootstrap.sh")" >"${tmp}/firstboot.conf"
)
(
  CONF="${tmp}/firstboot.conf"
  args=()
  eval "$(awk '/^conf_get\(\)/{p=1} /^\[\[ -n \$\{TARGET_USER\}/{p=0} p' "${ROOT}/assets/libexec/msbos-firstboot")"
  eval "$(awk '/^args=\(/{p=1} /^MSBOS_REF=.*MSBOS_REPO=/{p=0} p' "${ROOT}/assets/libexec/msbos-firstboot")"
  [[ "${args[*]}" == '--yes --user teste --agents pi --gpu-profile intel --with none --no-greeter --with-niri-zoom' ]] || falha repasse-firstboot
  # Arquivos antigos sem as novas opções continuam válidos.
  printf 'TARGET_USER=teste\n' >"${CONF}"
  eval "$(awk '/^conf_get\(\)/{p=1} /^\[\[ -n \$\{TARGET_USER\}/{p=0} p' "${ROOT}/assets/libexec/msbos-firstboot")"
  [[ ${AGENTS} == none && ${GPU_PROFILE} == auto && ${NO_GREETER} == 0 && -z ${MSBOS_WITH} ]] || falha defaults-firstboot
)

(
  TU_HOME="${tmp}/dryhome"
  mkdir "${TU_HOME}"
  user_home() { printf '%s\n' "${TU_HOME}"; }
  DRY_RUN=1
  prepara_home "$(id -un)" >/dev/null
  [[ ! -e ${TU_HOME}/.config && ! -e ${TU_HOME}/.local ]] || falha dry-run-escreveu
  mkdir "${tmp}/fora"
  ln -s "${tmp}/fora" "${TU_HOME}/.config"
  prepara_home "$(id -un)" >/dev/null 2>&1 && falha home-symlink-aceito
  [[ ! -e ${TU_HOME}/.local ]] || falha home-symlink-escreveu
)

if [[ ${EUID} == 0 && -n ${TARGET_USER:-} ]] && [[ $(id -u "${TARGET_USER}") != 0 ]]; then
  (
    export DRY_RUN=0
    TU="${TARGET_USER}"; TU_HOME="${tmp}/home"
    mkdir -p "${TU_HOME}/.config" "${TU_HOME}/.local/state"
    chmod 755 "${tmp}"
    chmod 700 "${TU_HOME}/.config"
    chown "${TU}:$(id -gn "${TU}")" "${TU_HOME}"
    user_home() { printf '%s\n' "${TU_HOME}"; }
    prepara_home "${TU}"
    prepara_home "${TU}"
    [[ $(stat -c %a "${TU_HOME}/.config") == 700 ]] || falha modo-home
    install_file_once niri/config.kdl "${TU_HOME}/.config/niri/config.kdl"
    install_file_once noctalia/settings.toml "${TU_HOME}/.local/state/noctalia/settings.toml"
    install_file_once fastfetch/config.jsonc "${TU_HOME}/.config/fastfetch/config.jsonc"
    eval "$(awk '/^for d in \.config\/niri/{p=1} p{print} p && /^done$/{exit}' "${ROOT}/scripts/50-configs.sh")"
    runuser -u "${TU}" -- mkdir -p "${TU_HOME}/.local/state/msbos/agent-backups" "${TU_HOME}/.config/dconf"
    runuser -u "${TU}" -- test -w "${TU_HOME}/.config/fastfetch/config.jsonc" || falha fastfetch-dono
  )
else
  echo 'SKIP: teste de permissões exige contêiner root com TARGET_USER não-root'
fi
echo 'base-minima-regressoes: OK'
