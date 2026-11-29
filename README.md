<p align="center">
  <img src="assets/branding/msbos-logo.png" alt="Logo do msbos" width="120" height="120">
  &nbsp;&nbsp;&nbsp;
  <img src="assets/branding/msbos-mascot.png" alt="Mascote do msbos" width="120" height="120">
</p>

<h1 align="center">msbos</h1>

<p align="center">
  <strong>Minha distro pessoal baseada no Fedora, com niri + Noctalia v5.</strong><br>
  <a href="README.en.md">English</a> ·
  <a href="https://marcos2872.github.io/msbos/">Site</a> ·
  <a href="docs/index.md">Documentação</a> ·
  <a href="docs/solucao-de-problemas.md">Solução de problemas</a>
</p>

O **msbos** é minha distro pessoal baseada no Fedora: um conjunto de scripts bash
idempotentes que transforma um **Fedora 44/45 já instalado** num desktop enxuto, sem ISO
própria. A instalação segue a **rota C**: em vez de gerar uma ISO, um script de bootstrap
troca o shell do Plasma pelo **niri** (compositor Wayland) e pelo **Noctalia v5**, instala o
driver de GPU e aplica os ajustes de memória e desempenho. Os **apps do KDE continuam** e o
tema dos aplicativos segue o **Breeze Dark**, o dark padrão do KDE.

O foco é um desktop enxuto e de baixo consumo, sem abrir mão dos apps do dia a dia. Não há
meta numérica de RAM: o consumo varia com o kernel, os drivers, a GPU e o hardware.

> **Obrigado a quem torna isso possível.** O msbos é só a cola pessoal entre projetos
> excelentes: o [Fedora Project](https://fedoraproject.org) e a
> [comunidade KDE](https://kde.org) fornecem a base e os aplicativos; o
> [niri](https://github.com/YaLTeR/niri), de **YaLTeR**, oferece o compositor; o
> [Noctalia](https://noctalia.dev) traz o shell e o greeter; e o
> [greetd](https://github.com/kennylevinsen/greetd), de **Kenny Levinsen**, cuida do login.
> Obrigado também a todos os projetos upstream citados nos
> [créditos completos](docs/creditos.md). O msbos é um projeto pessoal, sem afiliação
> com Fedora, KDE, niri ou Noctalia.

## O que é

| Camada | Escolha |
|---|---|
| Base | Fedora 44/45 KDE Plasma Desktop (ou instalação mínima) |
| Sessão gráfica | **niri** — compositor Wayland com tiling rolável |
| Shell | **Noctalia v5** — barra, launcher, notificações, OSD e lock screen |
| Login | **greetd** + Noctalia Greeter (substitui o Plasma Login Manager) |
| Apps | Apps do **KDE** essenciais + o que você marcar na **tela de seleção** do instalador (editores, escritório, navegador, bancos, nuvem…) |
| Tema dos apps | **Breeze Dark** (Qt via `kdeglobals`, GTK via dconf/`settings.ini`) |
| Terminal | **alacritty** translúcido com blur + **zsh** com autocomplete + **fastfetch** enxuto |
| Dev | Rust (rustup), Node LTS via nvm, gcc/make, GitHub CLI, kit CLI (rg/fd/bat/jq/delta/btop/direnv…), KVM/libvirt, agente de IA opcional (`--agents`) |

## Requisitos

- Fedora **44 ou 45** já instalado, **x86_64**, com internet e acesso a `sudo`.
- Base recomendada: **Fedora KDE** (o script remove o shell do Plasma e mantém os apps KDE).
- Alternativa mais enxuta: instalação **mínima** do Fedora (o script adiciona o restante).
- Em VM, é preciso **virtio-gpu com aceleração 3D** e GL no Spice — o niri rejeita
  renderização por software. Veja [VM e GPU](docs/instalacao.md#testar-em-uma-vm).

## Instalação (básico)

Sem clonar o repositório:

```bash
curl -fsSL https://raw.githubusercontent.com/marcos2872/msbos/main/bootstrap.sh -o /tmp/msbos.sh

sudo bash /tmp/msbos.sh --dry-run   # simula tudo (recomendado na 1ª vez)
sudo bash /tmp/msbos.sh             # instala de verdade
sudo reboot
```

Ou com clone (para desenvolvimento):

```bash
git clone https://github.com/marcos2872/msbos.git
cd msbos

./install.sh --dry-run   # simula tudo, sem alterar nada
./install.sh             # instala (pergunta antes de remover o shell do Plasma)
sudo reboot
```

O zoom por output do niri é **opcional**: sem `--with-niri-zoom` o msbos instala o niri do
pacote, que não tem zoom. Para compilar o fork com zoom por monitor, rode a instalação com
`--with-niri-zoom` — passo a passo, requisitos e como remover depois em
[instalação](docs/instalacao.md#zoom-do-niri-opcional).

O instalador avisa antes de agendar a remoção do shell do Plasma; nada é parado na sessão
atual. A troca para o greetd/niri vale no **próximo boot**. **Não** rode o `install.sh` no
`%post` do Anaconda — veja [instalação](docs/instalacao.md).

Depois de reiniciar, a sessão **niri** aparece na tela do greetd. No primeiro login, o
msbos sincroniza a aparência com a tela de login automaticamente; o wallpaper aparece no
próximo logout/reboot (para repetir: `noctalia msg greeter-sync`). Atalhos básicos:
`Super+T` terminal · `Super+Space` launcher · `Super+S` control center · `Super+P` monitores.

## Documentação

| Documento | Conteúdo |
|---|---|
| [Instalação](docs/instalacao.md) | Base, ISOs, VM, bootstrap, opções, Anaconda e primeiros passos |
| [Uso diário](docs/uso.md) | Atalhos do niri/Noctalia, wallpapers, apps padrão, tema e configs pessoais |
| [Arquitetura e etapas](docs/arquitetura.md) | Fluxo dos scripts, as 7 etapas base + migração (e o zoom opt-in), `lib/common.sh`, assets e verificação |
| [Solução de problemas](docs/solucao-de-problemas.md) | dnf, VM/GPU, flatpak, Noctalia, greeter e recuperação |
| [Créditos](docs/creditos.md) | Projetos e pessoas que tornam o msbos possível |
| [Índice](docs/index.md) | Ponto de entrada de toda a documentação |

Toda a documentação tem versão em inglês com sufixo `.en.md` (por exemplo,
[README.en.md](README.en.md) e [docs/index.en.md](docs/index.en.md)).

## Site

**<https://marcos2872.github.io/msbos/>** — apresentação do projeto e documentação em HTML, em
português e inglês, publicada pelo GitHub Pages a cada push na `main`.

A pasta [`web/`](web/) é a fonte do site; ele é **gerado** a partir dos Markdown de `docs/`,
que continuam sendo a fonte do texto, sem CDN e sem dependência externa:

```bash
python3 web/build.py       # regenera as páginas em web/
```

Abra `web/index.html` no navegador. Edite o `.md` (ou `web/assets/css/site.css` para o visual)
e rode o build de novo; não edite os `.html` gerados à mão.

## Licença

[MIT](LICENSE) — use, modifique e redistribua como quiser.
