# ISO de instalação

O msbos também pode ser instalado a partir de uma **ISO própria**: o netinst do Fedora Everything
com um kickstart embutido, que instala o sistema base e deixa o msbos pronto para o primeiro boot.
Ela **não substitui** o caminho normal (`install.sh` sobre um Fedora já instalado) — é um atalho
para quando você não quer instalar o Fedora à mão.

[English](iso.en.md)

## O que a ISO faz

- Boota o **Anaconda do Fedora** (o netinst oficial, com shim e grub assinados — Secure Boot
  continua funcionando), já preenchido com idioma `pt_BR.UTF-8`, teclado `br-abnt2`, fuso
  `America/Sao_Paulo`, rede por DHCP e SELinux em enforcing.
- Para no hub com **duas coisas pendentes, de propósito**: o **destino do disco** e a **criação
  do usuário**. É o que evita apagar o disco errado e terminar sem senha — a senha é digitada
  ali, nunca embutida na ISO.
- No fim da instalação, o `%post` baixa o `bootstrap.sh` do GitHub e arma o `msbos-firstboot`:
  o que falta instalar (os itens de terceiro) e toda a configuração acontecem no **primeiro boot**,
  com a rede e o systemd no ar — o `%post` roda em chroot, sem systemd como PID 1.
- A maior parte do stack **já vem instalada pelo Anaconda**: o `%packages` do kickstart é gerado por
  `iso/build.sh` a partir de `scripts/20-stack.sh` (CORE, UTILS, APPS_GNOME, TERM_PKGS) e
  `25-devtools.sh` (DEV_CLI) + os pacotes Fedora-nativos da seleção — 117 hoje, todos resolvendo
  com os repos do Fedora. É por isso que o primeiro boot ficou curto.
- A seleção de apps é **fixa na ISO**: não há nenhuma pergunta no primeiro boot, e o spoke
  "Seleção de programas" fica **escondido** no Anaconda (`hidden_spokes`), porque mudá-lo ali
  troca o conjunto de pacotes e quebra o `%post`.
- A **conta root fica habilitada**: o spoke "Senha de root" aparece no hub e a senha é digitada
  ali — nada de senha (nem hash) dentro da ISO.

## Seleção fixa

| Item | Valor |
|---|---|
| Apps opcionais (`--with`) | `brave, office, localsend, print, sshorch, kitcli, gcc, rust, node, python, gh, postgres, azcli, containers, terraform, virt, zed, datagrip` |
| Agente de IA (`--agents`) | `pi` |
| Base do sistema | `@^custom-environment` (core + standard + networkmanager) — o Fedora 45 não tem mais o environment `minimal-environment` |
| Disco | escolhido por você no Anaconda (automático + btrfs, **sem swap**: o zram cuida) |

O `terraform` vem do repo oficial da HashiCorp (`assets/yum.repos.d/hashicorp.repo`, ligado só
quando esse item está na seleção) porque o Fedora deixou de empacotá-lo.

O primeiro boot leva **cerca de 40 minutos** com essa lista (dnf + downloads) e precisa de rede.
Acompanhe com `journalctl -u msbos-firstboot -f`.

## Gerar a ISO

```bash
sudo bash iso/build.sh          # baixa o netinst do Fedora 45 e gera a ISO
bash iso/build.sh --dry-run     # renderiza e valida o kickstart, sem baixar nada
```

| Opção | Efeito |
|---|---|
| `--release N` | release do Fedora (padrão: 45) |
| `--with CSV\|all\|none` | ids do catálogo fixados na ISO (padrão: a seleção acima) |
| `--agents pi\|opencode\|none` | agente de IA fixado (padrão: `pi`) |
| `--ref REF` | ref do msbos no GitHub (padrão: `main`; fixe uma tag para uma ISO reprodutível) |
| `--repo OWNER/REPO` | repositório do msbos (padrão: `marcos2872/msbos`) |
| `--iso PATH` | usa um netinst já baixado (sem conferir o sha256 oficial) |
| `--out DIR` | destino da ISO e do `.sha256` (padrão: `iso/out`) |
| `--work DIR` | cache do netinst e do kickstart (padrão: `iso/work`) |
| `--dry-run` | renderiza o kickstart e valida com `ksvalidator`; não baixa e não gera a ISO |

O script baixa o nome e o sha256 do arquivo no `CHECKSUM` oficial da release (o número do compose
muda: `45-1.4`, `45-1.5`…), confere o download e só então chama o `mkksiso`, que injeta o
kickstart e o `inst.ks=` no cmdline e roda o `implantisomd5` na saída. Requisitos: `lorax`
(`mkksiso`), `pykickstart` (`ksvalidator`), `curl`, `sha256sum` — o próprio script lista o que
falta.

## O que acontece em cada boot

| Momento | O que roda | O que você vê |
|---|---|---|
| Instalação (Anaconda) | base + os 117 pacotes do stack, sem repo de terceiro | hub do msbos, depois a barra de progresso |
| Primeiro boot | `msbos-firstboot`: habilita RPM Fusion/COPRs/HashiCorp, instala o que é de terceiro (brave, office, localsend, sshorch, print, rustup, nvm, zed/vscode, datagrip, terraform, lazydocker) e configura tudo (niri, Noctalia, tema, greetd/PAM, wallpapers) | a **splash do plymouth** mostrando `msbos: <etapa>` (o `getty` só sobe depois, então não aparece login de texto); log completo em `journalctl -u msbos-firstboot` |
| Fim do primeiro boot | restaura o `/etc/issue` e **reinicia sozinho** (contagem de 15 s) | o greetd do Noctalia |
| Boots seguintes | nada | login do Noctalia → sessão niri |

Se o primeiro boot falhar, ele **não reinicia**: a tela mostra o erro, o `/etc/issue` passa a dizer
que a instalação não terminou, e `systemctl start msbos-firstboot` retoma (até 3 tentativas por
boot).

## ISO offline (`--offline`)

Sem rede na instalação e quase nenhuma no primeiro boot:

```bash
sudo bash iso/build.sh --offline --work ~/.cache/msbos-iso
```

O script baixa **todos os RPMs** (117 do stack + `ghostty`, `linuxtoys`, `noctalia-greeter`,
`brave-browser`, `terraform`) para `iso/work/msbos-repo` com `createrepo_c`, e o payload do msbos
(`msbos-payload/`: `bootstrap.sh` + tarball da ref). O kickstart ganha
`repo --name=msbos-local --baseurl=file:///run/install/repo/msbos-repo`, então o Anaconda instala
tudo dali — inclusive os pacotes de terceiro, que no modo online ficam para o primeiro boot.

| Peça | Tamanho |
|---|---|
| Repo local (162 RPMs) | ~656 MB |
| Payload do msbos | ~7 MB |
| ISO final | ~1,9 GB |

O `%post` copia o repo e o payload para `/var/lib/msbos/` e registra
`/etc/yum.repos.d/msbos-local.repo` (`file://`), porque a ISO é desmontada depois do reboot — sem
isso o primeiro boot não teria de onde instalar. O helper apaga tudo no fim (o retry de falha
mantém).

**O que continua precisando de rede:** `rust` (rustup), `node` (nvm), `zed` e `lazydocker` baixam de
release/script oficial no primeiro boot. Falham com aviso, sem derrubar a instalação, e ficam
pendentes até haver rede. `office`, `localsend` e `datagrip` **saíram** da seleção fixa da ISO por
isso.

## Identidade visual

A cara do instalador vem de `assets/iso/product/`, empacotado em `images/product.img` (squashfs)
que o Anaconda desempacota sobre o próprio runtime:

| Arquivo | Efeito |
|---|---|
| `.buildstamp` | `Product=msbos`, `Version=45` — o topo do hub deixa de dizer "Fedora" |
| `etc/anaconda/anaconda.conf` | cópia do arquivo do `anaconda-core` com `hidden_spokes = SoftwareSelectionSpoke` |
| `usr/share/anaconda/pixmaps/fedora.css` | o perfil do Fedora aponta para este caminho: sobrescrever o conteúdo repinta o instalador (dark `#241f31`, accent `#3584e4`) |
| `usr/share/anaconda/pixmaps/{sidebar-bg,sidebar-logo,topbar-bg,anaconda_header}.png` | arte da sidebar/topbar, nas dimensões originais (406x767, 150x69, 1040x132, 119x36) |

O arquivo **precisa** ir em `/images/product.img`: o dracut chama
`anaconda_auto_updates "$repodir/images"`, não olha a raiz da ISO — e passar um diretório
`images/` ao `mkksiso --add` **mescla** com o existente (o `install.img` de 900 MB continua lá).
Ao subir de Fedora, recopie o `anaconda.conf` do RPM novo e reaplique a linha do `hidden_spokes`.

## Testar em VM

```bash
sudo virt-install --name teste-msbos --memory 4096 --vcpus 2 \
  --disk size=24 --cdrom iso/out/msbos-45-x86_64.iso --os-variant fedora45 \
  --graphics spice,gl=on --video virtio,accel3d=yes
```

O niri **rejeita renderização por software** (`llvmpipe`): sem `virtio-gpu` com `accel3d=yes` e
Spice com `gl=on`, a sessão fica em tela preta (veja
[solução de problemas](solucao-de-problemas.md)). Se aparecerem artefatos ou cursor invertido, o
contorno são os três flags de `debug` comentados em `assets/niri/config.kdl`.

## Gravar em pendrive

```bash
sudo dd if=iso/out/msbos-45-x86_64.iso of=/dev/sdX bs=8M status=progress oflag=sync
```

Confira o alvo com `lsblk` antes: o `dd` não pergunta nada. A ISO é híbrida (boota por UEFI e por
BIOS).

## Limites conhecidos

- **Não é assinada por nós.** O shim, o grub e o kernel do netinst seguem assinados, então o
  Secure Boot continua bootando — mas o kickstart embutido não é verificável. Compilar um shim
  próprio é outro projeto.
- **Marca do Fedora.** Uso pessoal é livre; publicar/distribuir a ISO exige seguir a política de
  *Fedora Remix* (ou remover as marcas).
- **Sempre online.** O netinst não guarda os pacotes: a instalação e o primeiro boot precisam de
  rede. Uma variante offline (repo local dentro da ISO) é possível, mas pesa 4–8 GB.
- **Envelhece.** A ISO baixa o msbos da ref `--ref` no primeiro boot: para uma ISO reprodutível,
  fixe uma tag (`--ref v1.2.3`).
- **O primeiro boot é longo** e não é interativo (`--yes`): se faltar rede, a unit tenta de novo
  no próximo boot até três vezes e então se desabilita — `journalctl -u msbos-firstboot` mostra
  onde parou.

## Quando preferir o caminho normal

A ISO é conveniente para máquina nova e para reinstalação rápida. O `install.sh` continua melhor
para: instalar sobre um Fedora que você já configurou, escolher os apps na tela de seleção, mudar
a seleção depois (`./install.sh --with ...`), e rodar em máquina onde você não quer reinstalar o
sistema operacional.
