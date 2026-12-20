#!/usr/bin/env bash
# 25-devtools.sh — ferramentas de desenvolvimento (por usuário):
#   • compiladores básicos (gcc/g++/make) — necessários p/ linkar crates Rust
#   • kit CLI do dia a dia (rg, fd, bat, jq, delta, btop, direnv, strace,
#     hyperfine, shellcheck, tig, tmux, toolbox, uv)
#   • lazygit (TUI do git) — pacote do Fedora
#   • superfile (spf, gerenciador de arquivos no terminal) — release oficial
#     em /usr/local/bin
#   • zoxide (`z`) — navegação por diretórios frequentes; o superfile usa o
#     modal dele
#   • GitHub CLI (gh) — PRs, issues e releases pelo terminal
#   • Python do REPL (python3-ipykernel + python3-matplotlib)
#   • Rust via rustup (script oficial → ~/.cargo)
#   • Node.js via nvm (Node Version Manager → ~/.nvm) + npm
#   • pnpm e yarn (globais do Node)
#   • Git: configuração base (só preenche chaves ainda vazias)
#   • Agente de IA (--agents=pi|opencode|none) — opcional, com o pi-code-harness (pi) ou o agents-config (opencode)
#   • Virtualização: grupo @virtualization (KVM/QEMU + libvirt + virt-manager),
#     libvirtd no boot e o usuário no grupo libvirt (acesso sem senha)
# Idempotente: detecta o que já existe e pula.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"
require_fedora

TU="$(resolve_target_user)" || exit 1
TU_HOME="$(user_home "${TU}")"
TU_SHELL="$(getent passwd "${TU}" | cut -d: -f7)"
[[ -n ${TU_SHELL} ]] || TU_SHELL=/bin/bash
log "dev: usuário-alvo: ${TU} (${TU_HOME})"

DNFOPT='--setopt=install_weak_deps=0'

# ─── 1. Compiladores básicos ────────────────────────────────────────────────
# Os -devel de GUI (gtk3, fontconfig, freetype, wayland, xkbcommon, vulkan, X11,
# ALSA) entram aqui: sem eles nada que abre janela compila (winit, gtk-rs, wgpu).
if selecao_contem gcc; then
for p in gcc gcc-c++ make pkgconf-pkg-config \
  gtk3-devel fontconfig-devel freetype-devel wayland-devel \
  libxkbcommon-devel libxkbcommon-x11-devel vulkan-loader-devel \
  libX11-devel libXcursor-devel libXi-devel libxdo-devel alsa-lib-devel \
  pipewire-devel clang clang-devel clang-libs; do
  run_cmd dnf -y "${DNFOPT}" install "${p}" || warn "dev: '${p}' indisponível — ignorado"
done
fi  # gcc

# ─── 1a. CUDA toolkit ───────────────────────────────────────────────────────
# O asset aponta para o repo fedora44 da NVIDIA: o fedora45 existe mas publica
# só o DCGM, e os pacotes do toolkit não dependem da versão do Fedora.
if selecao_contem cuda; then
  install_file "yum.repos.d/cuda.repo" "/etc/yum.repos.d/msbos-cuda.repo"
  run_cmd dnf -y "${DNFOPT}" install cuda-toolkit \
    || warn "cuda: falha ao instalar o toolkit (repo da NVIDIA fora do ar?)"
fi  # cuda

# ─── 1b. GitHub CLI ─────────────────────────────────────────────────────────
# Idempotente: se já existe, pula.
if selecao_contem gh; then
if command -v gh >/dev/null 2>&1; then
  ok "gh já instalado — pulando"
else
  run_cmd dnf -y "${DNFOPT}" install gh || warn "dev: 'gh' indisponível — ignorado"
fi
fi  # gh

# ─── 1c. Kernel Python para o REPL do Zed ───────────────────────────────────
# O REPL do Zed roda Python via kernels Jupyter. O pacote do Fedora já traz o
# kernelspec do sistema; o 50-configs.sh instala o kernelspec "zed-python"
# (nome estável usado em ~/.config/zed/settings.json e nos notebooks).
if selecao_contem python; then
if rpm -q python3-ipykernel >/dev/null 2>&1; then
  ok "python3-ipykernel já instalado — pulando"
else
  run_cmd dnf -y "${DNFOPT}" install python3-ipykernel \
    || warn "dev: python3-ipykernel indisponível — REPL do Zed ficará sem kernel Python"
fi

# matplotlib: necessário para as células de gráfico do notebook de teste do Zed
# (o kernel do repo aponta para o python3 do sistema, não para um venv).
if rpm -q python3-matplotlib >/dev/null 2>&1; then
  ok "python3-matplotlib já instalado — pulando"
else
  run_cmd dnf -y "${DNFOPT}" install python3-matplotlib \
    || warn "dev: python3-matplotlib indisponível — gráficos no REPL ficarão sem matplotlib"
fi
fi  # python

# ─── 1d. Kit CLI do dia a dia ───────────────────────────────────────────────
# O que se usa a cada 5 minutos programando. Pacote ausente no repo vira aviso
# (lista no fim), não falha: nada aqui é indispensável para o desktop funcionar.
# toolbox: ambiente Fedora isolado em contêiner, sem sujar o sistema.
# (uv fica no item "python"; pg_dump/pg_restore no item "postgres".)
if selecao_contem kitcli; then
DEV_CLI=(ripgrep fd-find bat jq git-delta btop direnv zoxide strace hyperfine
  shellcheck tig tmux toolbox)
DEV_FALHAS=()
for p in "${DEV_CLI[@]}"; do
  if rpm -q "${p}" >/dev/null 2>&1; then
    continue
  fi
  run_cmd dnf -y "${DNFOPT}" install "${p}" \
    || { warn "dev: '${p}' indisponível — ignorado"; DEV_FALHAS+=("${p}"); }
done
if ((${#DEV_FALHAS[@]} > 0)); then
  warn "dev: ${#DEV_FALHAS[@]} pacote(s) do kit CLI não instalado(s): ${DEV_FALHAS[*]}"
else
  ok "kit CLI pronto (rg, fd, bat, jq, delta, btop, direnv, strace, hyperfine, shellcheck, tig, tmux, toolbox, uv)"
fi
fi  # kitcli

# ─── 1e. Lazygit (TUI do git) ───────────────────────────────────────────────
if selecao_contem lazygit; then
  if rpm -q lazygit >/dev/null 2>&1; then
    ok "lazygit já instalado — pulando"
  else
    run_cmd dnf -y "${DNFOPT}" install lazygit \
      || warn "dev: 'lazygit' indisponível — ignorado"
  fi
fi  # lazygit

# ─── 1f. Superfile (spf) ────────────────────────────────────────────────────
# Não está nos repos do Fedora: vem do tarball da release oficial, o mesmo que
# o install.sh do site baixa (aquele script chama sudo; aqui o binário é
# instalado direto em /usr/local/bin). Sem checksum publicado — a garantia é o
# HTTPS do GitHub, mesmo critério do instalador oficial.
# shortcut: só x86_64/aarch64 (é o que o projeto publica), revisar se mudar.
if selecao_contem superfile; then
  if command -v spf >/dev/null 2>&1; then
    ok "superfile (spf) já instalado — pulando"
  elif [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: baixaria a release do superfile (yorukot/superfile) e instalaria /usr/local/bin/spf"
  else
    case $(uname -m) in
      aarch64|arm64) SPF_ARCH=arm64 ;;
      *) SPF_ARCH=amd64 ;;
    esac
    SPF_VER="$(curl -fsSL --retry 2 --max-time 15 https://api.github.com/repos/yorukot/superfile/releases/latest 2>/dev/null \
      | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p' | head -n1 || true)"
    [[ -n ${SPF_VER} ]] || SPF_VER='1.6.1'   # fallback (última conhecida)
    SPF_TMP="$(mktemp -d)"
    log "dev: superfile v${SPF_VER} (release oficial, linux-${SPF_ARCH})"
    if curl -fsSL --retry 2 --max-time 300 \
         "https://github.com/yorukot/superfile/releases/download/v${SPF_VER}/superfile-linux-v${SPF_VER}-${SPF_ARCH}.tar.gz" \
         -o "${SPF_TMP}/spf.tar.gz" \
       && tar -xzf "${SPF_TMP}/spf.tar.gz" -C "${SPF_TMP}"; then
      run_cmd install -m 0755 "${SPF_TMP}/dist/superfile-linux-v${SPF_VER}-${SPF_ARCH}/spf" /usr/local/bin/spf \
        || warn "superfile: falha ao instalar o binário em /usr/local/bin"
    else
      warn "superfile: falha no download do tarball oficial"
    fi
    rm -rf "${SPF_TMP}"
  fi
fi  # superfile

# ─── 1g. zoxide (navegação por diretórios frequentes) ───────────────────────
# Já vem no kit CLI; aqui é o caso de quem desmarcou o kit e ficou com o
# superfile (o modal de zoxide dele depende do binário).
if selecao_contem kitcli || selecao_contem superfile; then
  if command -v zoxide >/dev/null 2>&1; then
    ok "zoxide já instalado — pulando"
  else
    run_cmd dnf -y "${DNFOPT}" install zoxide \
      || warn "dev: 'zoxide' indisponível — ignorado"
  fi
fi  # zoxide

# ─── 2. Rust (rustup) ───────────────────────────────────────────────────────
if selecao_contem rust; then
if [[ -x ${TU_HOME}/.cargo/bin/cargo ]]; then
  ok "Rust já instalado (rustup) — pulando"
else
  log "dev: Rust via rustup (script oficial: https://sh.rustup.rs)"
  run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "SHELL=${TU_SHELL}" \
    bash -c 'curl -fsSL --retry 2 https://sh.rustup.rs | sh -s -- -y' \
    || warn "dev: falha ao instalar o Rust"
fi
fi  # rust

# ─── 3. nvm (Node Version Manager) ──────────────────────────────────────────
if selecao_contem node; then
if [[ -s ${TU_HOME}/.nvm/nvm.sh ]]; then
  ok "nvm já instalado — pulando"
elif [[ ${DRY_RUN} == 1 ]]; then
  log "dry-run: instalaria o nvm (script oficial) em ${TU_HOME}/.nvm"
else
  log "dev: nvm (Node Version Manager) — script oficial"
  NVM_TAG="$(curl -fsSL --retry 2 --max-time 15 https://api.github.com/repos/nvm-sh/nvm/releases/latest 2>/dev/null \
    | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n1 || true)"
  [[ -n ${NVM_TAG} ]] || NVM_TAG='v0.40.8'   # fallback (última conhecida)
  # NVM_TAG passa via env (não por interpolação na string de comando)
  run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "SHELL=${TU_SHELL}" "NVM_TAG=${NVM_TAG}" \
    bash -c 'curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_TAG}/install.sh" | bash' \
    || warn "dev: falha ao instalar o nvm"
fi

# ─── 4. Node LTS + pnpm/yarn (dentro do nvm) ────────────────────────────────
if [[ ${DRY_RUN} == 1 ]]; then
  log "dry-run: instalaria Node LTS (nvm install --lts) + 'npm install -g pnpm yarn'"
elif [[ -s ${TU_HOME}/.nvm/nvm.sh ]]; then
  SETUP="$(mktemp)"
  cat > "${SETUP}" <<'EOS'
set -e
export NVM_DIR="$HOME/.nvm"
# shellcheck disable=SC1091
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
nvm install --lts
nvm alias default 'lts/*'
npm install -g pnpm yarn
EOS
  chmod 644 "${SETUP}"   # o script roda como o usuário-alvo
  run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "SHELL=${TU_SHELL}" bash "${SETUP}" \
    || warn "dev: falha ao preparar Node LTS/pnpm/yarn"
  rm -f "${SETUP}"
fi
fi  # node

# ─── 5. Virtualização (KVM/QEMU + libvirt + virt-manager) ───────────────────
# Fluxo clássico do Fedora: grupo @virtualization, daemon habilitado no boot e
# o usuário no grupo libvirt (virt-manager gerencia as VMs sem senha; o grupo
# só passa a valer no PRÓXIMO login do usuário).
# Sem --setopt de weak deps AQUI: parte do suporte a VMs (ex.: edk2-ovmf para
# UEFI) pode chegar como weak dep do grupo.
if selecao_contem virt; then
run_cmd dnf -y install @virtualization \
  || warn "dev: falha ao instalar o grupo @virtualization — ignorado"
# O grupo já traz o QEMU, mas nomear os pacotes deixa a intenção explícita e o
# diagnóstico simples (`rpm -q qemu-kvm`).
for p in qemu-kvm qemu-img virt-manager; do
  rpm -q "${p}" >/dev/null 2>&1 && continue
  run_cmd dnf -y "${DNFOPT}" install "${p}" || warn "dev: '${p}' indisponível — ignorado"
done
if rpm -q libvirt-daemon >/dev/null 2>&1; then
  run_cmd systemctl enable --now libvirtd \
    || warn "dev: falha ao habilitar/iniciar o libvirtd"
fi
if [[ -e /dev/kvm ]]; then
  log "dev: /dev/kvm presente — aceleração KVM disponível"
else
  warn "dev: /dev/kvm ausente (BIOS/virtualização aninhada?) — VMs rodariam sem aceleração"
fi
if id -nG "${TU}" 2>/dev/null | grep -qw libvirt; then
  ok "dev: ${TU} já está no grupo libvirt"
else
  if run_cmd usermod -aG libvirt "${TU}"; then
    ok "dev: ${TU} adicionado ao grupo libvirt (vale no próximo login)"
  else
    warn "dev: falha ao adicionar ${TU} ao grupo libvirt"
  fi
fi
fi  # virt

# ─── 6. Git: configuração base ──────────────────────────────────────────────
# Só PREENCHE chaves ainda vazias — nunca sobrescreve escolha do usuário.
# Delta só entra como pager se o pacote existir (senão o git quebra em todo diff).
git_cfg() {  # git_cfg <chave> <valor>
  local k="$1" v="$2"
  if runuser -u "${TU}" -- env "HOME=${TU_HOME}" git config --global --get "${k}" >/dev/null 2>&1; then
    return 0
  fi
  run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git config --global "${k}" "${v}" \
    || warn "dev: falha ao configurar git ${k}"
}
if [[ ${DRY_RUN} == 1 ]] || command -v git >/dev/null 2>&1; then
  git_cfg init.defaultBranch main
  git_cfg pull.rebase true
  git_cfg rebase.autoStash true
  git_cfg fetch.prune true
  git_cfg push.autoSetupRemote true
  git_cfg rerere.enabled true
  git_cfg merge.conflictstyle zdiff3
  if command -v delta >/dev/null 2>&1 || [[ ${DRY_RUN} == 1 ]]; then
    git_cfg core.pager delta
    git_cfg interactive.diffFilter 'delta --color-only'
    git_cfg delta.navigate true
    git_cfg delta.line-numbers true
  fi
  ok "git: configuração base aplicada (rebase no pull, prune, rerere, delta)"
fi

# ─── 7. Agente de IA (opcional) ─────────────────────────────────────────────
# Nenhum agente é instalado sem escolha explícita (--agents) ou resposta na
# instalação. O Pi usa o pi-code-harness (repo próprio); o OpenCode usa o
# agents-config na branch `main` (~/.config/opencode) — o sync.sh de cada repo
# faz o trabalho.
AGENTS_REPO=''
AGENTS_DIR=''
AGENTS_BRANCH=''
# Diretório do agente pi (o pacote do usuário é registrado no settings.json dele).
AGENT_DIR="${PI_CODING_AGENT_DIR:-${TU_HOME}/.pi/agent}"
AGENTS_CHOICE="${AGENTS}"
if [[ ${AGENTS_CHOICE} == ask ]]; then
  AGENTS_CHOICE="$(pergunta_escolha 'Qual agente de IA instalar?' pi opencode nenhum)"
fi
case "${AGENTS_CHOICE}" in
  pi)
    AGENTS_REPO="https://github.com/marcos2872/pi-code-harness.git"
    AGENTS_DIR="${TU_HOME}/.local/share/pi-code-harness"
    AGENTS_BRANCH=main
    if [[ -x ${TU_HOME}/.pi/agent/bin/pi ]] || command -v pi >/dev/null 2>&1; then
      ok "pi já instalado — pulando a instalação"
    else
      log "dev: pi (script oficial: https://pi.dev/install.sh; exige Node >= 22.19)"
      # O instalador do pi escolhe onde criar o executável varrendo o PATH de
      # quem roda: com o PATH do root (sem ~/.local/bin) ele cai no fallback
      # ~/.pi/agent/bin, que não está no PATH do zsh do usuário — e `pi` vira
      # "comando não encontrado". Com ~/.local/bin (já no .zshrc do msbos) na
      # frente, ele instala lá.
      run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "SHELL=${TU_SHELL}" \
        "PATH=${TU_HOME}/.local/bin:/usr/local/bin:/usr/bin:/bin" \
        bash -c 'curl -fsSL https://pi.dev/install.sh | sh' \
        || warn "dev: falha ao instalar o pi"
    fi
    # Instalação anterior deixou o binário só em ~/.pi/agent/bin: o symlink em
    # ~/.local/bin (que está no PATH) o torna alcançável sem reinstalar.
    if [[ -x ${TU_HOME}/.pi/agent/bin/pi && ! -e ${TU_HOME}/.local/bin/pi ]]; then
      run_cmd runuser -u "${TU}" -- mkdir -p "${TU_HOME}/.local/bin"
      run_cmd runuser -u "${TU}" -- ln -sfn "${TU_HOME}/.pi/agent/bin/pi" \
        "${TU_HOME}/.local/bin/pi"
      ok "dev: pi alcançável em ~/.local/bin/pi (symlink)"
    fi
    ;;
  opencode)
    AGENTS_REPO="https://github.com/marcos2872/agents-config.git"
    AGENTS_DIR="${TU_HOME}/.local/share/agents-config"
    AGENTS_BRANCH=main
    OC_LOCAL="$(runuser -u "${TU}" -- env "HOME=${TU_HOME}" bash -lc 'command -v opencode' 2>/dev/null || true)"
    if [[ -n ${OC_LOCAL} ]]; then
      ok "OpenCode já instalado (${OC_LOCAL}) — pulando a instalação"
    else
      log "dev: OpenCode v2 CLI (script oficial: https://opencode.ai/v2/install)"
      run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "SHELL=${TU_SHELL}" \
        bash -c 'curl -fsSL https://opencode.ai/v2/install | bash' \
        || warn "dev: falha ao instalar o OpenCode"
      OC_LOCAL="${TU_HOME}/.opencode/bin/opencode"
      if [[ ${DRY_RUN} == 1 ]]; then
        log "dry-run: criaria o symlink /usr/local/bin/opencode → ${OC_LOCAL}"
      elif [[ -x ${OC_LOCAL} ]]; then
        run_cmd ln -sf "${OC_LOCAL}" /usr/local/bin/opencode \
          || warn "dev: falha ao criar symlink /usr/local/bin/opencode"
      fi
    fi
    ;;
  *)
    log "dev: nenhum agente de IA instalado (use --agents=pi|opencode)"
    ;;
esac

# Repo do agente: o Pi usa o pi-code-harness (clone + npm install +
# scripts/sync.sh local); o OpenCode usa o agents-config (clone + sync.sh na
# raiz). Idempotente: se já está clonado, atualiza; se não, clona.
#
# Duas armadilhas do ambiente:
#   • o sync roda como o usuário-alvo com o PATH do root, que não tem os
#     binários dele — o `pi` mora em ~/.local/bin e em ~/.pi/agent/bin, e o
#     `sync.sh` aborta sem `pi` (ou sem `node`, que é o interpretador dele:
#     "env: 'node': Arquivo ou diretório inexistente");
#   • se o pi JÁ tem o repo do harness registrado como pacote, o checkout dele
#     é o dono. Clonar uma segunda cópia registra dois pacotes iguais e o
#     startup do pi vira uma lista de colisões de skill/prompt/extensão.
NODE_BIN=''
for _d in "${TU_HOME}"/.nvm/versions/node/*/bin; do
  [[ -d ${_d} ]] && NODE_BIN="${_d}"
done
AGENTS_PATH="${TU_HOME}/.local/bin:${TU_HOME}/.pi/agent/bin:${TU_HOME}/.opencode/bin:${TU_HOME}/.cargo/bin"
[[ -n ${NODE_BIN} ]] && AGENTS_PATH="${NODE_BIN}:${AGENTS_PATH}"
AGENTS_PATH="${AGENTS_PATH}:/usr/local/bin:/usr/bin:/bin"

# pacotes_pi — strings do array "packages" do settings.json do pi. O pi guarda o
# caminho como foi registrado (relativo ao diretório do agente).
pacotes_pi() {
  [[ -r ${AGENT_DIR}/settings.json ]] || return 0
  awk '
    {
      if (!dentro) {
        if ($0 ~ /"packages"[[:space:]]*:[[:space:]]*\[/) {
          linha = $0
          sub(/.*"packages"[[:space:]]*:[[:space:]]*\[/, "", linha)
          dentro = 1
        } else {
          next
        }
      } else {
        linha = $0
      }
      while (match(linha, /"[^"]*"/)) {
        print substr(linha, RSTART + 1, RLENGTH - 2)
        linha = substr(linha, RSTART + RLENGTH)
      }
      if (linha ~ /\]/) exit
    }
  ' "${AGENT_DIR}/settings.json"
}

# checkout_do_agente <entrada> — caminho absoluto, se a entrada do
# settings.json for um checkout do repo do agente escolhido.
checkout_do_agente() {
  local entrada="$1" cam url
  case "${entrada}" in npm:*|git:*|'') return 1 ;; esac
  cam="${entrada}"
  [[ ${cam} == /* ]] || cam="${AGENT_DIR}/${cam}"
  cam="$(cd "${cam}" 2>/dev/null && pwd -P)" || return 1
  [[ -d ${cam}/.git ]] || return 1
  url="$(git -C "${cam}" remote get-url origin 2>/dev/null || true)"
  case "${url}" in
    *marcos2872/pi-code-harness*)
      [[ ${AGENTS_CHOICE} == pi ]] && echo "${cam}" ;;
    *marcos2872/agents-config*)
      [[ ${AGENTS_CHOICE} == opencode ]] && echo "${cam}" ;;
    *) return 1 ;;
  esac
}

if [[ -n ${AGENTS_BRANCH} ]]; then
  # 1) quem já tem o repo registrado no pi?
  AGENTS_CHECKOUT=''
  DUPLICATA_NOSSA=0
  while IFS= read -r _entrada; do
    _cam="$(checkout_do_agente "${_entrada}")" || continue
    if [[ ${_cam} == "${AGENTS_DIR}" ]]; then
      DUPLICATA_NOSSA=1
      continue
    fi
    AGENTS_CHECKOUT="${_cam}"
    break
  done < <(pacotes_pi)

  if [[ -n ${AGENTS_CHECKOUT} ]]; then
    log "dev: ${AGENTS_CHOICE} já registrado no pi em ${AGENTS_CHECKOUT} — não instalo uma segunda cópia"
    # Cópia nossa registrada junto com a do usuário = colisão no startup do pi.
    # Só o REGISTRO sai; o clone continua no disco (serve de cache).
    if ((DUPLICATA_NOSSA)); then
      _rel="${AGENTS_DIR#"${TU_HOME}"/}"
      if [[ ${_rel} == "${AGENTS_DIR}" ]]; then
        _dup="${AGENTS_DIR}"
      else
        _dup="../../${_rel}"
      fi
      if [[ ${DRY_RUN} == 1 ]]; then
        log "dry-run: removeria o registro duplicado '${_dup}' do pi"
      elif run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "PATH=${AGENTS_PATH}" \
             pi remove "${_dup}" >/dev/null 2>&1; then
        ok "pi: registro duplicado do ${AGENTS_CHOICE} removido (o clone fica como cache)"
      else
        warn "pi: não consegui remover o registro duplicado — rode: pi remove ${_dup}"
      fi
    fi
    # Não trocamos a branch de um checkout de trabalho do usuário: só usamos a
    # cópia se ela já estiver na branch pedida.
    _branch_atual="$(git -C "${AGENTS_CHECKOUT}" branch --show-current 2>/dev/null || true)"
    if [[ ${_branch_atual} != "${AGENTS_BRANCH}" ]]; then
      warn "dev: esse checkout está na branch '${_branch_atual:-?}' e o msbos usa '${AGENTS_BRANCH}' — sync não executado (sua branch não é trocada)"
      AGENTS_BRANCH=''
    else
      AGENTS_DIR="${AGENTS_CHECKOUT}"
    fi
  fi
fi

sincronizar_agente() {
  if [[ ${AGENTS_CHOICE} == pi ]]; then
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "PATH=${AGENTS_PATH}" \
      npm --prefix "${AGENTS_DIR}" install --omit=dev --no-audit --no-fund \
      || warn "dev: falha ao instalar as dependências do pi-code-harness"
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "PATH=${AGENTS_PATH}" \
      "AGENT_DIR=${AGENT_DIR}" "PI_BIN=pi" \
      bash "${AGENTS_DIR}/scripts/sync.sh" local \
      || warn "dev: falha ao aplicar o scripts/sync.sh do pi-code-harness"
  else
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "PATH=${AGENTS_PATH}" \
      bash "${AGENTS_DIR}/sync.sh" \
      || warn "dev: falha ao aplicar o sync.sh do agents-config"
  fi
}

if [[ -n ${AGENTS_BRANCH} ]]; then
  log "dev: ${AGENTS_CHOICE} (${AGENTS_REPO}, branch ${AGENTS_BRANCH})"
  if [[ ${DRY_RUN} == 1 ]]; then
    if [[ ${AGENTS_CHOICE} == pi ]]; then
      log "dry-run: clonaria/atualizaria ${AGENTS_REPO} em ${AGENTS_DIR}, rodaria npm install e scripts/sync.sh local"
    else
      log "dry-run: clonaria/atualizaria ${AGENTS_REPO} (${AGENTS_BRANCH}) em ${AGENTS_DIR} e rodaria ./sync.sh"
    fi
  elif [[ -d ${AGENTS_DIR}/.git ]]; then
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git -C "${AGENTS_DIR}" fetch origin \
      || warn "dev: falha no git fetch do ${AGENTS_CHOICE}"
    if ! runuser -u "${TU}" -- env "HOME=${TU_HOME}" \
         git -C "${AGENTS_DIR}" rev-parse --verify --quiet "origin/${AGENTS_BRANCH}" >/dev/null 2>&1; then
      warn "dev: a branch '${AGENTS_BRANCH}' não existe em ${AGENTS_REPO} — usando a cópia local"
    fi
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git -C "${AGENTS_DIR}" checkout "${AGENTS_BRANCH}" \
      || warn "dev: falha ao trocar o ${AGENTS_CHOICE} para a branch ${AGENTS_BRANCH}"
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git -C "${AGENTS_DIR}" pull --ff-only \
      || warn "dev: falha no git pull do ${AGENTS_CHOICE} (seguindo com a cópia local)"
    sincronizar_agente
  elif run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git clone \
         --branch "${AGENTS_BRANCH}" "${AGENTS_REPO}" "${AGENTS_DIR}"; then
    sincronizar_agente
  else
    warn "dev: falha ao instalar o ${AGENTS_CHOICE} (clone)"
  fi
fi

# ─── 8. Banco de dados: cliente PostgreSQL ──────────────────────────────────
# pg_dump/pg_restore/psql vêm no pacote postgresql (não é o servidor). O
# DataGrip usa esses binários para exportar/restaurar dumps.
if selecao_contem postgres; then
  if rpm -q postgresql >/dev/null 2>&1; then
    ok "cliente PostgreSQL já instalado — pulando"
  else
    for p in postgresql postgresql-contrib; do
      run_cmd dnf -y "${DNFOPT}" install "${p}" \
        || warn "dev: '${p}' indisponível — pg_dump/pg_restore podem faltar"
    done
  fi
fi  # postgres

# ─── 9. CLIs de nuvem ───────────────────────────────────────────────────────
if selecao_contem azcli; then
  if command -v az >/dev/null 2>&1; then
    ok "Azure CLI já instalada — pulando"
  else
    run_cmd dnf -y "${DNFOPT}" install azure-cli \
      || warn "dev: azure-cli indisponível — instale depois com 'dnf install azure-cli'"
  fi
fi  # azcli

# AWS CLI v2 não está nos repos do Fedora (o pacote 'aws' é outra coisa): vem do
# zip oficial da AWS. Limite conhecido: a AWS não publica checksum do zip, então
# a garantia é o HTTPS da origem (mesmo critério do instalador oficial).
if selecao_contem awscli; then
  if command -v aws >/dev/null 2>&1; then
    ok "AWS CLI já instalada — pulando"
  elif [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: baixaria https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip e rodaria ./aws/install"
  elif ! command -v unzip >/dev/null 2>&1; then
    warn "AWS CLI: unzip ausente — instale 'unzip' e rode a etapa de novo"
  else
    AWS_TMP="$(mktemp -d)"
    log "dev: AWS CLI v2 (instalador oficial da AWS)"
    if curl -fsSL --retry 2 --max-time 300 \
         https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o "${AWS_TMP}/awscli.zip" \
       && unzip -q "${AWS_TMP}/awscli.zip" -d "${AWS_TMP}"; then
      run_cmd "${AWS_TMP}/aws/install" --update \
        || warn "AWS CLI: falha no instalador oficial"
    else
      warn "AWS CLI: falha no download do zip oficial"
    fi
    rm -rf "${AWS_TMP}"
  fi
fi  # awscli

# ─── 9b. Terraform (HashiCorp) ──────────────────────────────────────────────
# O Fedora parou de empacotar o terraform quando a licença virou BUSL (o fork
# aberto, opentofu, está no Fedora — mas não é o mesmo binário). O pacote vive
# só no repo oficial da HashiCorp, declarado como asset com includepkgs, mesmo
# padrão do Terra e dos COPRs: o repo não pode substituir pacote do Fedora.
if selecao_contem terraform; then
  if command -v terraform >/dev/null 2>&1; then
    ok "Terraform já instalado — pulando"
  else
    install_file "yum.repos.d/hashicorp.repo" "/etc/yum.repos.d/msbos-hashicorp.repo"
    run_cmd dnf -y "${DNFOPT}" install terraform \
      || warn "dev: terraform indisponível no repo da HashiCorp — instale depois"
  fi
fi  # terraform

# ─── 10. DataGrip (JetBrains) ───────────────────────────────────────────────
# Não há pacote do Fedora nem flatpak oficial: baixamos o tarball da release
# atual em /opt/datagrip (o updater do próprio DataGrip cuida das próximas) e
# registramos o .desktop. A licença é da conta JetBrains do usuário — o msbos só
# instala o programa.
if selecao_contem datagrip; then
  DG_DIR='/opt/datagrip'
  DG_URL='https://data.services.jetbrains.com/products/download?code=DG&platform=linux&type=release'
  if [[ -x ${DG_DIR}/bin/datagrip.sh ]]; then
    ok "DataGrip já instalado em ${DG_DIR} — pulando"
  elif [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: baixaria a release atual do DataGrip e extrairia em ${DG_DIR} (com .desktop)"
  else
    DG_TMP="$(mktemp -d)"
    log "dev: DataGrip (tarball oficial do JetBrains)"
    if curl -fsSL --retry 2 --max-time 900 "${DG_URL}" -o "${DG_TMP}/dg.tar.gz"; then
      run_cmd install -d -m 0755 "${DG_DIR}"
      if run_cmd tar -xzf "${DG_TMP}/dg.tar.gz" -C "${DG_DIR}" --strip-components=1; then
        run_cmd ln -sf "${DG_DIR}/bin/datagrip.sh" /usr/local/bin/datagrip
        install_file "applications/datagrip.desktop" "/usr/share/applications/datagrip.desktop"
        ok "DataGrip instalado (licença via conta JetBrains)"
      else
        warn "DataGrip: falha ao extrair o tarball"
      fi
    else
      warn "DataGrip: falha no download (data.services.jetbrains.com)"
    fi
    rm -rf "${DG_TMP}"
  fi
fi  # datagrip

# ─── 11. Editores (itens "zed" e "vscode" da seleção) ───────────────────────
# Nenhum editor gráfico é instalado sem escolha: o minimal traz o terminal e o
# KWrite (MIME de texto). Quem quiser Zed ou VS Code marca na tela.
if selecao_contem zed; then
  ZED_BIN="${TU_HOME}/.local/bin/zed"
  if [[ -x ${ZED_BIN} ]]; then
    ok "Zed já instalado — pulando"
  else
    log "dev: Zed (script oficial: https://zed.dev/install.sh)"
    # run_cmd com o script interno entre aspas simples: nada é interpolado pelo
    # shell de fora (só as variáveis passadas via env).
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "SHELL=${TU_SHELL}" \
      bash -c 'curl -fsSL https://zed.dev/install.sh | sh' \
      || warn "Zed: falha na instalação pelo script oficial"
  fi
  # O instalador oficial instala em ~/.local/bin, fora do PATH de sessões
  # gráficas (niri); o symlink garante o comando no Super+E e em qualquer shell.
  # Só cria se o binário existir: um link pendente em /usr/local/bin esconde a
  # falha do instalador e confunde o diagnóstico.
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: criaria o symlink /usr/local/bin/zed → ${ZED_BIN} (se o binário existir)"
  elif [[ -x ${ZED_BIN} ]]; then
    run_cmd ln -sf "${ZED_BIN}" /usr/local/bin/zed \
      || warn "Zed: falha ao criar symlink em /usr/local/bin"
  else
    warn "Zed: binário ausente em ${ZED_BIN} — symlink /usr/local/bin/zed não criado"
  fi
fi  # zed

if selecao_contem vscode; then
  if rpm -q code >/dev/null 2>&1; then
    ok "VS Code já instalado — pulando"
  else
    log "dev: VS Code (repo oficial da Microsoft)"
    install_file "yum.repos.d/vscode.repo" "/etc/yum.repos.d/msbos-vscode.repo"
    run_cmd dnf -y "${DNFOPT}" install code \
      || warn "VS Code: falha na instalação (repo da Microsoft indisponível?)"
  fi
fi  # vscode

ok "dev tools prontos (o que foi marcado na seleção: kit CLI, gcc, Rust, Node, Python, gh, contêineres, virtualização, editores)"
