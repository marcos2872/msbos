#!/usr/bin/env bash
# pacotes-resolvem.sh — pacotes Fedora das etapas 10/20/25 resolvem juntos?
#
# O --dry-run não consulta o dnf: um pacote renomeado ou um conflito só
# apareceria como aviso na máquina do usuário. Aqui extraímos as listas do
# 20-stack.sh e pedimos ao dnf uma transação com --assumeno (resolve tudo,
# não instala nada), com install_weak_deps=0 como na instalação real.
# Como root, adiciona antes os repos de terceiro (COPRs e HashiCorp); sem root,
# eles ficam de fora.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STACK="${ROOT}/scripts/20-stack.sh"

# extrai NOME=( ... ) do script, sem comentários (shortcut: só listas literais
# de uma palavra por pacote; uma lista montada com variável precisa vir à mão)
lista() {
  awk -v n="$1" '
    $0 ~ "^" n "=\\(" { dentro = 1; sub("^" n "=\\(", "") }
    dentro {
      sub(/#.*/, "")
      fim = sub(/\).*/, "")
      printf "%s ", $0
      if (fim) exit
    }' "${2:-${STACK}}"
}

pkgs=()
for n in CORE UTILS APPS_GNOME TERM_PKGS; do
  read -ra itens <<<"$(lista "${n}")"
  ((${#itens[@]} > 0)) || { echo "erro: lista ${n} não encontrada em ${STACK}" >&2; exit 1; }
  pkgs+=("${itens[@]}")
done

read -ra itens <<<"$(lista DEV_CLI "${ROOT}/scripts/25-devtools.sh")"
(("${#itens[@]}" > 0)) || { echo "erro: DEV_CLI ausente" >&2; exit 1; }
pkgs+=("${itens[@]}")
# Literais fora dos arrays: cobertura independente do hardware do runner.
# Terceiros ficam fora; lazydocker tem fallback de release e não existe no Fedora.
pkgs+=(bluez cups cups-filters avahi tuned-ppd foot podman-docker docker-compose malcontent
  iwlwifi-mvm-firmware iwlwifi-mld-firmware iwlwifi-dvm-firmware iwlbluetooth-firmware
  mesa-dri-drivers microcode_ctl amd-ucode-firmware libva-intel-media-driver
  gcc gcc-c++ make pkgconf-pkg-config
  gtk3-devel fontconfig-devel freetype-devel wayland-devel libxkbcommon-devel
  libxkbcommon-x11-devel vulkan-loader-devel libX11-devel libXcursor-devel
  libXi-devel libxdo-devel alsa-lib-devel pipewire-devel clang clang-devel clang-libs
  gh lazygit python3-ipykernel python3-matplotlib
  postgresql postgresql-contrib azure-cli qemu-kvm qemu-img virt-manager)

# O ghostty é terceiro (COPR scottames) e o instalador o trata como tolerante:
# avisa e cai no foot. Aqui sai da lista estrita e ganha checagem própria só
# como aviso — uma queda do COPR não pode deixar a CI vermelha num PR que não
# tem relação com o terminal.
for i in "${!pkgs[@]}"; do
  [[ ${pkgs[i]} == ghostty ]] && unset 'pkgs[i]'
done

if [[ ${EUID} -eq 0 ]]; then
  # Terceiros (COPRs e HashiCorp): o instalador os trata como tolerantes (avisa
  # e segue), então aqui também só avisam. pkg:asset — o asset casa com o nome
  # que o instalador usa em /etc/yum.repos.d/msbos-<asset>.repo.
  for par in ghostty:copr-ghostty linuxtoys:copr-linuxtoys terraform:hashicorp; do
    pkg="${par%%:*}"
    repo="${par##*:}"
    cp "${ROOT}/assets/yum.repos.d/${repo}.repo" "/etc/yum.repos.d/msbos-${repo}.repo"
    if LC_ALL=C dnf install --assumeno --setopt=install_weak_deps=0 "${pkg}" >/dev/null 2>&1; then
      echo "${pkg} (terceiro): OK"
    else
      echo "aviso: ${pkg} não resolveu no repo de terceiro (não falha a CI)"
    fi
  done
else
  echo "aviso: sem root — os repos de terceiro (ghostty, linuxtoys, terraform) não entram e a checagem deles fica de fora"
fi

echo "checando ${#pkgs[@]} pacotes: ${pkgs[*]}"
saida="$(LC_ALL=C dnf install --assumeno --setopt=install_weak_deps=0 "${pkgs[@]}" 2>&1 || true)"
# Transação recusada sai com 1; pacotes já presentes podem sair com 0.
if grep -qE 'Operation aborted|Nothing to do' <<<"${saida}" \
   && ! grep -qE 'No match for argument|Problem' <<<"${saida}"; then
  echo "pacotes-resolvem: OK"
else
  printf '%s\n' "${saida}" | grep -E 'No match|Problem|conflict|nothing provides|^ *-' >&2 || printf '%s\n' "${saida}" >&2
  echo "pacotes-resolvem: FALHOU" >&2
  exit 1
fi
