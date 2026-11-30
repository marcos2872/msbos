# Mapa do porte — base mínima (Fedora Everything 45, "Minimal Install")

Documento de trabalho (não é doc de usuário, não entra no site). Branch: `feat/base-minima-45`.

## Decisões tomadas

| Tema | Decisão |
|---|---|
| Base recomendada | **Fedora Everything 45, "Minimal Install"**. O Fedora KDE deixa de ser a recomendação, mas continua suportado (é o caminho de quem já tem o sistema) |
| Terminal padrão | **ghostty** — substitui o `alacritty` e o `konsole` (que sai de vez) |
| Apps do desktop | **Continuam os do KDE**, com Breeze Dark. A variante GNOME foi avaliada e descartada: `libadwaita` ignora tema de usuário, então "Breeze Dark nos apps" só se sustenta com apps Qt |
| Remoção do shell do Plasma | Continua no repositório, só como caminho de migração (quem vem do KDE) |

## Princípio do porte

Numa base mínima **não existe o que remover**. Quase todo o código de remoção já é guardado por
`rpm -q` (curadoria 2c e a seção 8 do `20-stack.sh`), então na prática ele já é no-op na base
mínima — o porte é sobretudo:

1. **adicionar** o que a base deixou de trazer (pacotes, repo do ghostty, `flatpak`, `zram-generator`);
2. **trocar** o terminal (ghostty) e tudo que aponta para `alacritty`/`konsole`;
3. **reordenar** docs, flags, kickstart e CI para a nova base recomendada.

## Fase 1 — Repositório do ghostty

O ghostty **não está nos repos oficiais do Fedora 45** (só no COPR `scottames/ghostty`, versão
1.4.0). Entra como asset, no mesmo padrão do repo Terra:

- novo `assets/yum.repos.d/copr-ghostty.repo` → `/etc/yum.repos.d/msbos-copr-ghostty.repo`;
- `20-stack.sh` §6 (bloco do Terra) instala o `.repo` antes do pacote; o pacote `ghostty` entra na
  lista de apps default (não no CORE, para poder degradar com aviso se o COPR sumir).

## Fase 2 — Pacotes (`scripts/20-stack.sh`)

### 2.1 Entram

| Onde | O que | Por quê |
|---|---|---|
| `CORE` | `flatpak` | LocalSend (flatpak) e a checagem de malcontent dependem dele |
| `CORE` | `zram-generator` | o `40-tuning.sh` grava `/etc/systemd/zram-generator.conf`; sem o pacote o tuning não vale |
| `CORE` | `plymouth` | `plymouth-theme-spinner` já está no CORE, mas o plymouth em si não |
| bloco KDE | `spectacle` `kinfocenter` `plasma-systemmonitor` `kde-partitionmanager` `elisa-player` `dragon` | passam de opcionais do catálogo a **default** |
| bloco KDE | `ghostty` | terminal padrão (depende da Fase 1) |

### 2.2 Saem

| Pacote | Onde aparecia | Observação |
|---|---|---|
| `konsole` | `KDE_APPS`, `KDE_KEEP` (§8), `msbos-priv` `KEEP_PKGS`, `msbos-doctor`, `tests/agent-skill/run.sh:318` | sai de todas as listas junto com a troca pelo ghostty |
| `alacritty` | `UTILS` | idem; ver Fase 3 |
| `plasma-systemsettings` | `SUPORTE`/`KDE_APPS`, `KEEP_PKGS`, `msbos-doctor:378` | a configuração do desktop é Noctalia + arquivos do niri |
| `plasma-workspace-libs` | `KDE_APPS`, `KEEP_PKGS` | existia só pelo `kcm_users` (ver pendência P1) |
| `kwalletmanager5` | `KDE_OPCIONAIS` (item `kwalletgui`) + entrada no `MSBOS_CATALOGO` | sem GUI do cofre: `ksecretd` + `pam-kwallet` bastam |
| `kglobalacceld` | `SUPORTE` | atalhos globais do Plasma; o msbos usa os do niri |

`kcalc` e `filelight` continuam opcionais no catálogo (sobram 2 itens do grupo "Apps do dia a dia").

### 2.3 Não mexer (já é no-op na base mínima)

- §2c (curadoria): todo `dnf remove` é precedido de `rpm -q`.
- §8 (remoção agendada): `REMOVE_PKGS` só é preenchido se `plasma-desktop`/`plasma-workspace`/
  `plasma-login-manager`/`plasma-setup` existirem — na base mínima a unit nem é habilitada.
- Marcação `dnf mark user`: inofensiva, e ainda protege quem roda sobre o Fedora KDE.

## Fase 3 — Terminal: ghostty

| Arquivo | Mudança |
|---|---|
| `assets/ghostty/config` | **novo**. Paridade com o `alacritty.toml` atual: `background-opacity = 0.85`, `window-padding-x/y = 1`, `font-family = JetBrains Mono`, `font-size = 11.5`, `cursor-style = beam` (+ `cursor-style-blink = false`), cores do fundo `#0B0B0D`/`#F5F5F7`, scrollback 10000. Chaves conferidas no ghostty 1.4.0 (`+show-config --default`); o blur é do niri, não do ghostty |
| `scripts/50-configs.sh` §7 | `install_file_once "ghostty/config" "${TU_HOME}/.config/ghostty/config"` no lugar do alacritty; ajustar o `chown` (linha ~711) |
| `assets/alacritty/` | **removido** (dir inteiro) |
| `assets/niri/config.kdl` | `Mod+T`/`Mod+Shift+T`: `spawn "ghostty"` + `hotkey-overlay-title`; window-rule do terminal com `match app-id="com.mitchellh.ghostty"`; comentários que citam `alacritty.toml` |
| `assets/fastfetch/config.jsonc` | comentário do campo `terminal` |
| `assets/profile.d/msbos-theme.sh` | nada (é tema Qt/GTK), mas revisar se o comentário cita o terminal |
| `assets/libexec/msbos-priv` | `KEEP_PKGS`: troca `konsole` por `ghostty` |
| `assets/libexec/msbos-remove-plasma` | `KEEP_PKGS`/`APP_PKGS`: troca `konsole` por `ghostty` |
| `assets/bin/msbos-doctor` | check do terminal: `konsole` → `ghostty` (linha ~368) e lista de apps essenciais |
| `assets/agents/skills/msbos/references/niri.md`, `propriedade.md`, `SKILL.md`; `assets/agents/skills/noctalia-plugin/references/niri.md` | exemplos com `alacritty` → `ghostty` |
| `tests/agent-skill/run.sh` | listas de pacotes (linhas ~318, ~419-421): `konsole`/`plasma-*` conforme as fases 2 e 3 |
| `assets/applications/*` | nada além da pendência P1 |

App-id do ghostty (Wayland): `com.mitchellh.ghostty`; desktop file: `com.mitchellh.ghostty.desktop`.

## Fase 4 — Tema, cofre e defaults de aplicativo

- `50-configs.sh` §7 (`mime_default`): a lista continua válida — `dragon` e `elisa` passam a estar
  sempre instalados, então os MIME de vídeo/áudio deixam de poder falhar por app ausente.
- `assets/gtk-*`, `dconf`, `kdeglobals`, `profile.d/msbos-theme.sh`: **sem mudança** (o tema Breeze
  Dark continua sendo o do projeto).
- Cofre: **sem mudança** (`kf6-kwallet` + `pam-kwallet` + `Secret=kwallet` no `niri-portals.conf`).
- `50-configs.sh` (linha 43): `etc/xdg/plasma-welcomerc` — na base mínima o plasma-welcome não
  existe; o asset é inofensivo, mas pode ser condicionado a `rpm -q plasma-welcome`.

## Fase 5 — Documentação, flags e CI

| Arquivo | Mudança |
|---|---|
| `install.sh` | cabeçalho (linha 2), bloco "Imagem base" (~linha 28-33) e banner (~125): base = "Minimal Install"; terminal = ghostty |
| `README.md` / `README.en.md` | tabela "O que é" (Base, Terminal) e "Requisitos" (base recomendada) |
| `docs/instalacao*.md` | inverter a recomendação na tabela "Escolha a base"; nota sobre o COPR do ghostty |
| `docs/uso*.md` | atalho `Super+T` = ghostty |
| `docs/arquitetura*.md` | 20-stack (listas), 50-configs (assets), ghostty no lugar de alacritty |
| `docs/solucao-de-problemas*.md` | menções a terminal/alacritty, se houver |
| `AGENTS.md` | seções de arquitetura: `assets/alacritty/`→`assets/ghostty/`, `konsole` fora da proteção, `plasma-systemsettings` fora do stack, base recomendada |
| `kickstart/msbos-firstboot.ks` | comentário de base recomendada (o `%post` não muda) |
| `.github/workflows/ci.yml` | `container: fedora:44` → `fedora:45` nos jobs de container (sintaxe, lint, dry-run, agent-skill) |
| `web/build.py` + `web/*.html` | regenerar depois das docs |

## Pendências (decisão antes de codar)

- **P1 — App "Usuários"**: `assets/applications/msbos-usuarios.desktop` roda `kcmshell6 kcm_users`,
  que vem do `plasma-workspace-libs`. Sem ele, o atalho quebra. Opções: (a) manter o
  `plasma-workspace-libs` só por isso; (b) virar um script `msbos-usuarios` (menu no terminal com
  `passwd`/`chage`/`usermod`); (c) remover o atalho.
- **P2 — Terminal default do sistema**: o niri spawna o terminal direto (não usa `xdg-terminal-exec`),
  mas apps KDE ("Abrir terminal aqui") dependem de um terminal registrado. Definir se entra
  `xdg-terminal-exec` ou um `xdg-settings set default-terminal`.
- **P3 — `plasma-welcomerc`**: condicionar a `rpm -q plasma-welcome` ou deixar como está (inofensivo).
- **P4 — `plymouth`**: confirmar numa instalação mínima se o plymouth já vem; se vier, sai da lista
  do CORE.

## Pacotes default na base mínima

O `CORE` atual (niri, noctalia, greetd, pipewire, portais, polkit, udisks2, gvfs, NetworkManager)
não muda, exceto os três acréscimos da Fase 2.1.

### Terminal, shell e fontes

| Pacote | Para que serve |
|---|---|
| `ghostty` | terminal padrão (GPU, translúcido). **Só existe no COPR `scottames/ghostty`** |
| `zsh` | shell padrão do usuário |
| `zsh-autosuggestions` / `zsh-syntax-highlighting` | autocomplete e coloração |
| `fzf` | busca fuzzy (histórico, arquivos) |
| `bash-completion` | completar comandos em bash (scripts do msbos) |
| `fastfetch` | resumo do sistema no login do shell |
| `jetbrains-mono-fonts` | fonte mono do terminal |
| `google-noto-sans-fonts` / `-mono-fonts` | já no CORE |

### Integração Qt/GTK e tema Breeze Dark

| Pacote | Para que serve |
|---|---|
| `plasma-integration` | platform theme Qt6 "kde": sem ele os apps Qt não leem `kdeglobals` |
| `plasma-breeze` | estilo/widget Breeze (dark) dos apps Qt |
| `breeze-gtk-common` | tema GTK Breeze/Breeze-Dark (`settings.ini`) |
| `breeze-icon-theme` / `breeze-cursor-theme` | ícones `breeze-dark` e cursor `breeze_cursors` |
| `kde-cli-tools` | `kde-open`, `kwriteconfig6` (usado na etapa 50) |
| `dconf` | backend das configurações GTK |
| `polkit-kde` | agente de autenticação gráfico (já no CORE) |
| `redhat-menus` | `/etc/xdg/menus/applications.menu`; sem ele o `kbuildsycoca6` gera cache vazio e o "Abrir com" fica em branco |

### Apps KDE garantidos

| Pacote | Para que serve |
|---|---|
| `dolphin` / `dolphin-plugins` | gerenciador de arquivos + ações extras |
| `kwrite` | editor de texto padrão |
| `okular` | PDF/documentos |
| `gwenview` | imagens |
| `ark` | archives |

### Apps KDE do dia a dia (vindos do catálogo)

| Pacote | Para que serve |
|---|---|
| `spectacle` | captura de tela com anotação |
| `kinfocenter` | informações do sistema |
| `plasma-systemmonitor` | monitor de processos/recursos |
| `kde-partitionmanager` | particionador |
| `elisa-player` | música |
| `dragon` | vídeo |

### KIO e miniaturas

`kio-extras` (SFTP/MTP/SMB + thumbnailers), `kio-admin` ("abrir como administrador"),
`kdegraphics-thumbnailers`, `ffmpegthumbs`.

### Cofre

`kf6-kwallet` (`kwalletd6`/`ksecretd`), `pam-kwallet` (destrava no login pelo PAM do greetd).

### Utilitários

`brightnessctl`, `playerctl`, `ntfs-3g`, `exfatprogs`, `dosfstools`, `swaybg`, `wlsunset`,
`ddcutil`, `pipewire-alsa`, `bluez` (só com adaptador).

## Validação

1. `bash -n` + `shellcheck -S warning` nos arquivos alterados.
2. `./tests/rename-guard.sh` e `./tests/noctalia-settings-guard.sh`.
3. `./install.sh --dry-run` (base atual) e `--dry-run --with niri-zoom`.
4. `tests/agent-skill/run.sh --phase 1` (as listas de pacotes mudaram).
5. VM Fedora Everything 45 "Minimal Install": `--dry-run` e depois instalação real; conferir
   ghostty abrindo no `Mod+T`, `ksecretd` dono do Secret Service e `zramctl` após reboot.
6. `python3 web/build.py` e commit dos HTML.

## Riscos

1. **COPR do ghostty**: sem pacote oficial, o terminal padrão depende de um COPR de terceiro. Se
   sumir, o fallback é compilar do upstream (o repo já faz isso no fork do niri, em container).
2. **Furo silencioso**: na base KDE as dependências esquecidas já estão instaladas; na mínima cada
   esquecimento aparece como app faltando. Só uma instalação mínima real valida.
3. **Sem GUI de configuração**: sem `plasma-systemsettings`, tema/usuários/monitores são Noctalia +
   arquivos do niri (mais a pendência P1).
4. **Download/tempo**: a instalação passa a baixar todo o stack KDE (~1 GB+); a ISO de netinstall
   também exige rede no Anaconda.
