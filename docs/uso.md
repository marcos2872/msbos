# Uso diário

[Português](uso.md) · [English](uso.en.md)

Depois do reboot, o **greetd** (tuigreet) pede usuário e senha e sobe a sessão **Hyprland**.
O **quickshell** desenha a barra superior, o launcher e o dock do msbos; os apps do KDE
continuam disponíveis e usam o **Breeze Dark**.

## Atalhos

Os atalhos abaixo são os padrões instalados em `~/.config/hypr/hyprland.lua`. O arquivo é
instalado **uma vez**: suas escolhas são preservadas nas reexecuções do instalador.

| Atalho | Ação |
|---|---|
| `Super+Space` | Spotlight |
| `Super+V` / `Super+.` | Histórico de clipboard / emoji |
| `Alt+Tab` | Switcher com previews |
| `Super+Ctrl+W` | Trocar o wallpaper |
| `Super+Return` | Terminal (alacritty) |
| `Super+B` | Brave |
| `Super+E` | Zed |
| `Super+F` | Dolphin |
| `Super+Q` | Fechar a janela |
| `Super+W` | Alternar tiling/flutuante da janela |
| `Super+J` | Dividir o grupo (split) |
| `Super+Setas` | Focar a janela na direção |
| `Super+Shift+Setas` | Mover a janela na direção |
| `Super+1`…`Super+5` | Ir para o workspace 1…5 |
| `Super+Shift+1`…`Super+Shift+5` | Mover a janela para o workspace 1…5 |
| `Super` + botão esquerdo / direito | Arrastar / redimensionar a janela |
| `Print` | Captura de região (seletor do shell) |
| `Super+Shift+Print` | Captura da tela inteira |
| `Super+L` | Bloquear (MacLock; o hypridle usa o mesmo bloqueio por inatividade) |
| `Super+L` | Bloquear a sessão |
| `Super+Shift+M` | Sair da sessão |
| `Super+Shift+R` | Recarregar a config do compositor |
| `XF86Audio*` / `XF86MonBrightness*` | Volume, mídia e brilho |

A referência completa do compositor está em <https://wiki.hyprland.org>. O que não estiver
mapeado acima não existe: para adicionar, edite o `hyprland.lua` e rode `Super+Shift+R`.

## O shell: MacShell

O desktop é desenhado pelo **MacShell**, um shell de terceiro (MIT) escrito em Quickshell que
imita o macOS: menu bar no topo, Dock na base, Spotlight, Control Center, notificações, widgets
de desktop, troca de wallpaper e a tela de bloqueio (**MacLock**).

Ele é instalado pela etapa `57-macshell.sh`, **sempre num commit fixo conferido por sha256**
(nada de "última versão"). O msbos não altera o código dele; o que é do msbos é o `hyprland.lua`
(autostart, layer rules do vidro e atalhos).

| Onde | O quê |
|---|---|
| `~/.config/quickshell/MacShell/` | o shell (código instalado) |
| `~/.config/quickshell/MacLock/` | a tela de bloqueio |
| `~/.config/macbar/settings.json` | ajustes do menu bar |
| `~/.config/macdock/settings.json` e `pinned.json` | ajustes do Dock e apps fixados |
| `~/.config/macwidgets/settings.json` | widgets do desktop |
| `~/.local/bin/macshell-start` | o script que o `hyprland.lua` chama no login (reinicia o shell se ele cair) |

O msbos entrega o Dock **discreto** (ícones de 26 px, metade do padrão do MacShell) via
`~/.config/macdock/settings.json`, instalado só uma vez — se você ajustar em *Settings* →
*Desktop & Dock*, a sua escolha vence.

O grosso da configuração é pela **interface**: clique no logo da barra →
*Settings* (ou `qs -c MacShell ipc call settings open`). Lá ficam Dock (tamanho, auto-hide,
ampliação), menu bar, widgets, tema e wallpaper.

Atalhos e IPC (é o que os atalhos do `hyprland.lua` chamam):

```bash
qs -c MacShell ipc call spotlight toggle     # Spotlight (Super+Space)
qs -c MacShell ipc call spotlight clipboard  # histórico da área de transferência (Super+V)
qs -c MacShell ipc call spotlight emoji      # emoji (Super+ponto)
qs -c MacShell ipc call switcher next        # Alt+Tab com previews
qs -c MacShell ipc call screenshot region    # Print
qs -c MacShell ipc call wallpapers toggle    # Super+Ctrl+W
qs -c MacShell ipc call settings open
qs -c MacShell ipc call widgets refresh      # atualiza o clima
```

Se o shell não subir, veja o log: `~/.local/state/macshell/` (e `sh ~/.local/bin/macshell-start`
no terminal mostra o erro na hora).

### Wallpaper

O wallpaper da sessão é do **`msbos-wallpaper`**, que o `exec-once` do Hyprland chama no login.
Ele usa `swaybg` e procura a primeira imagem em ordem alfabética em:

1. `~/.config/msbos-walls/` (usuário, tem precedência)
2. `/usr/share/msbos-walls/` (sistema — o padrão é o wallpaper do repo)

Formatos aceitos: PNG, JPG/JPEG e WebP. Sem imagens, ele usa a cor sólida `#0B0B0D`. Para
trocar, ponha a sua imagem em `~/.config/msbos-walls/` e rode `msbos-wallpaper`; para valer no
login, é só sair e entrar de novo.

## Tema dos apps: Breeze Dark

O msbos não instala um tema próprio. Os apps usam o **Breeze Dark**, o dark padrão do
KDE, e o shell (quickshell) tem paleta própria — ele não é Qt Widgets/GTK.

- **Qt/KDE**: `~/.config/kdeglobals` recebe `ColorScheme=BreezeDark`, `widgetStyle=Breeze`,
  ícones `breeze-dark` e cursor `breeze_cursors`; o `plasma-integration` fornece o platform
  theme Qt via `QT_QPA_PLATFORMTHEME=kde`.
- **GTK**: `~/.config/gtk-3.0/settings.ini` e `gtk-4.0/settings.ini`, o padrão de sistema em
  `/etc/dconf/db/local.d/00-msbos-dark` e o `gsettings` do usuário deixam
  `gtk-theme=Breeze`, `color-scheme=prefer-dark`, `icon-theme=breeze-dark` e cursor
  `breeze_cursors`.
- **Compatibilidade**: o `pam-kwallet` destrava o cofre KWallet no login e o
  `org.freedesktop.secrets` é ativado sob demanda no D-Bus (apps Electron/Tauri também leem
  credenciais); o `xdg-desktop-portal-kde` e o `polkit-kde` continuam instalados para os apps
  KDE.

O instalador só **preenche chaves ainda vazias**. Se você trocar o tema pelo **System
Settings**, essa escolha é sua para sempre: o msbos não regride. Os arquivos de tema que
o projeto controla (GTK, dconf, `profile.d`) são atualizados com backup.

## Nome do sistema (`msbos` em todo lugar)

O sistema se apresenta como **msbos** em qualquer lugar que leia a identidade da distro — o
`hostnamectl`, o "Sobre o sistema" do KDE, o `fastfetch` e os relatórios de bug. Para isso, a
etapa `50-configs.sh` gera um `/etc/os-release` a partir da base do Fedora trocando só
`NAME` e `PRETTY_NAME`:

```
NAME="msbos"
PRETTY_NAME="msbos (base Fedora Linux 45)"
```

`ID`, `ID_LIKE`, `VERSION_ID`, `CPE_NAME` e as chaves `REDHAT_*` **não** mudam: o dnf, os
repositórios e o próprio instalador continuam identificando a base como Fedora (é o que mantém
as atualizações e os relatórios funcionando). Um `fastfetch` fica assim:

```
marcos@msbos
OS: msbos (base Fedora Linux 45) x86_64
```

O `msbos-doctor` avisa em dois casos: quando um upgrade do Fedora deixa a versão citada
defasada, e quando um upgrade do pacote `fedora-release` restaura o symlink do sistema. Rodar a
etapa de novo resolve os dois. Para voltar ao nome original:

```bash
sudo rm /etc/os-release && sudo ln -s ../usr/lib/os-release /etc/os-release
```

O conteúdo original fica em `/etc/os-release.msbos-bak`.

## Apps padrão

O instalador define, para o usuário-alvo:

| Tipo | App |
|---|---|
| Navegador (http/https) | Brave |
| Gerenciador de arquivos | Dolphin |
| Editor de texto | KWrite |
| Imagens | Gwenview |
| PDF | Okular |
| Vídeo | Dragon Player |
| Áudio | Elisa |

Para trocar, use as configurações do KDE ou `xdg-settings`/`xdg-mime`. O instalador define
esses padrões e os reaplica quando você roda a etapa `50-configs.sh` (ou o `install.sh`) de
novo.

## Apps opcionais: a tela de seleção

O msbos instala por padrão **só o sistema**: sessão (Hyprland + quickshell), áudio, rede, portais,
tema Breeze Dark, terminal, shell e os apps KDE que resolvem os arquivos do dia a dia —
**Dolphin**, **Konsole**, **KWrite**, **Okular**, **Gwenview**, **Ark** e as **Configurações do
sistema**. Sem eles o duplo-clique abriria "Abrir com" vazio.

Todo o resto é escolhido na hora de instalar. Com terminal, o `install.sh` abre uma tela:

```
── Apps opcionais ──
  Apps do dia a dia (KDE)
 > [ ] Captura de tela com anotação (Spectacle)
   [ ] Calculadora (KCalc)
   ...
  Desenvolvimento
   [x] Kit CLI (rg, fd, bat, jq, delta, btop, direnv, strace…)
   [x] Compiladores C/C++ (gcc, g++, make)

  11 de 28 marcados · ↑↓ navegam · Espaço marca ·
  a = todos · n = nenhum · Enter confirma
```

- **↑ / ↓** movem o cursor (o `>` marca a linha atual; `k`/`j` também valem);
- **Espaço** marca ou desmarca o item sob o cursor;
- **a** marca tudo, **n** desmarca tudo;
- **Enter** confirma o que está marcado, **Ctrl+C** aborta a instalação.

A tela é desenhada em bash puro (sem `dialog`/`newt`): funciona em SSH, serial e VT.

Depois dos 28 apps a mesma tela faz duas escolhas únicas, também com `↑↓` e Espaço:

- **Agente de IA**: `pi` (Pi + `agents-config` na branch `pi`), `opencode` (CLI do OpenCode +
  `agents-config` na branch `main`) ou **nenhum** (o padrão). O escolhido é instalado na etapa
  `25-devtools.sh`, junto do `sync` do repositório de configurações. Se você já tem um checkout
  do `agents-config` registrado no pi (por exemplo `~/Projetos/agents-config`), o instalador usa
  esse — não cria uma segunda cópia — e só roda o `sync` se ele já estiver na branch certa: sua
  branch de trabalho nunca é trocada.

O que já vem marcado é o perfil de desenvolvedor: kit CLI, compiladores, Rust, Node, Python (com
`uv`), GitHub CLI, cliente PostgreSQL (`psql`, `pg_dump`, `pg_restore`), Azure CLI, AWS CLI v2,
contêineres (podman + lazydocker) e virtualização (QEMU/KVM + libvirt + virt-manager).
**Editores** (Zed, VS Code) e **DataGrip** vêm desmarcados: são escolha sua.

Sem terminal (CI, kickstart, `--yes`) a tela não aparece e valem esses mesmos padrões. Para
escolher sem interação:

```bash
sudo ./install.sh --with zed,vscode,datagrip,brave   # ids separados por vírgula
sudo ./install.sh --with all                          # tudo
sudo ./install.sh --with none                         # só o sistema
```

Os ids são: `spectacle`, `kcalc`, `filelight`, `kinfocenter`, `sysmonitor`, `partitionmanager`,
`elisa`, `dragon`, `kwalletgui`, `brave`, `office`, `localsend`, `sshorch`, `discover`,
`kitcli`, `gcc`, `rust`, `node`, `python`, `gh`, `postgres`, `azcli`, `awscli`, `containers`,
`virt`, `zed`, `vscode`, `datagrip`. Um id errado é recusado antes de qualquer instalação.

Para acrescentar um app depois, rode a etapa de dev com o que você quer (ela é idempotente):

```bash
sudo env MSBOS_WITH=zed,datagrip bash scripts/25-devtools.sh
```

A seleção só **instala** — nunca remove o que você já tem. A única exceção é o Discover/PackageKit:
fora da seleção, ele é removido e as atualizações ficam com o DNF (use `--skip-remove` para
manter).

## Configurações pessoais

Estes arquivos são instalados **somente se ainda não existirem** (`install_file_once`):

- `~/.config/hypr/hyprland.lua`, `hypridle.conf` e `hyprlock.conf`
- `~/.config/alacritty/alacritty.toml`
- `~/.config/fastfetch/config.jsonc`
- `~/.zshrc`
- `~/.config/zed/settings.json` e demais arquivos de `assets/zed/`
- `~/.face` (avatar padrão)
- `~/.config/autostart/sealertauto.desktop` e `org.kde.xwaylandvideobridge.desktop`

Uma reexecução do instalador não sobrescreve esses arquivos. Para voltar ao padrão do
msbos, apague o arquivo e rode a etapa responsável:

```bash
rm ~/.config/hypr/hyprland.lua
sudo bash scripts/50-configs.sh
```

Já os arquivos que o msbos controla — os `.qml` do shell em `~/.config/quickshell/`, o
`hyprland-portals.conf`, os assets de tema, wallpapers e helpers — são atualizados com backup
`.msbos-bak`.

## Tela de login (greetd + gtkgreet)

O `greetd` substitui o Plasma Login Manager e a tela de login do msbos é gráfica: o
**gtkgreet** rodando dentro do **cage** (um compositor mínimo, do tamanho de uma janela), com o
CSS do projeto (`/etc/greetd/msbos-greet.css`) e o wallpaper do msbos ao fundo — cartão escuro de
vidro, campo de senha arredondado e o usuário listado.

O comando vem de `/etc/greetd/config.toml`:

```toml
command = "cage -s -- gtkgreet -c start-hyprland -s /etc/greetd/msbos-greet.css -b /usr/share/msbos-walls/<wallpaper>"
```

- `-c start-hyprland` dispensa escolher sessão: o login vai direto para o compositor (o wrapper
  cuida do watchdog e do `graphical-session.target`).
- `-s` no cage permite trocar de VT (`Ctrl+Alt+F2`), então sempre há saída de emergência.
- `-b` desenha o wallpaper 1:1; em telas com outra resolução o CSS mantém o fundo escuro sólido.

**Fallback de texto**: se o `gtkgreet`/`cage` não estiverem instalados, o `50-configs.sh` escreve o
`tuigreet` no lugar (menu de texto no VT). Para voltar ao texto de propósito, troque a linha
`command` por:

```toml
command = "tuigreet --time --remember --remember-user-session --asterisks --cmd start-hyprland"
```

Depois de qualquer mudança em `/etc/greetd/config.toml`, saia da sessão (ou reinicie) para ver.

Se o login não aparecer, confira `systemctl status greetd` e `journalctl -u greetd -n 50` — o
passo a passo está em
[Solução de problemas](solucao-de-problemas.md#o-login-não-aparece-ou-volta-para-o-greeter).

## Remoção do shell do Plasma

No Fedora KDE, o instalador **agenda** a remoção do shell do Plasma para o próximo boot,
antes do login, via `msbos-remove-plasma.service`. A remoção não acontece na sessão viva
porque os scriptlets do plasmalogin/plasma-* mexem nos serviços systemd e derrubariam a
sessão no meio da transação do dnf.

O shell removido inclui `plasma-desktop`, `plasma-workspace`, `plasma-login-manager` e
`plasma-setup`; `plasma-welcome`, se já instalado, permanece disponível para abertura manual. A
configuração `/etc/xdg/plasma-welcomerc` desativa somente a página de novidades pós-update, sem
desativar o app.

A loja Discover, o notifier e os pacotes `plasma-discover*` só existem se o item **Discover +
PackageKit** for marcado na tela de seleção: aí os pacotes já instalados são mantidos e marcados
como user-installed, e notificações/atualizações via Discover continuam disponíveis. Fora da
seleção, o msbos **remove** Discover e PackageKit e as atualizações ficam com o DNF. Os demais apps KDE
selecionados (Dolphin, Konsole, Kate/KWrite, Okular, Gwenview, Spectacle, Dragon, Elisa…) e os pacotes que
mantêm o visual e os portais do KDE funcionando (`plasma-integration`, `plasma-breeze`,
`kf6-kcmutils` (abre os módulos: `kcmshell6 kcm_users`), `polkit-kde`, `xdg-desktop-portal-kde`, `pam-kwallet`, `kde-gtk-config`,
`konsole`) são mantidos. A remoção usa `--no-autoremove` para manter as dependências do shell;
em especial `plasma-workspace-libs`, que traz o módulo **Usuários** do System Settings
(`kcm_users`). O msbos instala o atalho **Usuários** no launcher
(`~/.local/share/applications/msbos-usuarios.desktop`), que abre o módulo direto com
`kcmshell6 kcm_users` — sem depender do app System Settings do KDE.

Para acompanhar:

```bash
systemctl status msbos-remove-plasma
journalctl -u msbos-remove-plasma -n 50
```

Se a remoção falhar (por exemplo, sem rede no boot), o serviço continua habilitado e tenta de
novo no próximo boot. Com `--skip-remove`, o shell do Plasma permanece instalado, mas o login
já vai para o greetd/Hyprland.

## Atualizações

O msbos não instala atualização automática; o `dnf-automatic` é desativado de propósito. A loja,
o notifier e as notificações do Discover continuam disponíveis; atualize manualmente pelo Discover
ou pelo DNF quando quiser:

```bash
sudo dnf upgrade --refresh
sudo reboot   # necessário para kernel, driver e initramfs
```

Atualizações de firmware também são manuais: se a loja Discover e o suporte do dispositivo
estiverem disponíveis, use a área de firmware; alternativamente, pela linha de comando, `fwupdmgr`:

```bash
sudo fwupdmgr refresh
sudo fwupdmgr update
```

Reexecutar o instalador também é seguro e idempotente:

```bash
sudo ./install.sh
```

Ele reaplica o que falta, preserva suas configs pessoais e atualiza os arquivos que o projeto
controla (com backup). Zed se auto-atualiza pelo instalador oficial e o agente de IA (Pi ou
OpenCode, escolhido com `--agents`) também; o
`lazydocker` pode ser reinstalado pela etapa `20-stack.sh`.

## Próximos passos

- [Solução de problemas](solucao-de-problemas.md) — se algo não funcionar.
- [Arquitetura e etapas](arquitetura.md) — para entender o que cada script faz.
- [Créditos](creditos.md) — os projetos por trás do msbos.
