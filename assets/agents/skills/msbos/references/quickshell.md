# quickshell — o shell do msbos (barra, launcher, dock)

> Este arquivo descreve só o que o msbos documenta. Antes de mexer em algo que você não conhece,
> consulte a documentação do quickshell (https://quickshell.org) da **versão instalada**
> (`rpm -q quickshell`) e leia os `.qml` do próprio repo. Não invente propriedades.

## O que é

O shell do msbos é escrito em **QML** (Qt 6) e roda no **quickshell**. Ele é dividido em cinco
arquivos, todos em `~/.config/quickshell/`:

| Arquivo | Papel |
|---|---|
| `shell.qml` | entrada: carrega Bar, Launcher e Dock |
| `Bar.qml` | barra superior (workspaces, título da janela, bandeja, relógio) |
| `Launcher.qml` | busca de aplicativos (o "Spotlight"), abre com `Super+Space` |
| `Dock.qml` | dock flutuante na borda de baixo, com os apps fixos |
| `Theme.qml` | paleta e medidas compartilhadas |

## Dono dos arquivos

Os cinco `.qml` são **do msbos**: o instalador (`50-configs.sh`) sobrescreve a cada execução, com
backup `.msbos-bak`. **Não edite** para "personalizar": a próxima execução do instalador desfaz.
Se o usuário quer uma mudança permanente, ela tem que entrar no repositório (assets/quickshell).

## Recarregar

O quickshell **faz hot-reload** ao salvar qualquer `.qml` da pasta. Se travar:

```bash
pkill quickshell && quickshell &
```

## IPC (como o Hyprland conversa com o shell)

O launcher expõe um `IpcHandler` chamado `launcher`:

```bash
quickshell ipc call launcher toggle    # abre/fecha (é o que o Super+Space faz)
quickshell ipc call launcher close
```

Antes de inventar um atalho novo, veja se já não existe um `ipc call` para isso.

## Ao editar QML (validação)

1. Backup do arquivo (`seguranca.md`).
2. Editar **um componente por vez**.
3. O quickshell recarrega sozinho; se o QML tiver erro, ele **não** desenha e escreve o erro no
   terminal que o subiu (`journalctl --user -u quickshell` não existe: ele é um `exec-once` do
   Hyprland, então o erro aparece em `~/.local/state/quickshell.log` se o script gravar, ou em
   nada). Na dúvida, rode `quickshell` na mão num terminal para ver o erro.
4. Conferir visualmente com o usuário.

Erro de QML é silencioso na tela (barra desaparece). Por isso: mudança pequena, um componente por
vez, e o usuário olhando.

## Tema

Os apps seguem o **Breeze Dark** (Qt via `~/.config/kdeglobals`, GTK via dconf e `settings.ini`).
O shell tem paleta própria em `Theme.qml` (fundo `#0B0B0D`, texto claro, destaque azul). Se o
usuário reclamar de um app com cores erradas, o problema está em `kdeglobals` ou em
`QT_QPA_PLATFORMTHEME`, não no shell.
