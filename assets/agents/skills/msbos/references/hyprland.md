# Hyprland — configuração e validação

## Arquivos

- **Config do usuário:** `~/.config/hypr/hyprland.conf` (instalada uma vez pelo msbos; é do usuário).
- **Idle/bloqueio:** `~/.config/hypr/hypridle.conf` e `~/.config/hypr/hyprlock.conf` (instalados uma vez).
- O Hyprland **não tem fallback de sistema** (`/etc/xdg`): o que vale é o arquivo do home.
- Recarrega **ao salvar**? Não. Depois de editar: `hyprctl reload` (atalho `Super+Shift+R` no msbos).
- O shell (barra, launcher, dock) é o **quickshell** do msbos: ver `references/quickshell.md`.

## Fluxo seguro de edição

```bash
# 1. backup (ver seguranca.md)
# 2. editar o arquivo
# 3. recarregar
hyprctl reload
# 4. conferir o que o compositor reclamou (erros de sintaxe aparecem aqui)
hyprctl configerrors
# 5. se falhar: restaurar o backup e recarregar de novo
```

`hyprctl configerrors` é a validação de fato: o Hyprland ignora a linha inválida e segue com o
resto, então "não quebrou" não quer dizer "aplicou".

## Sintaxe (hyprlang)

- Linha é `chave = valor` (fora de blocos) ou `chave = valor` dentro de um bloco `nome { ... }`.
- Comentário: `#`. Variável: `$mod = SUPER` (usada como `$mod` nas binds).
- Blocos principais: `general`, `decoration`, `animations`, `input`, `misc`, `xwayland`.
- **Não invente chaves.** Confira `hyprctl --version` e a wiki da versão instalada
  (https://wiki.hyprland.org) antes de usar uma chave que você não tem certeza que existe.
- Chave desconhecida não derruba a sessão: entra em `hyprctl configerrors`.

## Atalhos e binds

```ini
bind = $mod, Return, exec, alacritty
bind = $mod, Q, killactive
bindm = $mod, mouse:272, movewindow
bindel = , XF86AudioRaiseVolume, exec, wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+
```

- `bind` (com repetição), `bindl` (só no press), `bindel` (press e repeat), `bindm` (mouse).
- O executável é o **último** campo e vai até o fim da linha: `exec, swaybg -i /caminho`.
- Atenção: dentro do `exec`, `$` continua sendo variável do hyprlang. Para shell de verdade,
  escreva um script em `~/.local/bin` e chame o script.

Atalhos do msbos: `Super+Space` launcher · `Super+Return` terminal · `Super+B` Brave ·
`Super+E` Zed · `Super+F` Dolphin · `Super+Q` fechar janela · `Super+W` tiling/flutuante ·
`Super+1..5` workspaces · `Super+L` bloquear · `Super+Shift+M` sair · `Print` captura de região.
Antes de **remover ou trocar** um desses, avise: o usuário pode perder o acesso ao terminal ou ao
launcher.

## O que executa comandos (tratar como execução de código)

`exec-once = ...`, `exec = ...` dentro de `bind`, e `windowrule`. Mostre o comando exato na
confirmação, mesmo no modo de confirmação reduzida. Nunca ponha ali nada copiado de fonte externa
sem o usuário ler.

No msbos, o `exec-once` sobe: `quickshell` (shell), `msbos-wallpaper`, `hypridle`,
`/usr/libexec/hyprpolkitagent` e o `dbus-update-activation-environment`. **O agente polkit depende
disso**: sem ele o `pkexec` não abre a janela de senha.

## Monitores

- Liste com `hyprctl monitors all` (nome, modo, escala, posição).
- Mudar modo/escala/posição pode deixar o monitor sem imagem. **Sempre peça confirmação**.
- A config do msbos usa uma regra só: `monitor = , preferred, auto, 1`. Para multi-monitor,
  acrescente uma linha por monitor com o **nome exato** que o `hyprctl` mostrou.

## Bloqueio e idle

`hypridle` roda um `listener` por tempo; ao estourar, chama `loginctl lock-session`, que dispara o
`hyprlock`. Os tempos ficam em `~/.config/hypr/hypridle.conf` (padrão: bloqueia em 5 min, apaga o
monitor em 10). Não mexa em `lock_cmd` sem necessidade: é o que amarra o idle ao bloqueio.

## Depois de mudar

Peça ao usuário para conferir visualmente. Se algo estiver errado, restaure o backup
(`cp -a` do backup para o original) e rode `hyprctl reload`.
