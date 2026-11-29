#!/usr/bin/env bash
# 25-devtools.sh — ferramentas de desenvolvimento (por usuário):
#   • compiladores básicos (gcc/g++/make) — necessários p/ linkar crates Rust
#   • kit CLI do dia a dia (rg, fd, bat, jq, delta, btop, direnv, strace,
#     hyperfine, shellcheck, tig, tmux, toolbox, uv)
#   • GitHub CLI (gh) — PRs, issues e releases pelo terminal
#   • Python do REPL (python3-ipykernel + python3-matplotlib)
#   • Rust via rustup (script oficial → ~/.cargo)
#   • Node.js via nvm (Node Version Manager → ~/.nvm) + npm
#   • pnpm e yarn (globais do Node)
#   • Git: configuração base (só preenche chaves ainda vazias)
#   • Agente de IA (--agents=pi|opencode|none) — opcional, com o agents-config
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
for p in gcc gcc-c++ make pkgconf-pkg-config; do
  run_cmd dnf -y "${DNFOPT}" install "${p}" || warn "dev: '${p}' indisponível — ignorado"
done

# ─── 1b. GitHub CLI ─────────────────────────────────────────────────────────
# Idempotente: se já existe, pula.
if command -v gh >/dev/null 2>&1; then
  ok "gh já instalado — pulando"
else
  run_cmd dnf -y "${DNFOPT}" install gh || warn "dev: 'gh' indisponível — ignorado"
fi

# ─── 1c. Kernel Python para o REPL do Zed ───────────────────────────────────
# O REPL do Zed roda Python via kernels Jupyter. O pacote do Fedora já traz o
# kernelspec do sistema; o 50-configs.sh instala o kernelspec "zed-python"
# (nome estável usado em ~/.config/zed/settings.json e nos notebooks).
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

# ─── 1d. Kit CLI do dia a dia ───────────────────────────────────────────────
# O que se usa a cada 5 minutos programando. Pacote ausente no repo vira aviso
# (lista no fim), não falha: nada aqui é indispensável para o desktop funcionar.
# uv: gerenciador de Python (substitui pipx/venv na prática); toolbox: ambiente
# Fedora isolado em contêiner, sem sujar o sistema.
DEV_CLI=(ripgrep fd-find bat jq git-delta btop direnv strace hyperfine
  shellcheck tig tmux toolbox uv)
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

# ─── 2. Rust (rustup) ───────────────────────────────────────────────────────
if [[ -x ${TU_HOME}/.cargo/bin/cargo ]]; then
  ok "Rust já instalado (rustup) — pulando"
else
  log "dev: Rust via rustup (script oficial: https://sh.rustup.rs)"
  run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "SHELL=${TU_SHELL}" \
    bash -c 'curl -fsSL --retry 2 https://sh.rustup.rs | sh -s -- -y' \
    || warn "dev: falha ao instalar o Rust"
fi

# ─── 3. nvm (Node Version Manager) ──────────────────────────────────────────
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

# ─── 5. Virtualização (KVM/QEMU + libvirt + virt-manager) ───────────────────
# Fluxo clássico do Fedora: grupo @virtualization, daemon habilitado no boot e
# o usuário no grupo libvirt (virt-manager gerencia as VMs sem senha; o grupo
# só passa a valer no PRÓXIMO login do usuário).
# Sem --setopt de weak deps AQUI: parte do suporte a VMs (ex.: edk2-ovmf para
# UEFI) pode chegar como weak dep do grupo.
run_cmd dnf -y install @virtualization \
  || warn "dev: falha ao instalar o grupo @virtualization — ignorado"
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
# instalação. A escolha define a BRANCH do agents-config: o repo instala o
# Pi na branch `pi` (pacote + skills + MCP) e o OpenCode na `main`
# (~/.config/opencode) — o sync.sh de cada branch faz o trabalho.
AGENTS_REPO="https://github.com/marcos2872/agents-config.git"
AGENTS_DIR="${TU_HOME}/.local/share/agents-config"
AGENTS_CHOICE="${AGENTS}"
if [[ ${AGENTS_CHOICE} == ask ]]; then
  AGENTS_CHOICE="$(pergunta_escolha 'Qual agente de IA instalar?' pi opencode nenhum)"
fi
case "${AGENTS_CHOICE}" in
  pi)
    AGENTS_BRANCH=pi
    if [[ -x ${TU_HOME}/.pi/agent/bin/pi ]] || command -v pi >/dev/null 2>&1; then
      ok "pi já instalado — pulando a instalação"
    else
      log "dev: pi (script oficial: https://pi.dev/install.sh; exige Node >= 22.19)"
      run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" "SHELL=${TU_SHELL}" \
        bash -c 'curl -fsSL https://pi.dev/install.sh | sh' \
        || warn "dev: falha ao instalar o pi"
    fi
    ;;
  opencode)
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
    AGENTS_BRANCH=''
    ;;
esac

# agents-config: mesmo repo, branch conforme o agente. Idempotente: se já está
# clonado, troca para a branch escolhida e atualiza; senão, clona.
if [[ -n ${AGENTS_BRANCH} ]]; then
  log "dev: agents-config (branch ${AGENTS_BRANCH})"
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: clonaria/atualizaria ${AGENTS_REPO} (${AGENTS_BRANCH}) em ${AGENTS_DIR} e rodaria ./sync.sh"
  elif [[ -d ${AGENTS_DIR}/.git ]]; then
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git -C "${AGENTS_DIR}" fetch origin \
      || warn "dev: falha no git fetch do agents-config"
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git -C "${AGENTS_DIR}" checkout "${AGENTS_BRANCH}" \
      || warn "dev: falha ao trocar o agents-config para a branch ${AGENTS_BRANCH}"
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git -C "${AGENTS_DIR}" pull --ff-only \
      || warn "dev: falha no git pull do agents-config (seguindo com a cópia local)"
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" bash "${AGENTS_DIR}/sync.sh" \
      || warn "dev: falha ao aplicar o sync.sh do agents-config"
  else
    run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" git clone \
      --branch "${AGENTS_BRANCH}" "${AGENTS_REPO}" "${AGENTS_DIR}" \
      && run_cmd runuser -u "${TU}" -- env "HOME=${TU_HOME}" bash "${AGENTS_DIR}/sync.sh" \
      || warn "dev: falha ao instalar o agents-config (clone/sync)"
  fi
fi

ok "dev tools prontos (gcc, kit CLI, gh, Python, Rust, Node/nvm, pnpm, yarn, git, KVM/libvirt)"
