# Hyprland — configuração e validação

## Arquivos

- **Config do usuário:** `~/.config/hypr/hyprland.lua` (instalada uma vez pelo msbos; é do usuário).
  O compositor desta base (0.57+) lê **Lua** — o antigo `hyprland.conf` do hyprlang **não é mais
  lido**. Se o usuário falar em "hyprland.conf", explique isso antes de editar qualquer coisa.
- **Idle/bloqueio:** `~/.config/hypr/hypridle.conf` e `hyprlock.conf` (esses dois continuam no
  formato `.conf` simples; são projetos separados).
- O Hyprland **não tem fallback de sistema** (`/etc/xdg`): o que vale é o arquivo do home.
- O shell (barra, launcher, dock) é o **quickshell** do msbos: ver `references/quickshell.md`.

## Fluxo seguro de edição

```bash
# 1. backup (ver seguranca.md)
# 2. editar o arquivo
# 3. validar SEM abrir sessão (é o único teste que não depende de GUI)
Hyprland --verify-config          # imprime "config ok" ou a linha do erro
# 4. aplicar na sessão em curso
hyprctl reload
hyprctl configerrors              # o que o compositor recusou ao recarregar
```

`Hyprland --verify-config` lê `~/.config/hypr/hyprland.lua` por padrão. Erro de Lua derruba a
config **inteira** (não é como o hyprlang, que ignorava a linha): valide antes de recarregar.

## Sintaxe (Lua, API `hl.*`)

- Comentário: `--` (linha). Tabela: `{ chave = valor }`.
- `hl.config({ general = {...}, decoration = {...}, input = {...}, misc = {...} })` — opções
  agrupadas pelos mesmos nomes do antigo hyprlang, com `_` no lugar de `-`
  (`gaps_in`, `tap_to_click`, `disable_hyprland_logo`).
- `hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })`.
- `hl.env("NOME", "valor")`.
- `hl.curve(nome, { type = "bezier", points = { {x,y}, {x,y} } })` e
  `hl.animation({ leaf = "windows", enabled = true, speed = 5, bezier = "nome" })`.
- `hl.bind(teclas, acao, { opções })` — a ação é um `hl.dsp.*`, **não** uma string:
  `hl.dsp.exec_cmd("alacritty")`, `hl.dsp.window.close()`, `hl.dsp.window.float({ action = "toggle" })`,
  `hl.dsp.focus({ direction = "left" })`, `hl.dsp.focus({ workspace = 2 })`,
  `hl.dsp.window.move({ workspace = 2 })`, `hl.dsp.window.drag()` (com `{ mouse = true }`),
  `hl.dsp.exit()`, `hl.dsp.reload_config()`.
- `hl.window_rule({ name = "x", match = { class = "^(pavucontrol)$" }, float = true })`.
- `hl.on("hyprland.start", function() hl.exec_cmd("...") end)` — é o `exec-once` daqui.
- `hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })`.
- **Não invente nomes**: a lista de opções válidas está em `/usr/share/hypr/stubs/hl.meta.lua`
  (instalado pelo pacote) e na wiki (<https://wiki.hypr.land>). Chave inexistente = erro na
  validação.

## Atalhos e binds

```lua
local mod = "SUPER"
hl.bind(mod .. " + Return", hl.dsp.exec_cmd("alacritty"))
hl.bind(mod .. " + Q",      hl.dsp.window.close())
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"),
        { locked = true, repeating = true })
```

Atalhos do msbos: `Super+Space` launcher · `Super+Return` terminal · `Super+B` Brave ·
`Super+E` Zed · `Super+F` Dolphin · `Super+Q` fechar janela · `Super+W` tiling/flutuante ·
`Super+1..5` workspaces · `Super+L` bloquear · `Super+Shift+M` sair · `Super+Shift+R` recarregar ·
`Print` captura de região. Antes de **remover ou trocar** um desses, avise: o usuário pode perder
o acesso ao terminal ou ao launcher.

## O que executa comandos (tratar como execução de código)

`hl.exec_cmd(...)` (inclusive dentro do `hl.on("hyprland.start", ...)`) e qualquer ação
`hl.dsp.exec_cmd` em um bind. Mostre o comando exato na confirmação, mesmo no modo de confirmação
reduzida. Nunca ponha ali nada copiado de fonte externa sem o usuário ler.

O msbos sobe no `hyprland.start`: `quickshell` (shell), `msbos-wallpaper`, `hypridle`,
`systemctl --user start hyprpolkitagent.service` e o `dbus-update-activation-environment`.
**O agente polkit depende
disso**: sem ele o `pkexec` não abre a janela de senha.

## Monitores

- Liste com `hyprctl monitors all` (nome, modo, escala, posição).
- Mudar modo/escala/posição pode deixar o monitor sem imagem. **Sempre peça confirmação**.
- A config do msbos usa uma regra só (`hl.monitor` com `output = ""`). Para multi-monitor,
  acrescente uma chamada por monitor com o **nome exato** que o `hyprctl` mostrou.

## Bloqueio e idle

`hypridle` roda um `listener` por tempo; ao estourar, chama `loginctl lock-session`, que dispara o
`hyprlock`. Os tempos ficam em `~/.config/hypr/hypridle.conf` (padrão: bloqueia em 5 min, apaga o
monitor em 10). Não mexa em `lock_cmd` sem necessidade: é o que amarra o idle ao bloqueio.

## Depois de mudar

Peça ao usuário para conferir visualmente. Se algo estiver errado, restaure o backup
(`cp -a` do backup para o original) e rode `hyprctl reload`.
