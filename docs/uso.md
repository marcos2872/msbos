# Uso diário

[Português](uso.md) · [English](uso.en.md)

Depois do reboot, o **greetd** apresenta a sessão **niri**. O Noctalia v5 desenha a barra, o
launcher, as notificações, o OSD e a tela de bloqueio; os apps do KDE continuam disponíveis e
usam o **Breeze Dark**.

## Atalhos

Os atalhos abaixo são os padrões instalados em `~/.config/niri/config.kdl`. Se você editar o
arquivo, suas escolhas são preservadas nas reexecuções do instalador.

### Noctalia e apps

| Atalho | Ação |
|---|---|
| `Super+Space` ou `Super+D` | Launcher do Noctalia |
| `Super+S` | Control center |
| `Super+Shift+Comma` | Configurações do Noctalia |
| `Super+P` | Gerenciador de monitores (plugin Niri Displays) |
| `Alt+Tab` | Window switcher (segura para navegar) |
| `Super+Alt+L` | Bloquear a sessão |
| `Super+T` / `Super+Shift+T` | Terminal (alacritty) |
| `Super+B` | Brave |
| `Super+E` | Zed |
| `Print` | Screenshot (interface do niri) |
| `Ctrl+Print` | Screenshot da tela inteira |
| `Alt+Print` | Screenshot da janela em foco |
| `Super+Shift+D` | Alterna o modo desktop comum (tudo flutuante) |

### Janelas e colunas (niri)

| Atalho | Ação |
|---|---|
| `Super+O` | Overview |
| `Super+Q` | Fechar a janela |
| `Super+Setas` ou `Super+H/J/K/L` | Focar coluna/janela |
| `Super+Ctrl+Setas` ou `Super+Ctrl+H/J/K/L` | Mover coluna/janela |
| `Super+Shift+Setas` ou `Super+Shift+H/J/K/L` | Focar o monitor vizinho |
| `Super+Shift+Ctrl+Setas` ou `Super+Shift+Ctrl+H/J/K/L` | Mover a coluna para outro monitor |
| `Super+R` / `Super+Shift+R` | Alternar largura predefinida da coluna (para frente/para trás) |
| `Super+Ctrl+Shift+R` | Alternar altura predefinida da janela |
| `Super+Ctrl+R` | Resetar a altura da janela |
| `Super+Minus` / `Super+Equal` | Diminuir/aumentar a largura da coluna |
| `Super+Shift+Minus` / `Super+Shift+Equal` | Diminuir/aumentar a altura da janela |
| `Super+F` | Maximizar a coluna |
| `Super+Shift+F` | Tela cheia |
| `Super+M` | Maximizar a janela até as bordas |
| `Super+Ctrl+F` | Expandir a coluna até a largura disponível |
| `Super+C` / `Super+Ctrl+C` | Centralizar a coluna / as colunas visíveis |
| `Super+V` | Alternar janela flutuante |
| `Super+Shift+V` | Alternar o foco entre flutuantes e tiling |
| `Super+W` | Alternar a coluna para abas |
| `Super+Comma` / `Super+Period` | Consumir a janela na coluna / expulsar da coluna |
| `Super+BracketLeft` / `Super+BracketRight` | Consumir ou expulsar para a esquerda/direita |
| `Super+Shift+Slash` | Overlay de atalhos |
| `Super+Shift+P` | Desligar os monitores |
| `Super+Shift+E` ou `Ctrl+Alt+Delete` | Sair do niri |
| `Super+Escape` | Inibir atalhos do compositor |

### Áreas de trabalho

| Atalho | Ação |
|---|---|
| `Super+1`…`Super+9` | Ir para a área de trabalho 1…9 |
| `Super+Ctrl+1`…`Super+Ctrl+9` | Mover a coluna para a área 1…9 |
| `Super+U` / `Super+I` ou `Super+Page_Down` / `Super+Page_Up` | Área de trabalho abaixo/acima |
| `Super+Ctrl+U` / `Super+Ctrl+I` | Mover a coluna para a área abaixo/acima |
| `Super+Shift+U` / `Super+Shift+I` | Mover a área de trabalho abaixo/acima |
| `Super+Home` / `Super+End` | Primeira/última coluna |
| `Super+Ctrl+Home` / `Super+Ctrl+End` | Mover a coluna para a primeira/última posição |

O restante (scroll do mouse com `Super`, redimensionamento, etc.) segue os defaults do niri.
A referência completa do compositor está em <https://github.com/YaLTeR/niri/wiki>.

## Zoom do niri (opcional)

Com a instalação feita com `--with-niri-zoom`, o compositor ganha zoom de acessibilidade por
monitor. Para instalar depois num sistema que já tem o msbos, o passo a passo está em
[instalação](instalacao.md#zoom-do-niri-opcional).

A tela de seleção do instalador pergunta isso no fim: **niri padrão** (o pacote do Fedora, opção
já marcada) ou **niri com zoom** (o fork do msbos em `/usr/local/bin/niri`, com o pacote do
sistema intacto). Sem terminal vale o padrão; o caminho não interativo é `--with-niri-zoom`.

| Atalho | Ação |
|---|---|
| `Super+Alt+scroll` | Ajusta o zoom no monitor focado |
| `Super+Alt+=` / `Super+Alt+-` | Zoom in/out pelo teclado |
| `Super+Alt+0` | Destrava e volta para 1.0 |
| `Super+Alt+Z` | Trava/destrava o ponto focal |

O viewport ancora no cursor e **não** segue o mouse sozinho. Segure `Super` e mova o mouse para
fazer o pan; ao soltar, o zoom fica parado no último ponto. O `Super+Alt+scroll` também segura o
`Super`, então o zoom acompanha o cursor durante o gesto e para quando você solta.

O msbos configura `zoom-filter-threshold 4.0`: até 4× a ampliação é interpolada (suave, sem
blocos) e só de 4× até o `max-zoom` de 6× o niri usa o pixel "crisp". O padrão do niri é 2.0, o
que deixava a tela quadriculada já em 2×. Para mudar, edite `~/.config/niri/zoom.kdl`.

Para remover o fork e voltar ao niri do pacote:

```bash
sudo msbos-niri-zoom-remove
```

## Modo desktop comum (tudo flutuante)

O niri é um compositor de **tiling rolável**: janelas viram colunas e a área de trabalho rola na
horizontal. Não existe um "desligar o tiling" — mas dá para fazer o desktop se comportar como um
comum, com todas as janelas **flutuantes** (no niri, janela flutuante vive num espaço 2D normal:
sem colunas e sem scroll).

O msbos entrega isso como um interruptor, em vez de config fixa:

```bash
msbos-niri-float on       # tudo flutuante (desktop comum)
msbos-niri-float off      # volta ao tiling rolável
msbos-niri-float          # alterna
msbos-niri-float status   # mostra o modo atual
```

Ou pelo atalho **`Super+Shift+D`**. A troca é imediata: o helper reescreve o fragmento
`~/.config/niri/float-all.kdl` (incluído pelo `config.kdl`) e o niri recarrega sozinho — nenhuma
janela é fechada e o estado sobrevive a logins.

As janelas **já abertas** também mudam de modo: a window-rule só alcança as próximas, então o
helper converte as existentes uma a uma via IPC (no `off`, elas voltam para o tiling). É
idempotente: rodar `on` de novo não muda nada se já está tudo flutuando.

Com o modo ligado:

| Atalho | Ação |
|---|---|
| `Super` + botão esquerdo | Arrasta a janela |
| `Super` + botão direito | Redimensiona |
| `Super+M` | Maximiza até as bordas da tela |
| `Super+V` | Devolve a janela focada ao tiling (só ela) |
| `Super+Shift+V` | Alterna o foco entre flutuantes e tiling |

O que você perde: não há snap de metade de tela por atalho (como no KDE) — dois apps lado a lado
viram trabalho manual com o mouse. Workspaces, `Alt+Tab`, `Super+P` dos monitores, barra e lock
screen continuam iguais.

## Noctalia v5

O Noctalia é o shell do desktop: barra, launcher, notificações, OSD, control center, lock
screen e wallpaper. O visual padrão é uma **barra translúcida no topo** com a paleta builtin do
Noctalia (`Noctalia`, a mesma que o shell usa sem personalização): itens sem ícone, cápsula do
System Monitor no início, taskbar no centro, painéis em vidro e animações mais rápidas. O dock
fica desligado — os apps abertos aparecem na taskbar.

### As duas camadas de configuração

O Noctalia v5 monta a configuração em camadas. No msbos há duas que importam:

| Camada | Arquivo | O que contém | Quem escreve |
|---|---|---|---|
| Estilo | `~/.config/noctalia/config.toml` | Tema, paleta, barra, dock, painéis, animações | msbos (instalado uma vez; você pode editar) |
| Estado/GUI | `~/.local/state/noctalia/settings.toml` | Listas de widgets, wallpaper, plugins, geometria da lock screen, `[dock]` persistido | A GUI do Noctalia |

O `settings.toml` é lido **por último** e vence chave a chave. Por isso, se uma mudança de
aparência “não pega”, quase sempre existe uma chave repetida nele. O `config.toml` guarda o
estilo; o `settings.toml` guarda o que a GUI reescreve. Evite editar o `settings.toml` à mão.

Arquivos complementares em `~/.config/noctalia/`:

- `90-greeter-sync.toml` — liga o Auto-Sync da aparência com a tela de login (o msbos
  atualiza este arquivo).
- `91-widget-control-center.toml` — ícone do control center na barra (renderizado com o home
  do usuário).
- Paleta: o msbos **não** embarca nenhuma. O tema usa a builtin do Noctalia, e uma paleta
  escolhida na GUI (Configurações → Aparência) fica no `settings.toml`, que vence o
  `config.toml` — então ela sobrevive às reexecuções do instalador.

Plugins habilitados por padrão no `settings.toml`: **tmelik/system-monitor** (a cápsula do
início da barra, com CPU, GPU, RAM, disco e rede no mesmo widget; clique esquerdo abre a aba
Sistema do control center) e **raycursive/niri-displays** (monitores, em `Super+P`). Plugins de
comunidade ficam em `~/.local/state/noctalia/plugins/`; plugins locais ficam em
`~/.local/share/noctalia/plugins/` (o do msbos — `niri-displays` — é copiado de
`assets/noctalia/`). O instalador só copia um plugin se ele ainda não existir.

Os plugins de chat/agente saíram do msbos. Se um `agent-usage` (ou o antigo `opencode-go`)
estiver instalado no seu home, o instalador o arquiva em
`~/.local/share/noctalia/plugin-archives/` e remove o id do `settings.toml` (com backup
`.msbos-bak`); para voltar, basta mover o diretório de volta para `plugins/`.

### Wallpaper

O **Noctalia é o dono do wallpaper**. O padrão é
`/usr/share/msbos-walls/wp11280214-rx7-4k-wallpapers.jpg`, configurado no
`settings.toml`. Troque pelo próprio Noctalia (Configurações → Wallpaper) — a escolha é
persistida e o Auto-Sync a leva para a tela de login.

O helper `msbos-wallpaper` é um **fallback** para sessões sem Noctalia: ele usa `swaybg`
e procura a primeira imagem em ordem alfabética em:

1. `~/.config/msbos-walls/` (usuário, tem precedência)
2. `/usr/share/msbos-walls/` (sistema)

Formatos aceitos: PNG, JPG/JPEG e WebP. Sem imagens, ele usa a cor sólida `#0B0B0D`. O
`spawn-at-startup` do helper está comentado no `config.kdl` justamente porque o Noctalia já
cuida do wallpaper.

## Tema dos apps: Breeze Dark

O msbos não instala um tema próprio. Os apps usam o **Breeze Dark**, o dark padrão do
KDE, e o Noctalia mantém o visual dele (não é Qt/GTK).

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

O msbos instala por padrão **só o sistema**: sessão (niri + Noctalia), áudio, rede, portais,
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
- **Niri**: **padrão** (o pacote do Fedora, já marcado) ou **com zoom** (o fork do msbos em
  `/usr/local/bin/niri`, compilado em container — ver [zoom do niri](#zoom-do-niri-opcional)).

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

- `~/.config/niri/config.kdl`
- `~/.config/noctalia/config.toml`
- `~/.config/alacritty/alacritty.toml`
- `~/.config/fastfetch/config.jsonc`
- `~/.zshrc`
- `~/.config/zed/settings.json` e demais arquivos de `assets/zed/`
- `~/.face` (avatar padrão)
- `~/.config/autostart/sealertauto.desktop` e `org.kde.xwaylandvideobridge.desktop`

Uma reexecução do instalador não sobrescreve esses arquivos. Para voltar ao padrão do
msbos, apague o arquivo e rode a etapa responsável:

```bash
rm ~/.config/niri/config.kdl
sudo bash scripts/50-configs.sh
```

Já os arquivos que o msbos controla — `/etc/xdg/niri/config.kdl`, os assets de tema,
wallpapers, helpers, `90-greeter-sync.toml`, `91-widget-control-center.toml` e a paleta — são
atualizados com backup `.msbos-bak`. O `settings.toml` e os plugins só são instalados se
ausentes.

## Tela de login (greetd + Noctalia Greeter)

O `greetd` substitui o Plasma Login Manager. O **Noctalia Greeter** vem do repositório
comunitário **Terra**; com `--no-greeter`, o greetd usa o greeter padrão em texto e o
Noctalia continua sendo o shell da sessão.

O `90-greeter-sync.toml` liga o **Auto-Sync**: mudanças de wallpaper, paleta, tema e fonte são
copiadas para a tela de login. O instalador habilita o sync sem prompt com uma regra Polkit
restrita à ação do greeter. Numa **reinstalação** (com o Noctalia já rodando), ele dispara um
**Sync Now** no fim; numa **instalação limpa**, o autostart `msbos-greeter-sync` faz o
primeiro sync no login e grava o marcador `~/.local/state/msbos/greeter-sync.done`.

Para repetir manualmente:

```bash
noctalia msg greeter-sync
```

Se o wallpaper não aparecer no login, confira
`/var/lib/noctalia-greeter/sync.toml` e o shell da sessão em `/etc/shells` (o `pkexec` exige
o shell listado). Mais detalhes em
[Solução de problemas](solucao-de-problemas.md#wallpaper-nao-aparece-na-tela-de-login).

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
`plasma-systemsettings`, `polkit-kde`, `xdg-desktop-portal-kde`, `pam-kwallet`, `kde-gtk-config`,
`konsole`) são mantidos. A remoção usa `--no-autoremove` para manter as dependências do shell;
em especial `plasma-workspace-libs`, que traz o módulo **Usuários** do System Settings
(`kcm_users`). Para não abrir o System Settings inteiro — metade dos módulos dele depende do KWin —
o msbos traz o seu próprio app de **Configurações do sistema** (`msbos-configuracoes`, janela
GTK4/libadwaita com sidebar de seções, botão **Configurações** no control center e atalho no
launcher): rede (`nmcli`), bluetooth (`bluetoothctl`), som (`wpctl`), energia, aparência (IPC do
Noctalia + `gsettings`), apps padrão (`xdg-mime`), usuários e os atalhos do niri. Nenhum módulo do
System Settings do KDE é aberto — os que dependiam do KWin não teriam efeito fora do Plasma.
Os atalhos do niri são gerenciados ali pelo `msbos-atalhos`, que grava
`~/.config/niri/atalhos.kdl`, valida com `niri validate` e inclui o fragmento no `config.kdl` —
o arquivo principal não é editado à mão.

Para acompanhar:

```bash
systemctl status msbos-remove-plasma
journalctl -u msbos-remove-plasma -n 50
```

Se a remoção falhar (por exemplo, sem rede no boot), o serviço continua habilitado e tenta de
novo no próximo boot. Com `--skip-remove`, o shell do Plasma permanece instalado, mas o login
já vai para o greetd/niri.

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
