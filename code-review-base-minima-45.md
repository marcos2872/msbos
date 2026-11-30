# Code review — branch `feat/base-minima-45`

Revisão focada em instabilidade no uso diário: apps que falham, apps faltando, configs essenciais
ausentes. Alvo: base Fedora minimal + niri + Noctalia, enxuta e voltada a desempenho/programação.

Método: leitura do diff das etapas (`20-stack`, `30-services`, `50-configs`, `install.sh`,
`lib/common.sh`) + verificação pontual em Fedora 45 (`dnf repoquery`, `systemctl --root`,
container `fedora:45` limpo, `/usr/lib/pam.d`, `xdg-mime`). Não houve instalação real.

## Veredito

A troca da base KDE por Fedora minimal + apps GNOME está coerente e bem mais enxuta: o núcleo
(niri, Noctalia, greetd, portais, PipeWire, zram, tuned) está certo. Porém há **3 coisas que
quebram numa instalação limpa** e **3 buracos que aparecem no uso diário**.

---

## P1 — quebra a instalação / o login

### 1. `--no-greeter` (ou Terra fora do ar) deixa a máquina sem login gráfico

`50-configs.sh:394` cai em `GREETER_CMD="greetd"`, mas `assets/greetd/config.toml` usa
`user = "greeter"` e esse usuário só é criado em `30-services.sh:58-61` **quando
`noctalia-greeter-session` existe**. Com `--no-greeter` (flag documentada como "usa o greeter
padrão do greetd") o greetd roda `greetd` como um usuário inexistente → loop de restart, sem
tela de login. O fallback prometido nos docs é o `agreety` (empacotado no greetd).

Correção: criar o usuário `greeter` incondicionalmente e usar `agreety --cmd niri-session` como
fallback.

### 2. `50-configs.sh` aborta no fim de uma instalação limpa (último `chown`)

`50-configs.sh:603` faz `chown -R ... ~/.local/share/applications` e `:601` faz o mesmo em
`~/.local/share/jupyter`. Com `set -e`, `chown` em caminho inexistente retorna 1 e derruba a
etapa. Nada cria `~/.local/share/applications` neste branch: o `.desktop` do DataGrip vai para
`/usr/share/applications` e o item é **off** por padrão; o módulo de usuários KDE que criava esse
diretório saiu; e `xdg-mime` grava em `~/.config/mimeapps.list`. Portanto **todo perfil padrão
falha** no 50-configs: o `install.sh` para ali, `60-agent-skill` e `99` não rodam, e a seção 10
(sync do greeter) e as instruções finais nunca executam. Se `python` for desmarcado, falha
também em `:601` (`.local/share/jupyter`).

Correção: `install -d` antes, ou `[[ -d ]] && run_cmd chown ...`, ou `|| true` nos diretórios
opcionais.

### 3. A impressão nova nasce desligada

`20-stack.sh:373-376` instala CUPS e habilita `cups.socket`; `30-services.sh:111` roda depois e faz
`off cups`. O `cups.service` do F45 tem `Also=cups.socket cups.path` — verificado com
`systemctl --root`: `systemctl disable cups` **remove também o symlink do socket**. Resultado:
item "print" marcado, CUPS instalado, e nada imprime (Brave/ONLYOFFICE inclusive).

Correção: pular o `off cups` quando o CUPS existe, ou reabilitar `cups.socket` depois.

---

## P2 — apps que falham no dia a dia

### 4. `gnome-keyring-pam` não é instalado → o cofre nunca desbloqueia

O CORE instala `gnome-keyring` (`20-stack.sh:116`), mas o `pam_gnome_keyring.so` vive no
subpacote **`gnome-keyring-pam`**, que não é dependência (`dnf repoquery --requires gnome-keyring`
não cita pam). O PAM do greetd chama `pam_gnome_keyring.so` como `optional` → falha silenciosa, a
*login keyring* fica trancada. Brave, VS Code, `gh auth login`, qualquer app libsecret: ou pede
senha do keyring, ou não salva segredo. O `msbos-doctor` checa o pacote mas não o módulo, então
isso passa batido.

Correção: `gnome-keyring-pam` no CORE + check do `.so` no doctor.

### 5. Sem `alsa-sof-firmware` — notebook Intel sem áudio nenhum

`intel-audio-firmware`/`cirrus-audio-firmware` vêm como *recommends* do linux-firmware, mas o
firmware do SOF está só no grupo `hardware-support` — mesmo motivo do fix de iwlwifi do último
commit. Em Ice Lake/Alder/Meteor Lake, `sof-audio-pci` não carrega o firmware e não existe placa de
som. Sem `alsa-ucm`, também não há troca de perfil fone/HDMI.

Correção: `alsa-sof-firmware alsa-ucm` no `UTILS`.

### 6. Sem VA-API — decodificação de vídeo na CPU

Nem `mesa-va-drivers` (Intel/AMD) nem `intel-media-driver` (Gen9+) entram: não são weak deps de
nada que o stack instale. YouTube/Showtime em 1080p decodificam em software — fan, bateria e
engasgo num projeto cujo objetivo é desempenho.

Correção: detectar pelo perfil do `10-gpu.sh` (intel/amd/hybrid) e instalar o driver de VA-API
correspondente.

---

## P3 — buracos menores / consistência

7. **Nautilus só abre o que é local**: faltam `gvfs-smb` (compartilhamento Windows/NAS),
   `gvfs-gphoto2` (câmera) e `gvfs-afc` (iPhone). Só `gvfs-mtp` está na lista
   (`20-stack.sh:175-178`). O erro é "Operação não suportada", sem pista.
8. **Wi-Fi de dongle USB**: `NetworkManager-wifi` só é instalado se houver placa no momento da
   instalação (`20-stack.sh:186-195`). O branch já usou o argumento "plugar depois deve funcionar"
   para o bluez — vale o mesmo aqui; o pacote é minúsculo.
9. **`--yes` não é "enxuto"**: com `--yes`/sem terminal `MSBOS_WITH` fica vazio (`install.sh:104`)
   e vale o **padrão do catálogo** → gcc, rust, node, python, az, aws, podman, libvirt… num
   kickstart/VM descartável. Os docs (`AGENTS.md:83-86`, cabeçalho de `lib/common.sh:12`) ainda
   falam de `EXTRAS=none`, variável que não existe mais (o firstboot do kickstart usa `--yes`).
10. **`/var/run/docker.sock` some no primeiro reboot** (`30-services.sh:173-175`): o symlink é
    criado em `/run`, que é tmpfs. Para compatibilidade fixa, precisa de `tmpfiles.d`.
11. **`pipewire-pulse` só resolve por *file provides*** (`/usr/bin/pipewire-pulse`, do pacote
    `pipewire-pulseaudio`). Funciona — testado `dnf install` num `fedora:45` limpo —, mas
    `tests/pacotes-resolvem.sh` não pegaria se o binário mudasse de caminho, e ele só cobre
    CORE/UTILS/APPS_GNOME/TERM_PKGS (fora: `bluez`, `cups`, `cups-filters`, `NetworkManager-wifi`,
    os itens opcionais, `noctalia-greeter`) e aceita "Nothing to do" como sucesso.
12. **Comentários defasados**: `50-configs.sh:52` ("FileChooser delega ao Nautilus, que o msbos não
    instala" — o Nautilus agora é do stack e o `niri-portals.conf` usa `gnome;gtk`) e
    `50-configs.sh:460` ("Zed é instalado pelo script oficial em **20-stack.sh**" — é o
    `25-devtools.sh`).
13. **Terminal único**: se o COPR do ghostty sair do ar, o sistema fica **sem terminal** (a base
    mínima não traz nenhum e o niri só recomenda `alacritty`, que o `install_weak_deps=0` suprime).
    O aviso existe, mas o efeito prático é não ter como rodar os comandos de reparo nem
    `msbos-doctor`.

---

## O que conferi e está ok

- `mesa-dri-drivers` vem via `mesa-libgbm` (niri exige) → sem risco de tela preta por falta de
  driver.
- `niri.service` puxa `xdg-desktop-autostart.target` → os `.desktop` do msbos e o `xdg-user-dirs`
  funcionam.
- Teclado: niri ≥25.08 lê o layout do `localectl` quando o bloco `xkb` está vazio (é o caso) →
  pt-BR do instalador vale.
- `fedora-cisco-openh264` já vem `enabled=1` → o H.264 do `gstreamer1-plugin-openh264` instala.
- PAM do greetd: o tratamento do vendordir (`/usr/lib/pam.d`) está correto e não sobrescreve o
  pacote; `pam_selinux` garantido.
- `dconf` não falta (vem do `flatpak`), `mate-polkit` no caminho certo, `greetd` x
  `kmsconvt@tty1` sem conflito (o unit tem `Conflicts=`), `zshrc` só faz `source` com guarda.

## O que não foi verificado

Não houve instalação real: os itens de P1 vêm de leitura + checagens pontuais no F45 (nada de
Terra, COPR do ghostty, Noctalia 5.6 ou hardware real). `--dry-run` e shellcheck passam, mas
nenhum dos dois exercita `chown`, `systemctl disable --root` ou o PAM — que é justamente onde estão
os três P1.

Fora do escopo: `40-tuning.sh` e `55-niri-zoom.sh` (sem mudança nesta branch) e o site/build dos
docs. Risco principal: os P1 só aparecem em instalação limpa — numa máquina que já recebeu uma
versão anterior do msbos (com o módulo de usuários KDE), os diretórios do `chown` já existem e o
50-configs passa.
