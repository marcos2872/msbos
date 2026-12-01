#!/usr/bin/env bash
# 30-services.sh — ajusta serviços do systemd para um desktop enxuto:
#   greetd assume o boot, menos daemons residentes, zram/oomd/tuned ligados e
#   o socket rootless do Podman (lazydocker sem sudo).
#
# Importante: nada é PARADO agora (isso derrubaria a sessão gráfica atual).
# As mudanças valem a partir do próximo boot.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/common.sh"
require_fedora

TU="$(resolve_target_user)" || exit 1
TU_HOME="$(user_home "${TU}")"
[[ -d ${TU_HOME} ]] || { err "home de ${TU} não encontrado (${TU_HOME})"; exit 1; }
log "serviços: usuário-alvo: ${TU} (${TU_HOME})"

off() {  # desativa no boot, se a unit existir
  local s=$1
  if run_cmd systemctl disable "${s}" >/dev/null 2>&1; then
    log "serviço: '${s}' desativado no boot"
  else
    log "serviço: '${s}' não desativado (ausente ou falha no systemctl)"
  fi
}

mask() {  # impede totalmente a inicialização
  local s=$1
  if run_cmd systemctl mask "${s}" >/dev/null 2>&1; then
    log "serviço: '${s}' mascarado"
  else
    warn "serviço: falha ao mascarar '${s}'"
  fi
}

on() {  # habilita no boot
  local s=$1
  if run_cmd systemctl enable "${s}" >/dev/null 2>&1; then
    log "serviço: '${s}' habilitado no boot"
  else
    warn "serviço: falha ao habilitar '${s}'"
    return 1
  fi
}

# ─── 1. Display manager: greetd assume o boot ───────────────────
# Uma base mínima não traz DM nenhum; gdm/sddm são mascarados para o caso de
# uma base com desktop (ou uma instalação anterior) já os ter. Nada é PARADO
# agora: mascarar só vale a partir do próximo boot.
if rpm -q gdm >/dev/null 2>&1; then
  off gdm
  mask gdm
fi
if rpm -q sddm >/dev/null 2>&1; then
  off sddm
  mask sddm
fi
on greetd || { err 'greetd não habilitado — abortando'; exit 1; }
# O greetd só tem Alias=display-manager.service, que quem puxa é o
# graphical.target. O "Minimal Install" sobe em multi-user.target: sem isto o
# boot para no console de texto e o greeter nunca aparece.
if [[ "$(systemctl get-default 2>/dev/null)" != graphical.target ]]; then
  alvo_anterior="$(systemctl get-default 2>/dev/null || true)"
  run_cmd systemctl set-default graphical.target
  log "boot: alvo padrão → graphical.target (era ${alvo_anterior:-?})"
fi

# ─── 2. Usuário do greeter ──────────────────────────────────────────────────
# O config.toml do greetd roda o greeter como "greeter" — com o Noctalia e
# também no fallback agreety (--no-greeter / Terra fora do ar). Sem o usuário,
# o greetd entra em loop de restart e não há login gráfico.
if ! id greeter >/dev/null 2>&1; then
  run_cmd useradd -r -d /var/lib/noctalia-greeter -s /usr/sbin/nologin \
    -c 'Noctalia Greeter' greeter
fi
if command -v noctalia-greeter-session >/dev/null 2>&1 || [[ ${DRY_RUN} == 1 ]]; then
  # O diretório de estado tem de existir e pertencer ao greeter mesmo quando o
  # usuário já existia (reinstalação, pacote anterior): o apply-appearance grava
  # o sync.toml ali e falha silenciosamente se o diretório não existir.
  #
  # O tmpfiles.d do pacote declara esse diretório como greetd:greetd 0750, e o
  # systemd-tmpfiles reaplica isso a cada boot — o que tira a leitura do greeter
  # (roda como "greeter") e deixa a tela de login sem o wallpaper sincronizado.
  # O override instalado abaixo vence o do pacote (/etc antes de /usr/lib) e
  # mantém o dono correto nos próximos boots.
  install_file "tmpfiles.d/noctalia-greeter.conf" /etc/tmpfiles.d/noctalia-greeter.conf
  run_cmd mkdir -p /var/lib/noctalia-greeter
  run_cmd chown -R greeter:greeter /var/lib/noctalia-greeter
  run_cmd chmod 0750 /var/lib/noctalia-greeter

  # SELinux: sem uma regra de contexto, os arquivos criados no home do greeter
  # herdam var_lib_t — e o domínio xdm_t (sessão do greeter) não pode gravar
  # nesse tipo. Sem isso, o greeter gera AVCs a cada boot (cache do Mesa,
  # sync.toml) e o setroubleshoot notifica o usuário. Homes de DM em /var/lib
  # usam xdm_var_lib_t (mesmo tipo do /var/lib/gdm). Idempotente: registra a
  # regra apenas se ela ainda não existir e reaplica o restorecon.
  if [[ -d /sys/fs/selinux && ( -d /var/lib/noctalia-greeter || ${DRY_RUN} == 1 ) ]] &&
    command -v semanage >/dev/null 2>&1 && command -v restorecon >/dev/null 2>&1; then
    if ! semanage fcontext -l 2>/dev/null | grep -q '^/var/lib/noctalia-greeter'; then
      run_cmd semanage fcontext -a -t xdm_var_lib_t '/var/lib/noctalia-greeter(/.*)?' ||
        warn "semanage: falha ao registrar o contexto do home do greeter"
    fi
    run_cmd restorecon -R /var/lib/noctalia-greeter ||
      warn "restorecon: falha ao aplicar o contexto do home do greeter"
  fi
fi

# ─── 2b. SELinux: falso positivo do loadkeys no login ───────────────────────
# Quando o niri assume o console, o fbcon faz o deferred takeover e o udev
# reinicia o systemd-vconsole-setup. Ele roda `loadkeys -C /dev/tty1`; o tty1
# já pertence ao usuário da sessão (logind, modo 0600), então o loadkeys_t
# tenta abrir o VT com O_RDWR e O_WRONLY, o SELinux nega dac_override nas duas
# tentativas e o setroubleshoot notifica um falso positivo a cada login. O
# fallback O_RDONLY funciona via dac_read_search e o keymap é aplicado — não há
# arquivo com permissão errada nem motivo para conceder dac_override. O módulo
# local apenas suprime o AVC. Idempotente: instala só se ainda não existir.
if [[ -d /sys/fs/selinux ]] && command -v semodule >/dev/null 2>&1; then
  if ! semodule -l 2>/dev/null | awk '{print $1}' | grep -qx 'msbos-loadkeys-dontaudit'; then
    run_cmd semodule -i "${MSBOS_ROOT}/assets/selinux/msbos-loadkeys-dontaudit.cil" ||
      warn "SELinux: falha ao instalar o módulo local msbos-loadkeys-dontaudit"
  else
    log "SELinux: módulo msbos-loadkeys-dontaudit já instalado — mantido"
  fi
fi

# ─── 3. Daemons dispensáveis num desktop Wayland enxuto ─────────────────────
# CUPS sobe sob demanda; Avahi mantém a descoberta das impressoras de rede.
# O teste do pacote também preserva impressão configurada em execução anterior.
if selecao_contem print || rpm -q cups >/dev/null 2>&1; then
  on avahi-daemon || true
else
  off avahi-daemon
fi
off cups
# disable do cups.service também remove o cups.socket (Also=); com o item
# "print" o CUPS existe e o socket volta, senão nada imprime
if rpm -q cups >/dev/null 2>&1; then
  on cups.socket || true
fi
off sssd
off fprintd
off dnf-automatic
off dnf-automatic.timer
off systemd-pstore
mask dnf-automatic
mask dnf-automatic.timer

# Candidatos a sair num desktop de dev: nenhum é socket-activated, então cada um
# é um processo residente desde o boot. Tudo reversível com `systemctl enable
# <unit>` — e nada é parado agora (só no próximo boot).
#
# abrt (4 units): o reporte de crash vai para o journald (`journalctl -b -p err`
#   mostra o ocorrido). Ficam mascarados porque se reativam entre si.
# rsyslog: duplica o journald em /var/log/messages, sem ganho num desktop.
# atd: só serve a fila de `at`/`batch`.
# mcelog: obsoleto (kernel moderno expõe MCE via rasdaemon).
# stratisd: só faz sentido com pools Stratis.
# systemd-homed: só com usuários gerenciados pelo homed.
for s in abrtd abrt-oops abrt-xorg abrt-journal-core; do
  off "${s}"
  mask "${s}"
done
for s in rsyslog atd mcelog stratisd systemd-homed; do
  off "${s}"
done
# smartd sem smartd.conf não tem o que monitorar: só custa um processo.
if [[ -f /etc/smartmontools/smartd.conf ]] && grep -qvE '^[[:space:]]*(#|$)' /etc/smartmontools/smartd.conf; then
  log "serviço: smartd mantido (há /etc/smartmontools/smartd.conf configurado)"
else
  off smartd
fi
# pcscd já é socket-activated (enabled=indirect): sobe sob demanda e não é
# processo residente. Registrado para o diagnóstico não divergir.
log "serviço: pcscd sobe sob demanda (socket) — mantido assim"
# auditd, ModemManager e switcheroo-control FICAM: auditoria/SELinux, modem WWAN
# e seleção de GPU dependem de hardware e mexem em estabilidade.

# wizard de primeiro login de uma base com Plasma: sem efeito sob o niri
if rpm -q plasma-setup >/dev/null 2>&1; then
  off plasma-setup
  mask plasma-setup
fi

# bluetooth: habilitado mesmo sem adaptador — só sobe quando o udev vê um
# (bluetooth.target), e versões antigas do msbos o desligavam sem hardware,
# o que deixava um dongle USB plugado depois sem funcionar.
if rpm -q bluez >/dev/null 2>&1 || [[ ${DRY_RUN} == 1 ]]; then
  on bluetooth || true
fi

# ─── 4. Serviços que queremos no boot ───────────────────────────────────────
if rpm -q tuned-ppd >/dev/null 2>&1; then
  on tuned-ppd || true  # API PPD do tuned
else
  on power-profiles-daemon || true
fi
on tuned || true
if rpm -q podman >/dev/null 2>&1; then
  on podman.socket || true
fi

# compat: ferramentas que esperam /var/run/docker.sock (lazydocker/docker CLI)
# (o tmpfiles.d do podman-docker recria o link a cada boot; aqui vale já)
if [[ ! -e /var/run/docker.sock ]] && { rpm -q podman-docker >/dev/null 2>&1 || [[ ${DRY_RUN} == 1 ]]; }; then
  run_cmd ln -sf /run/podman/podman.sock /var/run/docker.sock
  log "serviço: /var/run/docker.sock → socket do Podman (compatibilidade)"
fi

# ─── 4b. Podman rootless: lazydocker sem sudo ───────────────────────────────
# O podman.socket do SISTEMA expõe /run/podman/podman.sock (root): clientes da
# API Docker (lazydocker) só o acessam com sudo. O socket ROOTLESS vive em
# /run/user/<uid>/podman/podman.sock, pertence ao usuário e é o alvo do
# DOCKER_HOST que o pacote podman-docker exporta via /etc/profile.d. Habilitamos
# o unit de usuário do alvo e, se o user manager já estiver rodando, iniciamos
# agora; senão o symlink garante a subida no próximo login.
if rpm -q podman >/dev/null 2>&1; then
  UID_TU="$(id -u "${TU}")"
  UNIT_USER='/usr/lib/systemd/user/podman.socket'
  WANTS="${TU_HOME}/.config/systemd/user/sockets.target.wants"
  if [[ -f ${UNIT_USER} ]]; then
    prepara_home "${TU}"
    run_cmd mkdir -p "${WANTS}"
    run_cmd chown "${TU}:$(id -gn "${TU}")" \
      "${TU_HOME}/.config/systemd" "${TU_HOME}/.config/systemd/user" "${WANTS}"
    run_cmd ln -sf "${UNIT_USER}" "${WANTS}/podman.socket"
    if [[ -d /run/user/${UID_TU} ]] && command -v runuser >/dev/null 2>&1; then
      run_cmd runuser -u "${TU}" -- env "XDG_RUNTIME_DIR=/run/user/${UID_TU}" \
        systemctl --user start podman.socket \
        || warn "podman rootless: falha ao iniciar o socket agora (sobe no próximo login)"
    fi
    ok "podman rootless: socket do usuário habilitado (lazydocker sem sudo)"
  else
    warn "podman rootless: ${UNIT_USER} não existe — socket do usuário não habilitado"
  fi
fi

if [[ -f /usr/lib/systemd/system/systemd-oomd.service ]]; then
  on systemd-oomd || true
else
  log "serviço: systemd-oomd não disponível nesta versão do systemd"
fi

run_cmd systemctl daemon-reload
ok "serviços ajustados (efeito no próximo boot)"
