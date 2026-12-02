# Instalação

[Português](instalacao.md) · [English](instalacao.en.md)

O msbos é instalado **sobre um Fedora já existente** (rota C). Existe também uma
[ISO de instalação](iso.md) opcional, que instala a base e deixa o msbos para o primeiro boot. O
`install.sh` roda sete etapas base idempotentes (+ a etapa opt-in de zoom e duas de migração,
no-op em instalação nova), instala os pacotes, configura os serviços e aplica os ajustes. A
troca para o niri/Noctalia vale a partir do reboot.

## Antes de começar

- **Fedora 44 ou 45**, x86_64, já instalado e com a rede funcionando. No Minimal Install o
  Wi-Fi pode não funcionar antes do msbos (sem `NetworkManager-wifi` nem firmware Intel): use
  **cabo** ou a **ancoragem USB** do celular na instalação — o Wi-Fi passa a valer no reboot.
- Acesso a `sudo` e o usuário que vai receber a configuração (padrão: quem chamou o sudo).
- Espaço em disco e tempo proporcionais à quantidade de pacotes (a primeira instalação baixa
  bastante coisa; as etapas seguintes são incrementais).
- Faça backup do que importa. O instalador cria backups `.msbos-bak` dos arquivos que
  sobrescreve, mas isso não substitui um backup seu.

A base recomendada é o **Fedora Everything** (netinstall) com **“Minimal Install”**: o script
instala por cima o desktop completo (niri, Noctalia, apps GNOME, ghostty) e não remove nada.
Uma instalação já existente também funciona — o msbos só adiciona.

## Escolha a base

| Imagem | Para quê | Onde baixar |
|---|---|---|
| **Fedora Everything** (netinstall) | Base recomendada — escolha **“Minimal Install”** no Anaconda | <https://fedoraproject.org/misc> |

Se não quiser escolher a base à mão, gere a [ISO de instalação](iso.md): é esse mesmo netinst com
o kickstart do msbos embutido, e o Anaconda já vem com idioma, teclado, fuso e rede preenchidos.

Espelhos diretos (troque `44` pela versão desejada; a lista completa está em
<https://mirrors.fedoraproject.org>):

- Everything: <https://download.fedoraproject.org/pub/fedora/linux/releases/44/Everything/x86_64/iso/>

Confira o checksum com os arquivos `-CHECKSUM` e, se possível, a assinatura OpenPGP do
Fedora antes de instalar.

## Testar em uma VM

O **niri rejeita renderização por software** (llvmpipe) por design. **Ative o 3D antes de
instalar** — uma VM sem 3D fica só com console de texto (a base mínima não tem outro desktop para recorrer). Uma VM precisa de
**virtio-gpu com aceleração 3D** e **GL no Spice**; sem isso a sessão fica em tela preta.
O `qxl`, muito comum em VMs, não funciona com o niri.

```bash
virt-install --name msbos --memory 4096 --vcpus 3 --disk size=25 \
  --cdrom /caminho/Fedora-Everything-netinst-x86_64-45.iso \
  --os-variant fedora-unknown \
  --graphics spice,gl=on --video virtio,accel3d=yes
```

Se a VM já existe, veja [VM com tela preta](solucao-de-problemas.md#vm-com-tela-preta-ou-cursor-invertido)
para corrigir vídeo/GL e os contornos de artefatos do QEMU.

## Instalar sem clonar o repositório

O `bootstrap.sh` baixa o repositório como `.tar.gz`, extrai em um diretório temporário e
chama o `install.sh`. Não precisa de `git`.

Salve o bootstrap em um arquivo antes de executar: assim os prompts interativos do
`install.sh` continuam lendo o terminal.

```bash
curl -fsSL https://raw.githubusercontent.com/marcos2872/msbos/main/bootstrap.sh -o /tmp/msbos.sh

sudo bash /tmp/msbos.sh --dry-run   # simula tudo (recomendado na 1ª vez)
sudo bash /tmp/msbos.sh             # instala de verdade
```

Para fixar uma branch, tag ou commit:

```bash
sudo env MSBOS_REF=SEU_TAG_OU_COMMIT bash /tmp/msbos.sh --yes
```

Instalação não interativa (VM descartável/CI):

```bash
curl -fsSL https://raw.githubusercontent.com/marcos2872/msbos/main/bootstrap.sh \
  | sudo bash -s -- --yes
```

Variáveis aceitas pelo bootstrap:

| Variável | Padrão | Efeito |
|---|---|---|
| `MSBOS_REF` | `main` | Branch, tag ou commit a baixar |
| `MSBOS_REPO` | `marcos2872/msbos` | Repositório alternativo (`owner/repo`) |
| `MSBOS_URL` | — | URL completa do `.tar.gz`; sobrepõe `REPO`/`REF` |
| `MSBOS_KEEP` | `0` | `1` mantém o diretório temporário para depuração |

O bootstrap aceita todas as opções do `install.sh` e repassa os argumentos.

## Instalar com clone (desenvolvimento)

```bash
git clone https://github.com/marcos2872/msbos.git
cd msbos

./install.sh --dry-run   # simula tudo, sem alterar nada
./install.sh             # instala de verdade
```

Ao rodar sem root e sem `--dry-run`, o `install.sh` se reexecuta com `sudo`, preservando as
variáveis da instalação.

## Opções do `install.sh`

| Opção | Efeito |
|---|---|
| `--dry-run` | Simula tudo: não instala, não remove, não escreve e não acessa a rede |
| `--yes`, `-y` | Autoriza operações destrutivas (limpeza de artefatos antigos) sem perguntar |
| `--no-greeter` | Não adiciona o repositório Terra; usa o greeter padrão do greetd |
| `--user NOME` | Usuário-alvo da configuração (padrão: quem chamou o sudo) |
| `--gpu-profile P` | Força `auto`, `intel`, `amd`, `nvidia`, `hybrid` ou `none` |
| `--with LISTA` | Apps opcionais a instalar: ids do catálogo separados por vírgula (`--with zed,brave,node`), `all` ou `none`. Sem `--with` e com terminal, o instalador abre a **tela de seleção** |
| `--agents ask\|pi\|opencode\|none` | Agente de IA do usuário: instala a CLI e o `agents-config` (branch `pi` ou `main`) + `sync.sh`. `ask` (padrão) pergunta quando há terminal |
| `--with-niri-zoom` | Instala o niri com zoom por output (fork opt-in do PR niri#3246; compila em podman e usa `/usr/local/bin/niri`). Com terminal a tela de seleção já pergunta — use a flag para instalar sem interação |
| `-h`, `--help` | Mostra a ajuda extraída do cabeçalho do `install.sh` |

As mesmas opções valem para o bootstrap, por exemplo
`sudo bash /tmp/msbos.sh --gpu-profile nvidia`.

## O que acontece durante a instalação

O `install.sh` descobre `scripts/[0-9][0-9]-*.sh` em ordem e executa:

| Etapa | Resumo |
|---|---|
| `10-gpu.sh` | Detecta Intel/AMD/NVIDIA (inclusive híbridos) e instala o driver adequado |
| `20-stack.sh` | Habilita o RPM Fusion, instala niri, Noctalia, greetd, áudio, utilitários, apps GNOME, o terminal ghostty e a galeria de apps (LinuxToys) |
| `25-devtools.sh` | gcc/make, Rust, Node via nvm, pnpm/yarn e virtualização (KVM/libvirt) |
| `30-services.sh` | Coloca o greetd no boot, mascara outros DMs e desativa daemons dispensáveis |
| `40-tuning.sh` | zram, sysctl de memória, compressão btrfs, governor e oomd |
| `50-configs.sh` | Configura niri, Noctalia, tema dark do GNOME, greetd/PAM, wallpapers, Zed, zsh e apps padrão |
| `60-agent-skill.sh` | Instala o helper privilegiado (polkit), as listas de root e a skill `msbos` para agentes de IA |

Detalhes de cada etapa: [Arquitetura e etapas](arquitetura.md).

**Nada é parado na sessão atual.** Numa VM ou máquina já em uso, o desktop atual continua
funcionando até o reboot; o greetd assume o boot na próxima inicialização, e nada é removido
na sessão viva.

Cada etapa concluída deixa um marcador em `/var/lib/msbos/steps/`. Se uma etapa falhar,
o instalador mostra o código de erro, o histórico e como retomar.

## Zoom do niri (opcional)

O niri do Fedora não tem zoom. O msbos traz um fork opcional com zoom de acessibilidade por
output, **desligado por padrão**: a etapa `55-niri-zoom.sh` só roda quando a instalação é
chamada com `--with-niri-zoom`.

```bash
sudo bash /tmp/msbos.sh --with-niri-zoom   # instalando pelo bootstrap
./install.sh --with-niri-zoom              # instalando pelo clone
```

Num sistema que já tem o msbos dá para rodar só essa etapa, sem repetir as outras:

```bash
sudo env WITH_NIRI_ZOOM=1 bash scripts/55-niri-zoom.sh
```

A etapa:

- compila o commit fixado do PR [niri#3246](https://github.com/niri-wm/niri/pull/3246) + o
  patch local do msbos num container Fedora 44 — precisa de `podman` e de rede, e leva alguns
  minutos;
- instala o binário em `/usr/local/bin/niri`; o `/usr/bin/niri` do pacote fica intacto;
- cria `~/.config/niri/zoom.kdl` e acrescenta `include "zoom.kdl"` ao `config.kdl` do usuário,
  com backup e validação (se o config ficar inválido, o backup volta);
- instala os helpers `msbos-zoom-reset` e `msbos-niri-zoom-remove`.

A etapa é idempotente: o marcador `/usr/local/share/msbos/niri-zoom.commit` guarda o commit, o
patch e o sha256 do binário, então repetir a instalação com o mesmo commit não recompila. Em
`--dry-run` nada disso acontece — a etapa simula sem rede, sem podman e sem compilar.

**Vale no próximo login.** A sessão em execução continua no niri antigo; saia e entre de novo
(ou reinicie). Para conferir que o binário novo está no lugar:

```bash
command -v niri                 # deve responder /usr/local/bin/niri
cat /usr/local/share/msbos/niri-zoom.commit
```

Os atalhos estão em [Uso diário](uso.md#zoom-do-niri-opcional). Para remover o fork e voltar ao
niri do pacote:

```bash
sudo msbos-niri-zoom-remove
```

## Instalação desatendida (kickstart + primeiro boot)

**Não execute o `install.sh` diretamente no `%post`.** O `%post` roda no chroot do sistema
instalado, sem systemd como PID 1, e o msbos precisa de um sistema já inicializado
(`systemctl daemon-reload`, `runuser`, dconf/gsettings). O caminho certo é um serviço de
primeiro boot que rode o bootstrap depois que o sistema subir — é o que o modo `--firstboot`
prepara (no `%post`, como root):

```bash
bash bootstrap.sh --firstboot --user NOME --with none --agents none
```

Esse comando instala três arquivos e **não** instala o desktop agora:

| Arquivo | Papel |
|---|---|
| `/usr/local/libexec/msbos-firstboot` | helper que roda o bootstrap com `--yes --user NOME` |
| `/etc/systemd/system/msbos-firstboot.service` | oneshot habilitada para o primeiro boot |
| `/etc/msbos/firstboot.conf` | usuário/ref/repo e opções persistidas da instalação (abaixo) |

O firstboot também persiste estas flags; o arquivo existente é mantido, então edite-o para
mudar uma preparação anterior. Sem `--with`, continuam valendo os padrões do catálogo (dev).

| Flag no bootstrap | Chave em firstboot.conf | Padrão |
|---|---|---|
| `--with LISTA` | `MSBOS_WITH` | vazio: catálogo; `none`: sem opcionais |
| `--agents PERFIL` | `AGENTS` | `none` |
| `--gpu-profile PERFIL` | `GPU_PROFILE` | `auto` |
| `--no-greeter` | `NO_GREETER` | `0`; flag grava `1` |
| `--with-niri-zoom` | `WITH_NIRI_ZOOM` | `0`; flag grava `1` |

`TARGET_USER` é obrigatório; `MSBOS_REF`/`MSBOS_REPO` escolhem a origem.
Opções inválidas são recusadas antes de preparar o serviço. `--firstboot --dry-run` não é
suportado e é recusado antes do download; simule com o `install.sh --dry-run` no sistema iniciado.


No primeiro boot a unit baixa e executa o `install.sh` (teto de 2 h). Se der certo, grava o
marcador `/var/lib/msbos/firstboot.done` e se desabilita — o login seguinte já é o desktop do
msbos, pronto para o greetd/niri. Se falhar, ela tenta de novo nos
próximos boots e desiste depois de 3 tentativas (contador em
`/var/lib/msbos/firstboot.attempts`). Ela **nunca reinicia** a máquina.

Acompanhe e confira:

```bash
journalctl -u msbos-firstboot -b        # esta tentativa
journalctl -u msbos-firstboot -b -1     # tentativa anterior, se a atual falhou
ls /var/lib/msbos/steps/                # etapas concluídas pelo install.sh
```

`kickstart/msbos-firstboot.ks` traz um `%post` pronto para colar no seu kickstart (ajuste o
usuário). Em instalação normal, com o sistema já no ar, não use `--firstboot`: rode o bootstrap
com `--yes` como sempre.

## Depois de instalar

Reinicie:

```bash
sudo reboot
```

No próximo boot, a tela do **greetd** deve aparecer com a sessão **niri** disponível. No
primeiro login, o autostart `msbos-greeter-sync` sincroniza a aparência com a tela de
login; o wallpaper aparece no próximo logout/reboot.

Verificações úteis no sistema instalado:

```bash
msbos-doctor                 # diagnóstico completo (somente leitura)
systemctl status greetd          # display manager
journalctl -u greetd -n 30       # log do login
free -h ; zramctl                # swap comprimido ativo
ps aux --sort=-rss | head -12    # maiores consumidores de RAM
```

O shell padrão passa a ser o **zsh**; o grupo `libvirt` só vale no próximo login. Se precisar
repetir o sync da aparência com a tela de login depois de entrar:

```bash
noctalia msg greeter-sync
```

Wallpapers, atalhos, apps padrão e personalização: [Uso diário](uso.md).

## Reexecutar ou retomar

As etapas são idempotentes; rodar de novo é seguro:

```bash
sudo ./install.sh              # tudo, desde o início
sudo bash scripts/50-configs.sh  # só uma etapa
DRY_RUN=1 bash scripts/40-tuning.sh  # simular uma etapa sem root
```

O histórico fica em:

```bash
ls /var/lib/msbos/steps/
```

Para restaurar um arquivo sobrescrito, procure o backup `.msbos-bak` ao lado do original.
Configurações pessoais instaladas com `install_file_once` não são sobrescritas em uma
reexecução; para voltar ao padrão, apague o arquivo e rode a etapa correspondente.

## Próximos passos

- [Uso diário](uso.md) — atalhos, Noctalia, tema e configs.
- [Arquitetura e etapas](arquitetura.md) — como o instalador funciona por dentro.
- [Solução de problemas](solucao-de-problemas.md) — se algo falhar.
