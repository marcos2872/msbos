# Configurações do sistema (msbos)

Botão do control center do Noctalia que abre o **app de Configurações do
msbos** (`msbos-configuracoes`): janela própria em GTK4/libadwaita, com sidebar
de seções, arrastável e com botão de fechar.

O app não abre módulos do System Settings do KDE. Cada seção fala direto com o
sistema:

| Seção | Backend |
|---|---|
| Aparência | IPC do Noctalia (tema, papel de parede) + `gsettings` (fontes, ícones, cursor) |
| Rede | `nmcli` (Wi-Fi, conexões salvas) |
| Bluetooth | `bluetoothctl` |
| Som | `wpctl`/`pactl` |
| Energia | `tuned-adm`, sysfs (bateria) |
| Atalhos do niri | `msbos-atalhos` (grava e valida `~/.config/niri/atalhos.kdl`) |
| Apps padrão | `xdg-mime`/`mimeapps.list` |
| Usuários | leitura (`/etc/passwd`); ações de root ficam no helper privilegiado |
| Sobre | `/etc/os-release`, `uname`, `niri --version`, `noctalia --version` |

## Entradas

| Entrada | Tipo | O que faz |
|---|---|---|
| `msbos/configuracoes:control-center` | shortcut | botão "Configurações" no control center → `msbos-configuracoes` |

Abre também por `~/.local/share/applications/msbos-configuracoes.desktop`
(launcher) e pelo terminal (`msbos-configuracoes`).

## Por que não é uma página da janela de Settings

O Noctalia compila as seções daquela janela no próprio shell: um plugin só pode
declarar `widget`, `shortcut`, `launcher_provider`, `desktop_widget`, `panel`,
`layer` e `service` — não existe `[[settings_page]]`. Por isso o msbos traz o
próprio app (janela toplevel) em vez de uma página injetada.

## IPC

```bash
noctalia msg plugin msbos/configuracoes:control-center all toggle
```

## Requisitos

- `msbos-configuracoes` em `/usr/local/bin` (instalado pelo `50-configs.sh`)
- `msbos-atalhos` (idem)
- niri, para o `niri validate` dos atalhos
