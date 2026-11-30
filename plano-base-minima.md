# Porte para base mínima — concluído

Registro da decisão (mantido por histórico; o código é a fonte da verdade).

## Decisões

| Tema | Decisão |
|---|---|
| Base recomendada | **Fedora Everything 45, "Minimal Install"** (netinstall). O msbos só adiciona: não há shell, apps nem loja para remover |
| Apps do desktop | **GNOME** (GTK/libadwaita): Nautilus, Text Editor, Papers, Loupe, File Roller, Calculadora, Baobab, Discos, Monitor, Screenshot, Seahorse, Música, Showtime |
| Terminal | **ghostty** (COPR `scottames`, não há pacote oficial no Fedora), no lugar do alacritty e do konsole |
| Tema | **dark padrão do GNOME** (`color-scheme=prefer-dark`, GTK Adwaita, cursor `breeze_cursors`); libadwaita ignora tema de usuário |
| Cofre | **gnome-keyring** (`Secret=gnome-keyring` no `niri-portals.conf`), no lugar do KWallet |
| Polkit | `mate-polkit` (o binário é spawnado pelo config do niri) |
| Remoção do shell do Plasma | **removida do projeto** junto com curadoria, `msbos-remove-plasma`, a unit e o `--skip-remove` |
| Catálogo de opcionais | sobram os extras (Brave/ONLYOFFICE/LocalSend/SSH_Orchestrator) e o grupo de desenvolvimento |

## O que mudou, em commits

1. `feat(stack)` — pacotes, apps GNOME, remoção do caminho KDE.
2. `feat(terminal)` — ghostty, binds do niri, asset do COPR.
3. `feat(tema)` — dark do GNOME, gnome-keyring, apps padrão.
4. `docs` — README, `docs/`, `docs/msbos/`, AGENTS.md, skills, CI (`fedora:45`), site.

## Pendências conhecidas

- O ghostty depende de um COPR de terceiro; se ele sumir, o contorno é compilar do upstream
  (o repo já faz isso no fork do niri, em container).
- Nenhuma instalação real numa VM mínima foi feita ainda: um furo de dependência só aparece lá.
- Não há GUI de configuração (sem System Settings): tema, usuários e monitores são Noctalia +
  arquivos do niri + terminal.
