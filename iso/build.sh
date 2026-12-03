#!/usr/bin/env bash
# msbos — ISO de instalação: netinst do Fedora + kickstart do msbos.
#
# A ISO é o netinst oficial do Fedora Everything com um kickstart embutido: o
# mkksiso (lorax) põe o ks na raiz da ISO e acrescenta `inst.ks=` ao cmdline. O
# Anaconda continua sendo o do Fedora — assinado, Secure Boot intacto — e para
# no hub com idioma, teclado, fuso e rede prontos; só o destino do disco e a
# criação do usuário ficam para quem instala. É o único jeito de ninguém apagar
# o disco errado nem terminar sem senha.
#
# O msbos não é copiado para dentro da ISO: o %post do kickstart baixa o
# bootstrap.sh do GitHub e arma o serviço de primeiro boot (mesmo caminho de
# kickstart/msbos-firstboot.ks). A instalação de verdade (dnf, configuração)
# roda no primeiro boot, com systemd no ar — nunca no %post, que roda em chroot
# sem PID 1.
#
# Uso:
#   sudo bash iso/build.sh              # baixa o netinst e gera a ISO
#   bash iso/build.sh --dry-run         # renderiza e valida o ks, sem rede
#   sudo bash iso/build.sh --iso ~/Fedora-Everything-netinst-x86_64-45-1.4.iso
#
# Requisitos: lorax (mkksiso), pykickstart (ksvalidator), curl, sha256sum.
# A ISO gerada não é assinada por nós: o shim/grub do netinst seguem assinados,
# então Secure Boot continua bootando — mas o kickstart em si não é verificável.

set -euo pipefail
# shellcheck source=../lib/common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"

readonly REPO_PADRAO='marcos2872/msbos'
readonly REF_PADRAO='main'
readonly AGENTS_PADRAO='pi'
# Seleção fixa da ISO (aprovada): o usuário não escolhe nada no primeiro boot.
# Vale tanto para o boot.ks quanto para a conferência de ids em valida_with.
readonly WITH_PADRAO='brave,print,sshorch,kitcli,gcc,rust,node,python,gh,postgres,azcli,containers,terraform,virt,zed'

# Pacotes que só existem em repo de terceiro (COPR/Terra/Brave/HashiCorp). No
# modo offline eles vêm do repo local da ISO; no online, o Anaconda não os
# instala e o primeiro boot cuida deles depois de habilitar os repos.
readonly PKGS_EXTRA='ghostty linuxtoys noctalia-greeter brave-browser terraform'
readonly REPO_BRAVE='https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo'

# Pacotes da seleção fixa que existem no Fedora (os de terceiro ficam de fora
# desta lista: sem os repos do msbos o Anaconda não os resolveria).
readonly PKGS_SELECAO='bluez cups cups-filters avahi tuned-ppd foot podman-docker malcontent
  iwlwifi-mvm-firmware iwlwifi-mld-firmware iwlwifi-dvm-firmware iwlbluetooth-firmware
  mesa-dri-drivers microcode_ctl amd-ucode-firmware libva-intel-media-driver
  gcc gcc-c++ make pkgconf-pkg-config gh python3-ipykernel python3-matplotlib
  postgresql postgresql-contrib azure-cli qemu-kvm qemu-img virt-manager'

# Nunca entram no %packages: só existem depois que o msbos habilita os repos de
# terceiro (e o Anaconda instala antes disso).
readonly PKGS_TERCEIROS='ghostty noctalia-greeter'

RELEASE=45
WITH="${WITH_PADRAO}"
AGENTS="${AGENTS_PADRAO}"
REF="${REF_PADRAO}"
REPO="${REPO_PADRAO}"
NETINST=''
OUT="${MSBOS_ROOT}/iso/out"
WORK="${MSBOS_ROOT}/iso/work"
OFFLINE=0
LANG_ALVO='pt_BR.UTF-8'
KEYMAP='br-abnt2'
XLAYOUT='br'
TIMEZONE='America/Sao_Paulo'
HOSTNAME_ALVO='msbos'

uso() {
  # cabeçalho do próprio script: comentários a partir da linha 2 até o primeiro
  # código (as opções ficam num heredoc abaixo)
  awk 'NR > 1 && /^#/ { print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" \
    | sed 's/^#[[:space:]]*//'
  cat <<'EOF'

Opções:
  --release N      release do Fedora (padrão: 45)
  --with CSV|all|none   ids do catálogo a fixar (padrão: a seleção aprovada)
  --agents X       pi|opencode|none (padrão: pi)
  --ref REF        ref do msbos no GitHub (padrão: main)
  --repo OWNER/R   repositório do msbos (padrão: marcos2872/msbos)
  --iso PATH       netinst local (não baixa; sem conferência de checksum)
  --out DIR        destino da ISO e do .sha256 (padrão: iso/out)
  --work DIR       cache do netinst e do ks (padrão: iso/work)
  --offline        embute um repo local com todos os RPMs (ISO sem rede)
  --dry-run        renderiza e valida o kickstart; não baixa e não gera a ISO
  -h, --help       esta ajuda
EOF
}

while (($# > 0)); do
  case "$1" in
    --release) RELEASE="${2:?--release exige um valor}"; shift 2 ;;
    --with) WITH="${2:?--with exige um valor}"; shift 2 ;;
    --agents) AGENTS="${2:?--agents exige um valor}"; shift 2 ;;
    --ref) REF="${2:?--ref exige um valor}"; shift 2 ;;
    --repo) REPO="${2:?--repo exige um valor}"; shift 2 ;;
    --iso) NETINST="${2:?--iso exige um caminho}"; shift 2 ;;
    --out) OUT="${2:?--out exige um caminho}"; shift 2 ;;
    --work) WORK="${2:?--work exige um caminho}"; shift 2 ;;
    --offline) OFFLINE=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h | --help) uso; exit 0 ;;
    *) err "opção desconhecida: $1 (use --help)"; exit 2 ;;
  esac
done

((RELEASE > 0)) || { err "--release precisa ser numérico: ${RELEASE}"; exit 2; }
case "${AGENTS}" in
  pi | opencode | none) ;;
  *) err "--agents aceita pi|opencode|none: ${AGENTS}"; exit 2 ;;
esac

# valida_with — confere os ids contra o catálogo antes de gerar uma ISO que só
# falharia no primeiro boot (o install.sh recusa id desconhecido).
valida_with() {
  local csv="$1" id linha achou
  case "${csv}" in
    none | all) return 0 ;;
  esac
  local -a ids=()
  IFS=',' read -ra ids <<<"${csv}"
  ((${#ids[@]} > 0)) || { err "--with vazio (use none para desligar tudo)"; return 1; }
  for id in "${ids[@]}"; do
    [[ -n ${id} ]] || { err "--with tem item vazio (vírgula sobrando?): ${csv}"; return 1; }
    achou=0
    for linha in "${MSBOS_CATALOGO[@]}"; do
      if [[ ${linha%%|*} == "${id}" ]]; then
        achou=1
        break
      fi
    done
    ((achou == 1)) || { err "id desconhecido em --with: ${id} (catálogo em lib/common.sh)"; return 1; }
  done
}

# checa_ferramentas — o build precisa de mkksiso (lorax) e o dry-run de
# ksvalidator (pykickstart); avisar cedo evita baixar 1,3 GB para nada.
checa_ferramentas() {
  local faltam=() cmd
  for cmd in curl sha256sum; do
    command -v "${cmd}" >/dev/null 2>&1 || faltam+=("${cmd}")
  done
  command -v ksvalidator >/dev/null 2>&1 || faltam+=("ksvalidator(pykickstart)")
  if [[ ${DRY_RUN} == 0 ]]; then
    command -v mkksiso >/dev/null 2>&1 || faltam+=("mkksiso(lorax)")
  fi
  ((${#faltam[@]} == 0)) && return 0
  if [[ ${DRY_RUN} == 1 ]]; then
    warn "faltam ferramentas: ${faltam[*]} — o dry-run segue com o que der"
    return 0
  fi
  err "faltam ferramentas: ${faltam[*]} — dnf install lorax pykickstart"
  return 1
}

# baixa_netinst — pega o nome e o sha256 no CHECKSUM oficial da release, baixa
# a ISO (cache no WORK) e confere. Nada de URL montada de cabeça: o compose
# number (45-1.4, 45-1.5…) muda entre releases e dentro da mesma release.
baixa_netinst() {
  local base checksum_nome destino iso_nome sha_esperado
  # o CHECKSUM é gravado aqui e o ks também: o diretório precisa existir antes
  # de qualquer download (a primeira execução real falhava com curl 23).
  install -d -m 0755 "${WORK}"
  base="https://download.fedoraproject.org/pub/fedora/linux/releases/${RELEASE}/Everything/x86_64/iso"
  log "procurando o netinst do Fedora ${RELEASE} em ${base}"
  checksum_nome="$(curl -fsSL --retry 3 --max-time 120 "${base}/" \
    | grep -oE "Fedora-Everything-${RELEASE}-[0-9.]+-x86_64-CHECKSUM" | head -n1 || true)"
  [[ -n ${checksum_nome} ]] || {
    err "não achei o CHECKSUM do Fedora ${RELEASE} (release publicada?)"
    return 1
  }
  destino="${WORK}/${checksum_nome}"
  if [[ ! -s ${destino} ]]; then
    curl -fsSL --retry 3 --max-time 120 "${base}/${checksum_nome}" -o "${destino}" || {
      err "falha ao baixar ${base}/${checksum_nome}"
      return 1
    }
  fi
  iso_nome="$(sed -n 's/^SHA256 (\(.*\)) = .*/\1/p' "${destino}" | head -n1)"
  sha_esperado="$(sed -n 's/^SHA256 (.*) = \([0-9a-f]\{64\}\).*/\1/p' "${destino}" | head -n1)"
  [[ -n ${iso_nome} && -n ${sha_esperado} ]] || {
    err "CHECKSUM ilegível: ${destino}"
    return 1
  }
  NETINST="${WORK}/${iso_nome}"
  if [[ -s ${NETINST} ]]; then
    ok "netinst em cache: ${NETINST}"
  else
    log "baixando ${iso_nome} (~1,3 GB)"
    # -C - retoma download interrompido; disco cheio ou queda deixam parcial.
    curl -fL --retry 3 --retry-delay 3 -C - "${base}/${iso_nome}" -o "${NETINST}" || {
      err "falha ao baixar ${base}/${iso_nome} (apague ${NETINST} e tente de novo)"
      return 1
    }
  fi
  if ! printf '%s  %s\n' "${sha_esperado}" "${NETINST}" | sha256sum -c - >/dev/null; then
    rm -f "${NETINST}"
    err "sha256 do netinst não confere — arquivo parcial removido, rode de novo"
    return 1
  fi
  ok "netinst íntegro: ${NETINST}"
}

# lista_pkgs <arquivo> <array> — extrai os nomes de `NOME=( a b c )`, sem os
# comentários (mesma lógica do tests/pacotes-resolvem.sh: uma linha por pacote).
lista_pkgs() {
  awk -v n="$2" '
    $0 ~ "^" n "=\\(" { dentro = 1; sub("^" n "=\\(", "") }
    dentro {
      sub(/#.*/, "")
      fim = sub(/\).*/, "")
      printf "%s\n", $0
      if (fim) exit
    }' "$1"
}

# gera_lista_pkgs — o %packages do kickstart sai dos scripts, não de uma lista
# copiada à mão: se o 20-stack ganha um pacote, a ISO ganha junto. O que é de
# terceiro (ghostty, noctalia-greeter) sai fora, e a CI confere que todo o resto
# resolve só com os repos do Fedora.
gera_lista_pkgs() {
  local a
  {
    printf '@^custom-environment\n'
    for a in CORE UTILS APPS_GNOME TERM_PKGS; do
      lista_pkgs "${MSBOS_ROOT}/scripts/20-stack.sh" "$a"
    done
    lista_pkgs "${MSBOS_ROOT}/scripts/25-devtools.sh" DEV_CLI
    printf '%s\n' "${PKGS_SELECAO}"
    # curl/tar: o %post baixa o bootstrap; dnf5: deixa o %post reparar o que
    # faltar; systemd-resolved: sem ele o primeiro boot fica sem DNS.
    printf 'curl\ntar\ndnf5\nsystemd-resolved\n'
  } | tr -s '[:space:]' '\n' \
    | grep -vE '^(|#.*)$' \
    | grep -vxE "(${PKGS_TERCEIROS// /|})" \
    | LC_ALL=C sort -u
}

# monta_repo_offline — baixa todos os RPMs (Fedora + terceiros) para um repo
# local e gera os metadados. É o que torna a instalação independente de rede:
# o Anaconda instala do repo da ISO e o primeiro boot usa a cópia em
# /var/lib/msbos/repo.
monta_repo_offline() {
  local reposdir="${WORK}/repos" repo="${WORK}/msbos-repo" payload="${WORK}/msbos-payload"
  local -a pkgs=()
  if ! command -v createrepo_c >/dev/null 2>&1; then
    if [[ ${DRY_RUN} == 1 ]]; then
      warn "createrepo_c ausente (dnf install createrepo_c) — o build real precisa dele"
      return 0
    fi
    err "createrepo_c ausente — dnf install createrepo_c"
    return 1
  fi
  install -d -m 0755 "${reposdir}" "${repo}" "${payload}"
  # O reposdir é uma LISTA: o diretório temporário (assets de terceiro) mais o
  # dos repos do Fedora (que no F45 moram em /usr/share/dnf5/repos.d, não em
  # /etc/yum.repos.d). Sem o segundo, só existiriam os repos de terceiro.
  cp "${MSBOS_ROOT}"/assets/yum.repos.d/*.repo "${reposdir}/"
  if [[ ! -f ${reposdir}/brave.repo ]]; then
    curl -fsSL --retry 3 --max-time 60 "${REPO_BRAVE}" -o "${reposdir}/brave.repo" \
      || { err "falha ao baixar ${REPO_BRAVE}"; return 1; }
  fi
  read -r -a pkgs <<<"$(gera_lista_pkgs | grep -vE '^@' | tr '\n' ' ')"
  read -r -a extras <<<"${PKGS_EXTRA}"
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: baixaria ${#pkgs[@]}+${#extras[@]} pacotes para ${repo} e rodaria createrepo_c (não acessa a rede)"
    return 0
  fi
  if [[ -f ${repo}/repodata/repomd.xml ]]; then
    ok "repo local em cache: $(du -sh "${repo}" | cut -f1) em ${repo}"
  else
  log "baixando $(( ${#pkgs[@]} + ${#extras[@]} )) pacotes para o repo local (Fedora + terceiros)"
  # --installroot vazio é o ponto crítico: com o root do host, toda dependência
  # já instalada NÃO é baixada (foi assim que o brave-keyring faltou e a
  # instalação abortou). Resolvendo num root vazio, o repo tem a clausura toda.
  # --exclude: os COPRs publicam SRPM (puxa dependência de build: zig) e o Terra
  # publica aarch64 no mesmo repo — sem os excludes o resolver escolhe pacote de
  # outra arquitetura e a transação quebra. RPM Fusion fica fora (o msbos não
  # usa codecs; sem isso o resolver prefere os *-freeworld).
  rm -rf "${WORK}/resolve-root"
  # -y: importa a chave do Terra sem prompt (root vazio não tem a chave).
  dnf -y download --resolve --installroot="${WORK}/resolve-root" --use-host-config \
    --exclude='*.i686' --exclude='*.src' --exclude='*.aarch64' \
    --disablerepo='rpmfusion*' --destdir "${repo}" \
    --setopt=install_weak_deps=0 \
    --setopt=reposdir="${reposdir},/usr/share/dnf5/repos.d" --releasever="${RELEASE}" \
    "${pkgs[@]}" "${extras[@]}" \
    || { err "falha no download dos pacotes do repo local"; return 1; }
  # os COPRs publicam SRPMs e o dnf download traz junto: não servem no repo
  find "${repo}" -maxdepth 1 -name '*.src.rpm' -delete
  createrepo_c --quiet "${repo}" || { err "createrepo_c falhou"; return 1; }
  ok "repo local: $(du -sh "${repo}" | cut -f1) em ${repo}"
  confere_repo_offline "${repo}" "${pkgs[@]}" "${extras[@]}" || return 1
  fi
  # payload do msbos: tarball da mesma ref + o bootstrap dela, para o primeiro
  # boot não depender do GitHub.
  # prefixo com a barra trocada por "-": o bootstrap extrai com
  # --strip-components=1 e uma ref tipo feat/iso-identidade aninharia diretórios.
  git -C "${MSBOS_ROOT}" archive --format=tar.gz \
    --prefix="msbos-${REF//\//-}/" \
    -o "${payload}/msbos.tar.gz" "${REF}" \
    || { err "git archive falhou para a ref ${REF}"; return 1; }
  git -C "${MSBOS_ROOT}" show "${REF}:bootstrap.sh" >"${payload}/bootstrap.sh" \
    || { err "não consegui extrair o bootstrap.sh da ref ${REF}"; return 1; }
  chmod 0755 "${payload}/bootstrap.sh"
  ok "payload do msbos: $(du -sh "${payload}" | cut -f1) (ref ${REF})"
}

# render_ks — substitui os __PLACEHOLDERS__ do template. A escrita no WORK é a
# única do script e é o que o ksvalidator lê (inclusive no --dry-run); nada
# aqui toca o sistema.
render_ks() {
  local tpl="${MSBOS_ROOT}/assets/iso/msbos.ks.in" ks destino pkgs
  [[ -r ${tpl} ]] || { err "template ausente: ${tpl}"; return 1; }
  pkgs="$(gera_lista_pkgs)"
  (($(printf '%s\n' "${pkgs}" | wc -l) > 20)) || { err "lista de pacotes do kickstart saiu curta demais"; return 1; }
  ks="$(<"${tpl}")"
  ks="${ks//__RELEASE__/${RELEASE}}"
  ks="${ks//__LANG__/${LANG_ALVO}}"
  ks="${ks//__KEYMAP__/${KEYMAP}}"
  ks="${ks//__XLAYOUT__/${XLAYOUT}}"
  ks="${ks//__TIMEZONE__/${TIMEZONE}}"
  ks="${ks//__HOSTNAME__/${HOSTNAME_ALVO}}"
  ks="${ks//__REPO__/${REPO}}"
  ks="${ks//__REF__/${REF}}"
  ks="${ks//__WITH__/${WITH}}"
  ks="${ks//__AGENTS__/${AGENTS}}"
  ks="${ks//__PACKAGES__/${pkgs}}"
  if [[ ${OFFLINE} == 1 ]]; then
    ks="${ks//__REPO_LINE__/repo --name="msbos-local" --baseurl=file:\/\/\/run\/install\/repo\/msbos-repo}"
    ks="${ks//__PKGS_EXTRAS__/${PKGS_EXTRA// /$'\n'}}"
    ks="${ks//__MSBOS_URL__/file:\/\/\/var\/lib\/msbos\/msbos.tar.gz}"
  else
    ks="${ks//__REPO_LINE__/}"
    ks="${ks//__PKGS_EXTRAS__/}"
    ks="${ks//__MSBOS_URL__/}"
  fi
  destino="${WORK}/msbos.ks"
  install -d -m 0755 "${WORK}"
  printf '%s\n' "${ks}" >"${destino}"
  ok "kickstart renderizado: ${destino} ($(printf '%s\n' "${pkgs}" | wc -l) pacotes no %packages)"
}

# valida_ks — ksvalidator é só leitura, então roda também no dry-run (e é o que
# a CI executa): pega erro de sintaxe e opção inexistente antes de gerar a ISO.
valida_ks() {
  if ! command -v ksvalidator >/dev/null 2>&1; then
    warn "ksvalidator ausente (pykickstart) — validação do kickstart pulada"
    return 0
  fi
  if ksvalidator "${WORK}/msbos.ks"; then
    ok "kickstart válido (ksvalidator)"
  else
    err "ksvalidator reprovou o kickstart"
    return 1
  fi
}

# confere_repo_offline — a ISO só serve se o %packages do kickstart resolver
# USANDO APENAS o repo local, num root vazio. Foi a checagem que faltava quando
# o brave-keyring ficou de fora e a instalação abortou no Anaconda.
confere_repo_offline() {
  local repo="$1"
  shift
  local so="${WORK}/only-local"
  install -d -m 0755 "${so}"
  cat >"${so}/msbos-local.repo" <<EOF
[msbos-local]
name=msbos local (checagem)
baseurl=file://${repo}
enabled=1
gpgcheck=0
EOF
  rm -rf "${WORK}/check-root"
  local saida
  saida="$(dnf install --assumeno --installroot="${WORK}/check-root" \
    --setopt=install_weak_deps=0 --setopt=reposdir="${so}" \
    --setopt=gpgcheck=0 --releasever="${RELEASE}" "$@" 2>&1 || true)"
  if grep -qE 'No match for argument|nada fornece|nothing provides|Problema|Problem:' <<<"${saida}"; then
    err "o repo local não fecha a clausura do kickstart — a instalação abortaria"
    grep -E 'nada fornece|nothing provides|No match for argument' <<<"${saida}" | head -5 >&2
    return 1
  fi
  ok "repo local fecha a clausura do kickstart (resolvido só com ele)"
}

# gera_product_img — empacota a identidade visual (assets/iso/product) num
# squashfs que o Anaconda desempacota sobre o runtime: `.buildstamp` (nome do
# produto), `etc/anaconda/anaconda.conf` (spoke de seleção escondido), o CSS e
# as imagens da sidebar.
#
# O caminho tem que ser `/images/product.img`: o dracut chama
# `anaconda_auto_updates "$repodir/images"`, não olha a raiz da ISO. Passar o
# diretório `images/` (com um único arquivo) ao mkksiso MESCLA com o `/images`
# existente — conferido: o `install.img` de 900 MB continua na ISO.
gera_product_img() {
  local origem="${MSBOS_ROOT}/assets/iso/product"
  local add="${WORK}/iso-add"
  local saida="${add}/images/product.img"
  [[ -d ${origem} ]] || { err "identidade visual ausente: ${origem}"; return 1; }
  if ! command -v mksquashfs >/dev/null 2>&1; then
    warn "mksquashfs ausente (squashfs-tools) — a ISO sai com a cara do Fedora"
    return 0
  fi
  install -d -m 0755 "${add}/images"
  rm -f "${saida}"
  # Roda também no --dry-run de propósito: montar o product.img é o que valida a
  # identidade (CSS, conf, PNGs) sem baixar o netinst nem gerar a ISO — a CI
  # depende disso.
  mksquashfs "${origem}" "${saida}" -noappend -comp xz -no-progress -quiet \
    || { err "mksquashfs falhou ao montar ${saida}"; return 1; }
  ok "identidade visual empacotada: ${saida}"
}

# gera_iso — mkksiso injeta o ks e o inst.ks= no cmdline, e roda implantisomd5
# no fim. Precisa de root porque reescreve a imagem EFI embutida na ISO.
gera_iso() {
  local saida="${OUT}/msbos-${RELEASE}-x86_64.iso"
  local -a add=()
  [[ -f ${WORK}/iso-add/images/product.img ]] && add+=(--add "${WORK}/iso-add/images")
  if [[ ${OFFLINE} == 1 ]]; then
    [[ -d ${WORK}/msbos-repo ]] && add+=(--add "${WORK}/msbos-repo")
    [[ -d ${WORK}/msbos-payload ]] && add+=(--add "${WORK}/msbos-payload")
  fi
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: seria executado: mkksiso --ks ${WORK}/msbos.ks ${add[*]:-} --volid MSBOS-${RELEASE} ${NETINST:-<netinst>} ${saida}"
    return 0
  fi
  if ((EUID != 0)); then
    err "precisa de root: mkksiso reescreve a imagem EFI da ISO (rode com sudo)"
    return 1
  fi
  install -d -m 0755 "${OUT}"
  rm -f "${saida}"
  mkksiso --ks "${WORK}/msbos.ks" "${add[@]}" --volid "MSBOS-${RELEASE}" "${NETINST}" "${saida}" \
    || { err "mkksiso falhou"; return 1; }
  (cd "${OUT}" && sha256sum "$(basename "${saida}")" >"$(basename "${saida}").sha256")
  ok "ISO gerada: ${saida}"
  ok "sha256:     ${saida}.sha256"
  log "gravar em pendrive: sudo dd if=${saida} of=/dev/sdX bs=8M status=progress oflag=sync"
  log "testar em VM:       sudo virt-install --name teste-msbos --memory 4096 --vcpus 2 \\"
  log "                      --disk size=24 --cdrom ${saida} --os-variant fedora45"
  warn "o primeiro boot instala o msbos inteiro (rede + ~40 min); acompanhe com 'journalctl -u msbos-firstboot -f'"
}

# ─── execução ───────────────────────────────────────────────────────────────
valida_with "${WITH}" || exit 2
checa_ferramentas || exit 1
if [[ -n ${NETINST} ]]; then
  [[ -r ${NETINST} ]] || { err "--iso aponta para arquivo ilegível: ${NETINST}"; exit 1; }
  warn "--iso dado: usando o arquivo local, sem conferir o sha256 oficial"
else
  if [[ ${DRY_RUN} == 1 ]]; then
    log "dry-run: baixaria o netinst do Fedora ${RELEASE} (não acessa a rede)"
  else
    baixa_netinst || exit 1
  fi
fi
render_ks || exit 1
valida_ks || exit 1
gera_product_img || exit 1
if [[ ${OFFLINE} == 1 ]]; then
  monta_repo_offline || exit 1
fi
gera_iso || exit 1
