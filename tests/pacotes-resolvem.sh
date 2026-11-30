#!/usr/bin/env bash
# pacotes-resolvem.sh — os pacotes do 20-stack.sh existem e se resolvem juntos?
#
# O --dry-run não consulta o dnf: um pacote renomeado ou um conflito só
# apareceria como aviso na máquina do usuário. Aqui extraímos as listas do
# 20-stack.sh e pedimos ao dnf uma transação com --assumeno (resolve tudo,
# não instala nada), com install_weak_deps=0 como na instalação real.
# Como root, adiciona antes o COPR do ghostty; sem root, o ghostty fica de fora.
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
    }' "${STACK}"
}

pkgs=()
for n in CORE UTILS APPS_GNOME TERM_PKGS; do
  read -ra itens <<<"$(lista "${n}")"
  ((${#itens[@]} > 0)) || { echo "erro: lista ${n} não encontrada em ${STACK}" >&2; exit 1; }
  pkgs+=("${itens[@]}")
done

if [[ ${EUID} -eq 0 ]]; then
  cp "${ROOT}/assets/yum.repos.d/copr-ghostty.repo" /etc/yum.repos.d/msbos-copr-ghostty.repo
else
  echo "aviso: sem root — o COPR não é adicionado e o ghostty fica fora da checagem"
  for i in "${!pkgs[@]}"; do [[ ${pkgs[i]} == ghostty ]] && unset 'pkgs[i]'; done
fi

echo "checando ${#pkgs[@]} pacotes: ${pkgs[*]}"
saida="$(LC_ALL=C dnf install --assumeno --setopt=install_weak_deps=0 "${pkgs[@]}" 2>&1 || true)"
# --assumeno sempre sai com 1; o que separa sucesso de falha é a mensagem
if grep -qE 'Operation aborted|Nothing to do' <<<"${saida}" \
   && ! grep -qE 'No match for argument|Problem' <<<"${saida}"; then
  echo "pacotes-resolvem: OK"
else
  printf '%s\n' "${saida}" | grep -E 'No match|Problem|conflict|nothing provides|^ *-' >&2 || printf '%s\n' "${saida}" >&2
  echo "pacotes-resolvem: FALHOU" >&2
  exit 1
fi
