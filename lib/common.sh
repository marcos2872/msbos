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
#   WITH_NIRI_ZOOM 1 = instala o niri com zoom por output (fork opt-in)
#   AGENTS      pi|opencode|none|ask — agente de IA instalado (CLI + agents-config)
#   MSBOS_WITH  lista csv dos itens opcionais escolhidos (tela de seleção), ou
#               "none"; vazio = padrões do catálogo (MSBOS_CATALOGO)

: "${DRY_RUN:=0}"
: "${YES:=0}"
: "${NO_GREETER:=0}"
: "${GPU_PROFILE:=auto}"
: "${WITH_NIRI_ZOOM:=0}"
: "${AGENTS:=ask}"
: "${MSBOS_WITH:=}"

# ─── catálogo de apps opcionais ─────────────────────────────────────────────
# O msbos instala por padrão só o sistema (sessão, áudio, rede, portais, tema,
# terminal) mais os apps GNOME essenciais, que estão em 20-stack.sh. Todo o
# resto está aqui e é perguntado na instalação.
# Formato: id|grupo|padrão|rótulo   (padrão 1 = já vem marcado)
MSBOS_CATALOGO=(
  'brave|1|0|Brave (vira o navegador padrão)'
  'office|1|0|ONLYOFFICE (escritório)'
  'localsend|1|0|LocalSend (arquivos na LAN, flatpak)'
  'sshorch|1|0|SSH_Orchestrator (cliente SSH/SFTP)'
  'print|1|0|Impressão (CUPS; impressoras em http://localhost:631)'
  'kitcli|2|1|Kit CLI (rg, fd, bat, jq, delta, btop, direnv, strace…)'
  'gcc|2|1|Compiladores C/C++ (gcc, g++, make)'
  'rust|2|1|Rust (rustup)'
  'node|2|1|Node LTS + pnpm/yarn (nvm)'
  'python|2|1|Python: uv (gerenciador) + kernels do REPL (ipykernel, matplotlib)'
  'gh|2|1|GitHub CLI (gh)'
  'postgres|2|1|PostgreSQL cliente (psql, pg_dump, pg_restore)'
  'azcli|2|1|Azure CLI (az)'
  'awscli|2|1|AWS CLI v2 (aws)'
  'terraform|2|0|Terraform (HashiCorp; repo oficial, licença BUSL)'
  'containers|2|1|Contêineres (podman-docker, lazydocker)'
  'virt|2|1|Virtualização (QEMU/KVM + libvirt + virt-manager)'
  'zed|2|0|Editor Zed'
  'vscode|2|0|Editor VS Code'
  'datagrip|2|0|DataGrip (JetBrains; usa pg_dump/pg_restore)'
)
GRUPO_NOME=([1]='Escritório, navegador e extras' [2]='Desenvolvimento')

# selecao_contem <id> — o item foi escolhido? Sem MSBOS_WITH (execução avulsa
# de uma etapa), vale o padrão do catálogo; MSBOS_WITH=none desliga tudo.
selecao_contem() {
  local id="$1" linha
  if [[ ${MSBOS_WITH} == none ]]; then
    return 1
  fi
  if [[ -n ${MSBOS_WITH} ]]; then
    [[ ",${MSBOS_WITH}," == *",${id},"* ]]
    return
  fi
  for linha in "${MSBOS_CATALOGO[@]}"; do
    [[ ${linha%%|*} == "${id}" ]] || continue
    [[ "$(printf '%s' "${linha}" | cut -d'|' -f3)" == 1 ]]
    return
  done
  return 1
}

# valida_opcoes — usado pelo instalador e pelo preparo do firstboot.
valida_opcoes() {
  case "${AGENTS}" in ask|pi|opencode|none) ;; *) err "agente inválido: ${AGENTS}"; return 1 ;; esac
  case "${GPU_PROFILE}" in auto|intel|amd|nvidia|hybrid|none) ;; *) err "perfil de GPU inválido: ${GPU_PROFILE}"; return 1 ;; esac
  case "${NO_GREETER}:${WITH_NIRI_ZOOM}" in 0:0|0:1|1:0|1:1) ;; *) err "NO_GREETER/WITH_NIRI_ZOOM exigem 0 ou 1"; return 1 ;; esac
  local linha id conhecido
  local -a ids=()
  if [[ ${MSBOS_WITH} == all ]]; then
    MSBOS_WITH=""
    for linha in "${MSBOS_CATALOGO[@]}"; do
      MSBOS_WITH+="${MSBOS_WITH:+,}${linha%%|*}"
    done
  elif [[ -n ${MSBOS_WITH} && ${MSBOS_WITH} != none ]]; then
    [[ ${MSBOS_WITH} =~ ^[a-z0-9]+(,[a-z0-9]+)*$ ]] || { err "lista de apps inválida: ${MSBOS_WITH}"; return 1; }
    IFS=, read -ra ids <<<"${MSBOS_WITH}"
    for id in "${ids[@]}"; do
      conhecido=0
      for linha in "${MSBOS_CATALOGO[@]}"; do
        [[ ${linha%%|*} == "${id}" ]] && { conhecido=1; break; }
      done
      ((conhecido)) || { err "item desconhecido: ${id}"; return 1; }
    done
  fi
}

# tela_selecao — checklist numerado (bash puro: roda em SSH/serial/VT, sem
# instalar nada). Enter aceita o que está marcado; 'a' marca tudo, 'n' desmarca
# tudo, números alternam itens. Define MSBOS_WITH (csv) ou "none". No fim
# pergunta o niri (padrão do Fedora ou fork com zoom) e define WITH_NIRI_ZOOM.
# Lê de /dev/tty porque esta função roda antes do re-exec via sudo.
# escolha_radio <título> <rótulo>... — escolha ÚNICA, navegável com ↑/↓;
# Espaço ou Enter confirmam. Deixa o índice escolhido em RADIO_ESCOLHA.
# Em vez de imprimir na saída (a tela já usa stdout), o resultado vai na
# variável: quem chama não precisa de subshell.
# RADIO_DICA define a opção inicial (padrão: a primeira).
escolha_radio() {
  local titulo="$1" ; shift
  local -a opts=("$@")
  local total=${#opts[@]} cur=0 i linhas_radio=0
  [[ ${RADIO_DICA:-} =~ ^[0-9]+$ ]] && ((RADIO_DICA < total)) && cur=${RADIO_DICA}

  desenha_radio() {
    local saida='' i
    saida+="${C_INFO}── ${titulo} ──${C_RST}"$'\n'
    for ((i = 0; i < total; i++)); do
      local prefixo='   ' marca=' '
      ((i == cur)) && prefixo="${C_OK} > ${C_RST}"
      ((i == cur)) && marca='o'
      saida+="${prefixo}(${marca}) ${opts[i]}"$'\n'
    done
    saida+='  ↑↓ escolhem · Espaço ou Enter confirmam'$'\n'
    printf '%s' "${saida}"
    linhas_radio=$(printf '%s' "${saida}" | wc -l)
  }

  printf '\033[?25l'
  desenha_radio
  local tecla resto
  while :; do
    IFS= read -rsn1 tecla || tecla=''
    case "${tecla}" in
      $'\e')
        resto=''
        IFS= read -rsn2 -t 0.2 resto || resto=''
        case "${resto}" in
          '[A')
            if ((cur > 0)); then cur=$((cur - 1)); fi
            ;;
          '[B')
            if ((cur < total - 1)); then cur=$((cur + 1)); fi
            ;;
        esac
        ;;
      ' '|''|$'\n'|$'\r')
        break
        ;;
      j)
        if ((cur < total - 1)); then cur=$((cur + 1)); fi
        ;;
      k)
        if ((cur > 0)); then cur=$((cur - 1)); fi
        ;;
    esac
    # Sobe exatamente as linhas do bloco. Com "+1" o bloco subia uma linha a
    # cada tecla e ia comendo a linha de cima (o [OK ] anterior, a explicação).
    printf '\033[%dA\033[J' "${linhas_radio}"
    desenha_radio
  done
  printf '\033[?25h'
  RADIO_ESCOLHA=${cur}
}

tela_selecao() {
  if [[ ! -t 0 || ! -t 1 ]]; then
    log 'sem terminal interativo: valem os padrões do catálogo de apps'
    return 0
  fi

  local -A sel=()
  local -a ids=() rotulos=() grupos=()
  local linha id grupo padrao rotulo i
  for linha in "${MSBOS_CATALOGO[@]}"; do
    IFS='|' read -r id grupo padrao rotulo <<< "${linha}"
    ids+=("${id}")
    rotulos+=("${rotulo}")
    grupos+=("${grupo}")
    [[ ${padrao} == 1 ]] && sel[${id}]=1
  done
  local total=${#ids[@]} cur=0 linhas=0

  # conta_marcados — quantos itens estão marcados agora
  conta_marcados() {
    local c=0 k
    for k in "${ids[@]}"; do
      [[ -n ${sel[${k}]:-} ]] && c=$((c + 1))
    done
    echo "${c}"
  }

  # desenha — imprime a tela e guarda quantas linhas usou, para redesenhar por
  # cima (sem limpar a tela inteira e sem piscar)
  desenha() {
    local saida='' g_atual=''
    saida+="${C_INFO}── Apps opcionais ──${C_RST}"$'\n'
    # Atenção: toda linha desta tela tem de caber em 80 colunas — o redesenho
    # conta linhas, e uma linha que quebra desalinha o cursor.
    saida+='Os apps essenciais (arquivos, terminal, editor simples, PDF, imagens, '$'\n'
    saida+="compactados e monitor do sistema) já vêm sempre. Marque o resto (${total}"$'\n'
    saida+='itens):'$'\n'
    for ((i = 0; i < total; i++)); do
      if [[ ${grupos[i]} != "${g_atual}" ]]; then
        g_atual="${grupos[i]}"
        saida+=$'\n'"  ${C_INFO}${GRUPO_NOME[${g_atual}]}${C_RST}"$'\n'
      fi
      local marca=' ' prefixo='   '
      [[ -n ${sel[${ids[i]}]:-} ]] && marca='x'
      if ((i == cur)); then prefixo="${C_OK} > ${C_RST}"; fi
      saida+="${prefixo}[${marca}] ${rotulos[i]}"$'\n'
    done
    saida+=$'\n'"  $(conta_marcados) de ${total} marcados · ↑↓ navegam · Espaço marca ·"$'\n'
    saida+='  a = todos · n = nenhum · Enter confirma'$'\n'
    printf '%s' "${saida}"
    linhas=$(printf '%s' "${saida}" | wc -l)
  }

  # redesenha — sobe o cursor as linhas da última tela e apaga o excedente
  redesenha() {
    # Mesmo cálculo do escolha_radio: exatamente as linhas desenhadas.
    printf '\033[%dA\033[J' "${linhas}"
    desenha
  }

  # alterna <índice>
  alterna() {
    local k="${ids[$1]}"
    if [[ -n ${sel[${k}]:-} ]]; then unset 'sel[${k}]'; else sel[${k}]=1; fi
  }

  # Restaura o cursor e sai de verdade no Ctrl+C (senão o read volta ao loop e
  # o usuário fica preso na tela).
  trap 'printf "\033[?25h\n"; exit 130' INT TERM
  printf '\033[?25l'   # esconde o cursor durante a navegação
  desenha

  local tecla resto
  while :; do
    IFS= read -rsn1 tecla || tecla=''
    case "${tecla}" in
      $'\e')
        # Setas chegam como ESC [ A / ESC [ B. O timeout cobre o ESC sozinho
        # (0.2s de folga: mais curto, um pedaço da sequência se perde).
        resto=''
        IFS= read -rsn2 -t 0.2 resto || resto=''
        case "${resto}" in
          '[A')
            if ((cur > 0)); then cur=$((cur - 1)); fi
            ;;
          '[B')
            if ((cur < total - 1)); then cur=$((cur + 1)); fi
            ;;
        esac
        ;;
      ' ')
        alterna "${cur}"
        ;;
      ''|$'\n'|$'\r')
        break
        ;;
      a|A)
        for i in "${ids[@]}"; do sel[${i}]=1; done
        ;;
      n|N)
        sel=()
        ;;
      j)
        if ((cur < total - 1)); then cur=$((cur + 1)); fi
        ;;
      k)
        if ((cur > 0)); then cur=$((cur - 1)); fi
        ;;
    esac
    redesenha
  done
  printf '\033[?25h'   # devolve o cursor
  trap - INT TERM

  local escolhidos=()
  for id in "${ids[@]}"; do
    [[ -n ${sel[${id}]:-} ]] && escolhidos+=("${id}")
  done
  if ((${#escolhidos[@]} == 0)); then
    MSBOS_WITH='none'
  else
    MSBOS_WITH="$(IFS=,; printf '%s' "${escolhidos[*]}")"
  fi
  # Resumo curto: a lista completa passa de 200 colunas e quebraria a linha (o
  # redesenho conta linhas). Os ids ficam no log do 20-stack, que é onde importam.
  ok "apps opcionais: $((${#escolhidos[@]})) de ${total} marcados"

  # ── agente de IA (escolha única) ─────────────────────────────────────────
  # Fica aqui, junto da seleção de apps, em vez de virar pergunta solta lá na
  # etapa 25 — as duas coisas são "o que instalar no seu perfil".
  printf '\n'
  case "${AGENTS}" in
    pi) RADIO_DICA=0 ;;
    opencode) RADIO_DICA=1 ;;
    none|nenhum) RADIO_DICA=2 ;;
    *) RADIO_DICA=2 ;;
  esac
  escolha_radio 'Agente de IA' \
    'pi        — Pi + agents-config (branch pi) + sync' \
    'opencode  — CLI do OpenCode + agents-config (branch main) + sync' \
    'nenhum    — não instala agente (depois: --agents)'
  case "${RADIO_ESCOLHA}" in
    0) AGENTS=pi ;;
    1) AGENTS=opencode ;;
    *) AGENTS=none ;;
  esac
  unset RADIO_DICA
  ok "agente de IA: ${AGENTS}"

  # ── niri: pacote do Fedora ou o fork com zoom ────────────────────────────
  # Escolha separada do checklist: entra no lugar do pacote, não junto dele.
  # Só é perguntada quando há terminal; sem tela vale o pacote do Fedora, e o
  # caminho não interativo é a flag --with-niri-zoom.
  cat <<'EON'

  O niri padrão é o pacote do Fedora: tiling rolável, sem zoom.

  O fork do msbos (PR niri#3246 + patch local de ancoragem) compila em um
  container Fedora e é instalado em /usr/local/bin/niri — o pacote do sistema
  fica intacto e a remoção é `msbos-niri-zoom-remove`. Serve para leitura e
  apresentação: amplia o monitor inteiro sem mexer no layout das janelas, e o
  zoom fica parado onde você deixar.

    Mod+Alt+scroll   ajusta o zoom no monitor focado
    Mod+Alt+= / -    zoom in/out pelo teclado
    Mod+Alt+0        volta para 1.0 (escala normal)
    Mod+Alt+Z        trava/destrava o ponto focal
    Super + mouse    arrasta a área visível (pan) — solte para ancorar
EON
  RADIO_DICA=${WITH_NIRI_ZOOM}
  escolha_radio 'Niri' \
    'padrão    — pacote do Fedora, tiling rolável, sem zoom' \
    'com zoom  — fork do msbos em /usr/local/bin (compila em container)'
  WITH_NIRI_ZOOM=${RADIO_ESCOLHA}
  unset RADIO_DICA
  if [[ ${WITH_NIRI_ZOOM} == 1 ]]; then
    ok "niri: fork com zoom (compila no 55-niri-zoom.sh)"
  else
    ok "niri: pacote do Fedora (sem zoom)"
  fi
}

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

# pergunta_escolha <mensagem> <opção...> — menu numerado; devolve a opção
# escolhida em stdout. Sem terminal, devolve a ÚLTIMA opção (a de menor
# instalação em todos os usos deste repositório). Com AGENTS definido, não
# pergunta. Entrada inválida repete a pergunta.
pergunta_escolha() {
  local msg="$1" ; shift
  local opts=("$@")
  local n=${#opts[@]} i ans=''
  if [[ ${YES} == 1 || ! -t 0 ]]; then
    log "modo não interativo: '${msg}' → ${opts[n - 1]}" >&2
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

# enable_rpmfusion — habilita o RPM Fusion free + nonfree (repo do sistema, não
# só do driver NVIDIA). Idempotente: só instala os pacotes de release se faltarem.
# Chamado pelo 20-stack (tolerante) e pelo 10-gpu (fatal só no caminho NVIDIA).
enable_rpmfusion() {
  local rel="${FEDORA_VERSION:-}"
  if [[ ! ${rel} =~ ^[0-9]+$ ]]; then
    warn "rpmfusion: versão do Fedora desconhecida ('${rel:-?}') — não sei qual RPM Fusion usar"
    return 1
  fi
  if rpm -q rpmfusion-free-release >/dev/null 2>&1 &&
     rpm -q rpmfusion-nonfree-release >/dev/null 2>&1; then
    ok "rpmfusion: RPM Fusion já habilitado"
    return 0
  fi
  log "rpmfusion: habilitando o RPM Fusion (free + nonfree)"
  run_cmd dnf -y install \
    "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${rel}.noarch.rpm" \
    "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${rel}.noarch.rpm" \
    || { warn "rpmfusion: falha ao habilitar o RPM Fusion"; return 1; }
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

# prepara_home — pais criados pelo install -D também precisam pertencer ao usuário.
# Não altera modos existentes nem percorre recursivamente arquivos pessoais.
prepara_home() {
  local usuario="$1" home grupo d
  home="$(user_home "${usuario}")"
  grupo="$(id -gn "${usuario}")"
  [[ -d ${home} ]] || { err "home de ${usuario} não encontrado"; return 1; }
  for d in .config .local .local/share .local/state; do
    # Não transfere ao usuário o dono de um destino arbitrário apontado por symlink.
    [[ ! -L ${home}/${d} ]] || { err "diretório XDG é symlink: ${home}/${d} — ajuste manual necessário"; return 1; }
    run_cmd mkdir -p "${home}/${d}"
    run_cmd chown -h "${usuario}:${grupo}" "${home}/${d}"
  done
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
