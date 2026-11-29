#!/usr/bin/env bash
# tests/noctalia-settings-guard.sh — o reparo do settings.toml do Noctalia só
# pode disparar no layout de barra ANTIGO.
#
# O asset cita `capsule_group` num comentário; um padrão pela palavra solta
# reinstalaria o arquivo em toda execução e apagaria a personalização da GUI.
# O padrão é lido do próprio 50-configs.sh (fonte única), então afrouxá-lo lá
# quebra aqui.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

pat="$(sed -n "s/^[[:space:]]*NOCT_MARCA_ANTIGA='\(.*\)'$/\1/p" scripts/50-configs.sh)"
if [[ -z ${pat} ]]; then
  echo "erro: NOCT_MARCA_ANTIGA não encontrado em scripts/50-configs.sh" >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
fail=0

# 1) O asset instalado (layout atual, com o nome só em comentário) não pode casar.
if grep -nE "${pat}" assets/noctalia/settings.toml >&2; then
  echo "erro: o padrão do reparo casa com assets/noctalia/settings.toml" >&2
  fail=1
fi

# 2) O layout antigo precisa casar — nas duas grafias possíveis da tabela.
for tabela in '[[bar.default.capsule_group]]' '[bar.default.capsule_group]'; do
  printf '[bar.default]\n  %s\n    cpu = true\n' "${tabela}" >"${tmp}/antigo.toml"
  if ! grep -qE "${pat}" "${tmp}/antigo.toml"; then
    echo "erro: o padrão do reparo não casa com ${tabela}" >&2
    fail=1
  fi
done

# 3) Só o nome, sem ser a chave (comentário/valor), não pode casar.
printf '# antigo grupo capsule_group\nnome = "capsule_group"\n' >"${tmp}/solto.toml"
if grep -nE "${pat}" "${tmp}/solto.toml" >&2; then
  echo "erro: o padrão do reparo casa com a palavra solta" >&2
  fail=1
fi

((fail == 0)) || exit 1
echo "noctalia-settings-guard: OK — o reparo só casa com o layout antigo"
