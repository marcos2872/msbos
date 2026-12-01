#!/usr/bin/env bash
# tests/msbos-configuracoes-check.sh — autoteste do app de Configurações.
#
# O app expõe `--check`, que roda todos os backends (nmcli, bluetoothctl,
# pactl, tuned, noctalia, xdg-mime) sem abrir janela. Este teste garante que
# ele não quebra: o script precisa compilar e o autoteste precisa sair com 0.
#
# Não exige rede, root nem sessão gráfica; só os pacotes do próprio msbos.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

app="assets/bin/msbos-configuracoes"
[[ -f ${app} ]] || { echo "erro: ${app} ausente" >&2; exit 1; }

PYTHONPYCACHEPREFIX="$(mktemp -d)" python3 -m py_compile "${app}" || { echo "erro: ${app} não compila" >&2; exit 1; }

# O app é GTK4/libadwaita; num container sem python3-gobject o --check não
# roda. A compilação acima já vale como verificação nesse caso.
if ! python3 -c 'import gi; gi.require_version("Adw", "1")' 2>/dev/null; then
  echo "msbos-configuracoes-check: pulado — sem python3-gobject/gtk4/libadwaita"
  exit 0
fi

if ! saida="$(timeout 120 python3 "${app}" --check 2>&1)"; then
  echo "erro: --check falhou" >&2
  echo "${saida}" >&2
  exit 1
fi

for chave in "os-release" kernel niri noctalia tema paleta wifi bluetooth áudio atalhos; do
  if ! grep -q "^${chave} " <<<"${saida}"; then
    echo "erro: --check não reportou '${chave}'" >&2
    echo "${saida}" >&2
    exit 1
  fi
done

echo "msbos-configuracoes-check: OK — backends respondem"
