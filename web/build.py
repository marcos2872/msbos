#!/usr/bin/env python3
# build.py — gera o site de apresentação e documentação do msbos em web/.
#
# Lê os Markdown de docs/ (PT e EN), converte para HTML com um subconjunto de
# Markdown (títulos, listas, tabelas, código, citações, links) e monta as
# páginas com o design system de web/assets/css/site.css.
#
# Uso:
#   python3 web/build.py          # regenera todas as páginas
#   python3 web/build.py --check  # só relata links quebrados, sem escrever
#
# O site não depende de CDN: nenhuma fonte, CSS ou JS externo.

from __future__ import annotations

import html
import itertools
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WEB = ROOT / "web"
REPO = "https://github.com/marcos2872/msbos"

# ─── documentos ──────────────────────────────────────────────────────────────
# (chave, arquivo pt, arquivo en, título no menu, descrição curta)
DOCS = [
    ("index", "docs/index.md", "docs/index.en.md",
     "Índice", "Index",
     "Ponto de entrada de toda a documentação.",
     "Entry point for all documentation."),
    ("instalacao", "docs/instalacao.md", "docs/instalacao.en.md",
     "Instalação", "Installation",
     "Base, ISOs, VM com 3D, bootstrap, opções e kickstart.",
     "Base, ISOs, VM with 3D, bootstrap, options and kickstart."),
    ("uso", "docs/uso.md", "docs/uso.en.md",
     "Uso diário", "Daily use",
     "Atalhos do niri, Noctalia, tema, wallpapers e greeter.",
     "niri shortcuts, Noctalia, theme, wallpapers and greeter."),
    ("arquitetura", "docs/arquitetura.md", "docs/arquitetura.en.md",
     "Arquitetura", "Architecture",
     "Fluxo dos scripts, as etapas, lib/common.sh e assets.",
     "Script flow, the steps, lib/common.sh and assets."),
    ("solucao-de-problemas", "docs/solucao-de-problemas.md", "docs/solucao-de-problemas.en.md",
     "Solução de problemas", "Troubleshooting",
     "dnf, VM/GPU, flatpak, Noctalia, greeter e recuperação.",
     "dnf, VM/GPU, flatpak, Noctalia, greeter and recovery."),
    ("migracao-msbos", "docs/migracao-msbos.md", "docs/migracao-msbos.en.md",
     "Migração", "Migration",
     "Sair de uma instalação anterior sem reinstalar o Fedora.",
     "Move from an earlier install without reinstalling Fedora."),
    ("historico", "docs/historico.md", "docs/historico.en.md",
     "Histórico de nomes", "Name history",
     "As gerações anteriores do nome do projeto.",
     "The earlier generations of the project name."),
    ("creditos", "docs/creditos.md", "docs/creditos.en.md",
     "Créditos", "Credits",
     "Fedora, KDE, niri, Noctalia, greetd e demais upstream.",
     "Fedora, KDE, niri, Noctalia, greetd and other upstreams."),
    ("tecnico", "docs/msbos/README.md", None,
     "Técnico", "Technical",
     "Documento de implementação: orquestrador, etapas, contratos e garantias.",
     "Implementation document: orchestrator, steps, contracts and guarantees."),
    ("tecnico-configuracoes", "docs/msbos/configuracoes.md", None,
     "Técnico · assets", "Technical · assets",
     "Inventário do que é instalado, onde e por qual etapa.",
     "Inventory of what is installed, where and by which step."),
]

BY_KEY = {d[0]: d for d in DOCS}
BY_SRC = {}
for _d in DOCS:
    if _d[1]:
        BY_SRC[_d[1]] = _d[0]
    if _d[2]:
        BY_SRC[_d[2]] = _d[0]

NAV = [
    ("index-page", "Início", "Home", "index.html", "en/index.html"),
    ("instalacao", "Instalação", "Install", "docs/instalacao.html", "en/docs/instalacao.html"),
    ("uso", "Uso", "Usage", "docs/uso.html", "en/docs/uso.html"),
    ("arquitetura", "Arquitetura", "Architecture", "docs/arquitetura.html", "en/docs/arquitetura.html"),
    ("solucao-de-problemas", "Problemas", "Troubleshoot", "docs/solucao-de-problemas.html", "en/docs/solucao-de-problemas.html"),
    ("tecnico", "Técnico", "Technical", "docs/tecnico.html", "docs/tecnico.html"),
]


# ─── utilidades ──────────────────────────────────────────────────────────────

def esc(text: str) -> str:
    return html.escape(text, quote=False)


def strip_tags(text: str) -> str:
    return re.sub(r"<[^>]+>", "", text)


def slugify(text: str) -> str:
    """Mesmo esquema de âncoras do GitHub: minúsculas, sem pontuação, espaços → hífen."""
    text = strip_tags(text)
    text = text.replace("`", "")
    text = text.strip().lower()
    text = re.sub(r"[^\w\s-]", "", text, flags=re.UNICODE)
    return re.sub(r"\s", "-", text)


def rel(from_page: str, target: str) -> str:
    """Caminho relativo entre duas páginas do site (ambas relativas a web/)."""
    base = os.path.dirname(from_page) or "."
    return os.path.relpath(target, base).replace(os.sep, "/")


# ─── Markdown → HTML ────────────────────────────────────────────────────────

FENCE_RE = re.compile(r"^(\s*)(```+|~~~+)\s*([\w+-]*)\s*$")
HEADING_RE = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")
LIST_RE = re.compile(r"^(\s*)([-*+]|\d+[.)])\s+(.*)$")
TABLE_SEP_RE = re.compile(r"^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?\s*$")
HTML_BLOCK_RE = re.compile(r"^\s*<a\s+id=")
CODE_LANG_LABEL = {"": "texto", "text": "texto", "bash": "bash", "sh": "sh",
                   "console": "console", "kdl": "kdl", "toml": "toml",
                   "json": "json", "python": "python", "ini": "ini", "yaml": "yaml"}


class Markdown:
    def __init__(self, src_path: str, page_path: str, lang: str, linkmap):
        self.src = src_path
        self.page = page_path
        self.lang = lang
        self.linkmap = linkmap  # callable(href) -> href
        self.toc: list[tuple[int, str, str]] = []
        self._inline_seq = itertools.count()

    # ── inline ────────────────────────────────────────────────────────────
    def inline(self, text: str) -> str:
        # Cada chamada (inclusive a recursiva do rótulo de link) usa um prefixo
        # de placeholder próprio: assim o texto aninhado não colide com o
        # índice dos fragmentos da chamada externa.
        prefix = f"\x00{next(self._inline_seq)}\x01"
        slots: list[str] = []

        def keep(fragment: str) -> str:
            slots.append(fragment)
            return f"{prefix}{len(slots) - 1}{prefix}"

        # 1. spans de código
        def code_span(m: re.Match) -> str:
            body = m.group(2).strip() if m.group(2).strip() else m.group(2)
            return keep(f"<code>{esc(body)}</code>")

        text = re.sub(r"(`+)(.+?)\1", code_span, text, flags=re.S)

        # 2. autolinks <https://...>
        text = re.sub(
            r"<(https?://[^>\s]+)>",
            lambda m: keep(f'<a href="{esc(m.group(1))}" rel="noopener">{esc(m.group(1))}</a>'),
            text,
        )

        # 3. imagens e links (o rótulo do link recebe a mesma formatação inline)
        def image(m: re.Match) -> str:
            alt, url = m.group(1), m.group(2)
            return keep(f'<img src="{esc(url)}" alt="{esc(alt)}" loading="lazy">')

        def link(m: re.Match) -> str:
            label, url = m.group(1), m.group(2).strip()
            href = self.linkmap(url)
            return keep(f'<a href="{esc(href)}">{self.inline(label)}</a>')

        text = re.sub(r"!\[([^\]]*)\]\(([^)\s]+)\)", image, text)
        text = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", link, text)

        # 4. escapa o resto
        text = esc(text)

        # 5. ênfase
        text = re.sub(r"\*\*(?=\S)(.+?)(?<=\S)\*\*", r"<strong>\1</strong>", text, flags=re.S)
        text = re.sub(r"(?<![\w*])\*(?=\S)(.+?)(?<=\S)\*(?![\w*])", r"<em>\1</em>", text, flags=re.S)
        text = re.sub(r"~~(?=\S)(.+?)(?<=\S)~~", r"<del>\1</del>", text, flags=re.S)

        # 6. restaura os fragmentos desta chamada
        pattern = re.compile(re.escape(prefix) + r"(\d+)" + re.escape(prefix))
        while prefix in text:
            text = pattern.sub(lambda m: slots[int(m.group(1))], text)
        return text

    # ── blocos ────────────────────────────────────────────────────────────
    def render(self, lines: list[str]) -> str:
        out: list[str] = []
        i = 0
        n = len(lines)
        while i < n:
            line = lines[i]
            if not line.strip():
                i += 1
                continue

            m = FENCE_RE.match(line)
            if m:
                indent, marker, lang = len(m.group(1)), m.group(2), m.group(3)
                i += 1
                code: list[str] = []
                while i < n:
                    fm = FENCE_RE.match(lines[i])
                    if fm and fm.group(2)[0] == marker[0] and len(fm.group(1)) <= indent:
                        i += 1
                        break
                    raw = lines[i]
                    cut = min(indent, len(raw) - len(raw.lstrip())) if raw.strip() else 0
                    code.append(raw[cut:] if cut else raw)
                    i += 1
                out.append(self.codeblock("\n".join(code), lang))
                continue

            m = HEADING_RE.match(line)
            if m:
                level = len(m.group(1))
                body = self.inline(m.group(2))
                anchor = slugify(m.group(2))
                if level > 1:
                    self.toc.append((level, anchor, strip_tags(body)))
                out.append(f'<h{level} id="{esc(anchor)}">{body}</h{level}>')
                i += 1
                continue

            if HTML_BLOCK_RE.match(line):
                out.append(line.strip())
                i += 1
                continue

            if line.lstrip().startswith(">"):
                quote: list[str] = []
                while i < n and lines[i].lstrip().startswith(">"):
                    quote.append(re.sub(r"^\s*>\s?", "", lines[i]))
                    i += 1
                inner = self.render(quote)
                out.append(f"<blockquote>{inner}</blockquote>")
                continue

            if line.lstrip().startswith("|") and i + 1 < n and TABLE_SEP_RE.match(lines[i + 1]):
                table, i = self.table(lines, i)
                out.append(table)
                continue

            if LIST_RE.match(line):
                block, i = self.list_block(lines, i)
                out.append(block)
                continue

            # parágrafo
            para: list[str] = []
            while i < n and lines[i].strip():
                nxt = lines[i]
                if FENCE_RE.match(nxt) or HEADING_RE.match(nxt) or HTML_BLOCK_RE.match(nxt):
                    break
                if nxt.lstrip().startswith("|") and i + 1 < n and TABLE_SEP_RE.match(lines[i + 1]):
                    break
                if LIST_RE.match(nxt) and not para:
                    break
                para.append(nxt.strip())
                i += 1
            text = " ".join(para)
            if re.fullmatch(r"\[(Português|English)\]\([^)]+\)\s*·\s*\[(Português|English)\]\([^)]+\)", text):
                continue  # o seletor de idioma do .md vira o toggle do cabeçalho
            out.append(f"<p>{self.inline(text)}</p>")
        return "\n".join(out)

    def codeblock(self, code: str, lang: str) -> str:
        if lang == "mermaid":
            svg = mermaid_svg(code, self.lang)
            if svg:
                return svg
        label = CODE_LANG_LABEL.get(lang, lang or "texto")
        return (
            '<div class="codeblock">'
            f'<div class="codeblock__head"><span class="codeblock__lang">{esc(label)}</span></div>'
            f"<pre><code>{esc(code)}</code></pre>"
            "</div>"
        )

    def table(self, lines: list[str], i: int) -> tuple[str, int]:
        def cells(row: str) -> list[str]:
            row = row.strip()
            if row.startswith("|"):
                row = row[1:]
            if row.endswith("|"):
                row = row[:-1]
            return [c.replace("\\|", "|").strip() for c in re.split(r"(?<!\\)\|", row)]

        header = cells(lines[i])
        aligns = []
        for spec in cells(lines[i + 1]):
            if spec.startswith(":") and spec.endswith(":"):
                aligns.append("center")
            elif spec.endswith(":"):
                aligns.append("right")
            else:
                aligns.append(None)
        i += 2
        rows: list[list[str]] = []
        while i < len(lines) and lines[i].strip().startswith("|"):
            rows.append(cells(lines[i]))
            i += 1

        def style(idx: int) -> str:
            a = aligns[idx] if idx < len(aligns) else None
            return f' style="text-align:{a}"' if a else ""

        thead = "".join(f"<th{style(c)}>{self.inline(h)}</th>" for c, h in enumerate(header))
        body = []
        for row in rows:
            tds = []
            for c in range(len(header)):
                val = row[c] if c < len(row) else ""
                tds.append(f"<td{style(c)}>{self.inline(val)}</td>")
            body.append("<tr>" + "".join(tds) + "</tr>")
        return (
            '<div class="table-wrap"><table><thead><tr>'
            + thead
            + "</tr></thead><tbody>"
            + "".join(body)
            + "</tbody></table></div>"
        ), i

    def list_block(self, lines: list[str], i: int) -> tuple[str, int]:
        n = len(lines)
        first = LIST_RE.match(lines[i])
        base_indent = len(first.group(1))
        ordered = first.group(2)[0].isdigit()
        items: list[list[str]] = []

        while i < n:
            line = lines[i]
            m = LIST_RE.match(line)
            if m and len(m.group(1)) == base_indent and m.group(2)[0].isdigit() == ordered:
                items.append([m.group(3)])
                i += 1
                continue
            if not line.strip():
                # linha em branco só continua a lista se o próximo item/indentação pertencer a ela
                j = i + 1
                while j < n and not lines[j].strip():
                    j += 1
                if j < n:
                    nm = LIST_RE.match(lines[j])
                    ind = len(lines[j]) - len(lines[j].lstrip())
                    if (nm and len(nm.group(1)) == base_indent and nm.group(2)[0].isdigit() == ordered) or ind > base_indent:
                        if items:
                            items[-1].append("")
                        i += 1
                        continue
                break
            ind = len(line) - len(line.lstrip())
            if ind > base_indent and items:
                items[-1].append(line[min(ind, base_indent + 2):])
                i += 1
                continue
            break

        rendered = []
        for body in items:
            inner = self.render(body)
            if inner.startswith("<p>") and inner.count("<p>") == 1 and "<div" not in inner:
                inner = inner[3:].split("</p>", 1)[0]
            rendered.append(f"<li>{inner}</li>")

        tag = "ol" if ordered else "ul"
        start = first.group(2).rstrip(".)")
        attr = f' start="{start}"' if ordered and start.isdigit() and start != "1" else ""
        return f"<{tag}{attr}>" + "".join(rendered) + f"</{tag}>", i


class _Proxy:
    """Reservado para uso futuro; mantido para compatibilidade do módulo."""


# ─── Mermaid (subconjunto estático) ─────────────────────────────────────────
#
# Os diagramas do projeto usam só `flowchart TD|LR` com nós de rótulo simples e
# arestas opcionalmente rotuladas. Renderizamos isso como SVG inline — nada de
# carregar mermaid.js de CDN (o site não tem dependências externas).

MERMAID_NODE_RE = re.compile(r'^\s*([A-Za-z_][\w]*)\s*(\[|\(|\{)?\s*(?:"([^"]*)"|([^\[\](){}<>]*))?\s*(\]|\)|\})?\s*$')


def _mermaid_parse(code: str):
    """Extrai direção, nós e arestas de um flowchart simples."""
    direction = "TD"
    nodes: dict[str, str] = {}
    edges: list[tuple[str, str, str]] = []

    def node(token: str) -> str:
        token = token.strip()
        m = MERMAID_NODE_RE.match(token)
        if not m:
            ident = re.sub(r"[^\w]", "_", token) or "n"
            nodes.setdefault(ident, token)
            return ident
        ident, label = m.group(1), (m.group(3) if m.group(3) is not None else m.group(4))
        label = (label or ident).strip()
        # remove a formatação inline que o Mermaid aceitaria
        label = re.sub(r"<br\s*/?>", " ", label)
        label = label.replace('"', "").strip()
        if ident not in nodes:
            nodes[ident] = label
        return ident

    for raw in code.splitlines():
        line = raw.strip()
        if not line or line.startswith(("%%", "subgraph", "end", "classDef", "class ", "style ", "linkStyle")):
            continue
        m = re.match(r"^(flowchart|graph)\s+(TD|TB|BT|LR|RL)\s*$", line)
        if m:
            direction = "TD" if m.group(2) in ("TD", "TB", "BT") else "LR"
            continue

        # separa a linha em nós e arestas: A[..] -->|rot| B[..] --> C[..]
        parts = re.split(r"\s*-{2,}>\s*(?:\|([^|]*)\|\s*)?", line)
        chain: list[str] = []
        labels: list[str] = []
        for idx, chunk in enumerate(parts):
            if idx % 2 == 0:
                if chunk.strip():
                    chain.append(node(chunk))
            else:
                labels.append((chunk or "").strip())
        for idx in range(len(chain) - 1):
            edges.append((chain[idx], chain[idx + 1], labels[idx] if idx < len(labels) else ""))

    return direction, nodes, edges


def mermaid_svg(code: str, lang: str = "pt") -> str:
    """SVG estático para o subconjunto de flowchart usado na documentação."""
    direction, nodes, edges = _mermaid_parse(code)
    if not nodes:
        return ""

    if direction == "TD":
        # grades simples: um nível por ordem de aparição das arestas
        level: dict[str, int] = {}
        for src, dst, _ in edges:
            level.setdefault(src, 0)
            level[dst] = max(level.get(dst, 0), level[src] + 1)
        for n in nodes:
            level.setdefault(n, 0)
        rows: dict[int, list[str]] = {}
        for n in nodes:
            rows.setdefault(level[n], []).append(n)
        order = sorted(rows)
        cols = max(len(v) for v in rows.values())
        cell_w, cell_h = 230, 88
        gap_x, gap_y = 26, 60
        pad = 18
        width = pad * 2 + cols * cell_w + (cols - 1) * gap_x
        height = pad * 2 + len(order) * cell_h + (len(order) - 1) * gap_y
        pos: dict[str, tuple[float, float]] = {}
        for r_i, lvl in enumerate(order):
            row = rows[lvl]
            total = len(row) * cell_w + (len(row) - 1) * gap_x
            start = (width - total) / 2
            for c_i, ident in enumerate(row):
                pos[ident] = (start + c_i * (cell_w + gap_x), pad + r_i * (cell_h + gap_y))
    else:
        # LR: quebra em linhas (snake) para não esmagar os nós num SVG largo.
        cell_w, cell_h = 165, 70
        gap_x, gap_y = 30, 40
        pad = 18
        ident_list = list(nodes)
        per_row = min(len(ident_list), 4)
        rows_n = (len(ident_list) + per_row - 1) // per_row
        cols = min(per_row, len(ident_list))
        width = pad * 2 + cols * cell_w + (cols - 1) * gap_x
        height = pad * 2 + rows_n * cell_h + (rows_n - 1) * gap_y
        # todas as linhas fluem da esquerda para a direita; a virada de linha é
        # desenhada como uma seta de "quebra" (desce, volta à esquerda, entra).
        pos = {}
        for i, ident in enumerate(ident_list):
            row_i, col_i = divmod(i, per_row)
            pos[ident] = (pad + col_i * (cell_w + gap_x), pad + row_i * (cell_h + gap_y))

    def wrap(label: str, limit: int) -> list[str]:
        words = label.split()
        lines: list[str] = []
        cur = ""
        for w in words:
            if cur and len(cur) + 1 + len(w) > limit:
                lines.append(cur)
                cur = w
            else:
                cur = f"{cur} {w}".strip()
        if cur:
            lines.append(cur)
        return lines or [""]

    edge_svg = []
    for src, dst, label in edges:
        x1, y1 = pos[src]
        x2, y2 = pos[dst]
        label_anchor = "middle"
        if direction == "TD":
            ax, ay = x1 + cell_w / 2, y1 + cell_h
            bx, by = x2 + cell_w / 2, y2
            mid_y = (ay + by) / 2
            d = f"M {ax:.1f} {ay:.1f} L {ax:.1f} {mid_y:.1f} L {bx:.1f} {mid_y:.1f} L {bx:.1f} {by - 8:.1f}"
            lx, ly = ax + 12, mid_y + 5
            label_anchor = "start"
            head = f"M {bx - 4.5:.1f} {by - 8:.1f} L {bx + 4.5:.1f} {by - 8:.1f} L {bx:.1f} {by:.1f} Z"
        else:
            same_row = abs(y1 - y2) < 1
            if same_row:  # sai à direita, entra à esquerda
                ax, ay = x1 + cell_w, y1 + cell_h / 2
                bx, by = x2, y2 + cell_h / 2
                mid_x = (ax + bx) / 2
                d = f"M {ax:.1f} {ay:.1f} L {mid_x:.1f} {ay:.1f} L {mid_x:.1f} {by:.1f} L {bx - 8:.1f} {by:.1f}"
                lx, ly = mid_x, by - 9
                label_anchor = "middle"
                head = f"M {bx - 8:.1f} {by - 4.5:.1f} L {bx - 8:.1f} {by + 4.5:.1f} L {bx:.1f} {by:.1f} Z"
            else:  # quebra de linha: desce, corre na horizontal e entra pelo topo
                ax, ay = x1 + cell_w / 2, y1 + cell_h
                bx, by = x2 + cell_w / 2, y2
                mid_y = (ay + by) / 2
                d = f"M {ax:.1f} {ay:.1f} L {ax:.1f} {mid_y:.1f} L {bx:.1f} {mid_y:.1f} L {bx:.1f} {by - 8:.1f}"
                lx, ly = (ax + bx) / 2, mid_y - 7
                head = f"M {bx - 4.5:.1f} {by - 8:.1f} L {bx + 4.5:.1f} {by - 8:.1f} L {bx:.1f} {by:.1f} Z"
        edge_svg.append(
            f'<path d="{d}" fill="none" stroke="rgba(139,137,240,.45)" stroke-width="1.4"/>'
            f'<path d="{head}" fill="rgba(139,137,240,.7)"/>'
        )
        if label:
            lines = wrap(label, 20)
            box_w = max(len(t) for t in lines) * 6.3 + 14
            box_h = len(lines) * 13 + 6
            box_x = lx if label_anchor == "start" else lx - box_w / 2
            edge_svg.append(
                f'<rect x="{box_x:.1f}" y="{ly - 11:.1f}" width="{box_w:.1f}" '
                f'height="{box_h:.1f}" rx="4" fill="#111116" stroke="rgba(255,255,255,.09)" '
                f'stroke-width="1"/>'
            )
            for k, text in enumerate(lines):
                edge_svg.append(
                    f'<text x="{box_x + 7:.1f}" y="{ly + k * 13:.1f}" text-anchor="start" '
                    f'class="mm-edge-label">{esc(text)}</text>'
                )

    node_svg = []
    for ident, label in nodes.items():
        x, y = pos[ident]
        is_endpoint = all(ident not in (s, d) for s, d, _ in edges) or ident in ("E",)
        stroke = "rgba(139,137,240,.35)" if not is_endpoint else "rgba(139,137,240,.7)"
        fill = "rgba(139,137,240,.08)" if not is_endpoint else "rgba(139,137,240,.14)"
        lines = wrap(label, 22 if direction == "TD" else 15)
        node_svg.append(
            f'<rect x="{x:.1f}" y="{y:.1f}" width="{cell_w}" height="{cell_h}" rx="10" '
            f'fill="{fill}" stroke="{stroke}" stroke-width="1.2"/>'
        )
        start_y = y + cell_h / 2 - (len(lines) - 1) * 8 + 1
        for k, text in enumerate(lines):
            node_svg.append(
                f'<text x="{x + cell_w / 2:.1f}" y="{start_y + k * 16:.1f}" text-anchor="middle" '
                f'class="mm-node-label">{esc(text)}</text>'
            )

    return (
        f'<figure class="mermaid"><svg viewBox="0 0 {width:.0f} {height:.0f}" '
        f'role="img" aria-label="Diagrama de fluxo" preserveAspectRatio="xMidYMid meet">'
        + "".join(edge_svg) + "".join(node_svg) + "</svg></figure>"
    )


# ─── mapa de links entre documentos ─────────────────────────────────────────

def make_linkmap(src_path: str, current_page: str, current_lang: str):
    src_dir = os.path.dirname(src_path)

    def resolve(url: str) -> str:
        if re.match(r"^(https?:|mailto:|#|/)", url):
            return url
        path, _, frag = url.partition("#")
        if not path:
            return url
        target = os.path.normpath(os.path.join(src_dir, path)).replace(os.sep, "/")

        if target in ("LICENSE",):
            return f"{REPO}/blob/main/LICENSE"
        if target == "README.md":
            page = "index.html" if current_lang == "pt" else "en/index.html"
            href = rel(current_page, page)
        elif target == "README.en.md":
            href = rel(current_page, "en/index.html")
        else:
            key = BY_SRC.get(target)
            if not key:
                return url  # link externo ao site: deixa como está
            data = BY_KEY[key]
            if current_lang == "pt" and data[2]:
                page = f"docs/{key}.html"
            elif current_lang == "pt":
                page = f"docs/{key}.html"
            elif data[2]:
                page = f"en/docs/{key}.html"
            else:
                page = f"en/docs/{key}.html" if data[2] else f"docs/{key}.html"
            href = rel(current_page, page)
        return f"{href}#{frag}" if frag else href

    return resolve


# ─── template ───────────────────────────────────────────────────────────────

ICON = {
    "github": '<svg viewBox="0 0 16 16" fill="currentColor" aria-hidden="true"><path d="M8 0C3.58 0 0 3.58 0 8a8 8 0 0 0 5.47 7.59c.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82a7.4 7.4 0 0 1 2-.27c.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0 0 16 8c0-4.42-3.58-8-8-8Z"/></svg>',
}

TEXT = {
    "pt": {
        "html_lang": "pt-BR",
        "skip": "Pular para o conteúdo",
        "nav_label": "Navegação principal",
        "github": "Repositório no GitHub",
        "docs": "Documentação",
        "docs_short": "Docs",
        "on_this_page": "Nesta página",
        "doc_index": "Todos os documentos",
        "prev": "Anterior",
        "next": "Próximo",
        "source": "Fonte",
        "edit": "Ver no GitHub",
        "read": "min de leitura",
        "language_missing": "Somente em português",
        "index_title": "Índice",
        "footer_note": "Projeto pessoal e não oficial. Fedora, KDE, niri, Noctalia e greetd pertencem aos seus respectivos projetos; o msbos não é afiliado, endossado ou mantido por eles.",
        "footer_docs": "Documentação",
        "footer_project": "Projeto",
        "footer_upstream": "Upstream",
        "toc_empty": "",
    },
    "en": {
        "html_lang": "en",
        "skip": "Skip to content",
        "nav_label": "Main navigation",
        "menu": "Menu",
        "github": "GitHub repository",
        "docs": "Documentation",
        "docs_short": "Docs",
        "on_this_page": "On this page",
        "doc_index": "All documents",
        "prev": "Previous",
        "next": "Next",
        "source": "Source",
        "edit": "View on GitHub",
        "read": "min read",
        "language_missing": "Portuguese only",
        "index_title": "Index",
        "footer_note": "Personal, unofficial project. Fedora, KDE, niri, Noctalia and greetd belong to their respective projects; msbos is not affiliated with, endorsed by or maintained by them.",
        "footer_docs": "Documentation",
        "footer_project": "Project",
        "footer_upstream": "Upstream",
        "toc_empty": "",
    },
}


def header(page: str, lang: str, active: str, has_en: bool) -> str:
    t = TEXT[lang]
    root = rel(page, ".")
    nav_items = []
    for key, pt, en, pt_href, en_href in NAV:
        href = pt_href if lang == "pt" else en_href
        label = pt if lang == "pt" else en
        cur = ' aria-current="page"' if key == active else ""
        nav_items.append(f'<a href="{rel(page, href)}"{cur}>{label}</a>')

    if lang == "pt":
        other_href = rel(page, "en/" + page)
        if not has_en:
            lang_switch = (
                '<span class="lang-switch" role="group" aria-label="Idioma">'
                '<span aria-current="true">PT</span>'
                f'<span title="{t["language_missing"]}" style="opacity:.45">EN</span></span>'
            )
        else:
            lang_switch = (
                '<span class="lang-switch" role="group" aria-label="Idioma">'
                '<span aria-current="true">PT</span>'
                f'<a href="{other_href}" hreflang="en" lang="en">EN</a></span>'
            )
    else:
        other = page[len("en/"):]
        lang_switch = (
            '<span class="lang-switch" role="group" aria-label="Language">'
            f'<a href="{rel(page, other)}" hreflang="pt-BR" lang="pt-BR">PT</a>'
            '<span aria-current="true">EN</span></span>'
        )

    return f"""<a class="skip-link" href="#conteudo">{t['skip']}</a>
<header class="site-header">
  <div class="container">
    <div class="header-inner">
      <a class="brand" href="{rel(page, 'index.html')}">
        <img src="{root}/assets/img/msbos-logo.png" alt="" width="24" height="24">
        <span class="brand-word">msbos<small>niri + Noctalia</small></span>
      </a>
      <nav class="nav" aria-label="{t['nav_label']}">
        {''.join(nav_items)}
      </nav>
      <div class="header-tools">
        {lang_switch}
        <a class="icon-link" href="{REPO}" rel="noopener" aria-label="{t['github']}" title="{t['github']}">{ICON['github']}</a>
      </div>
    </div>
  </div>
</header>"""


def footer(page: str, lang: str) -> str:
    t = TEXT[lang]
    root = rel(page, ".")
    if lang == "pt":
        col_docs = [
            ("docs/index.html", "Índice da documentação"),
            ("docs/instalacao.html", "Instalação"),
            ("docs/uso.html", "Uso diário"),
            ("docs/arquitetura.html", "Arquitetura"),
            ("docs/solucao-de-problemas.html", "Solução de problemas"),
            ("docs/tecnico.html", "Documentação técnica"),
        ]
        col_proj = [
            (f"{REPO}", "GitHub"),
            (f"{REPO}/issues", "Issues"),
            (f"{REPO}/blob/main/LICENSE", "Licença MIT"),
            ("docs/creditos.html", "Créditos"),
            ("docs/historico.html", "Histórico de nomes"),
            ("docs/migracao-msbos.html", "Migração"),
        ]
        upstream = [
            ("https://fedoraproject.org", "Fedora Project"),
            ("https://kde.org", "KDE"),
            ("https://github.com/YaLTeR/niri", "niri"),
            ("https://noctalia.dev", "Noctalia"),
            ("https://github.com/kennylevinsen/greetd", "greetd"),
        ]
        tagline = "Distro pessoal baseada no Fedora, com niri e Noctalia v5."
        rights = "Projeto pessoal · licença MIT"
    else:
        col_docs = [
            ("en/docs/index.html", "Documentation index"),
            ("en/docs/instalacao.html", "Installation"),
            ("en/docs/uso.html", "Daily use"),
            ("en/docs/arquitetura.html", "Architecture"),
            ("en/docs/solucao-de-problemas.html", "Troubleshooting"),
            ("docs/tecnico.html", "Technical docs (PT)"),
        ]
        col_proj = [
            (f"{REPO}", "GitHub"),
            (f"{REPO}/issues", "Issues"),
            (f"{REPO}/blob/main/LICENSE", "MIT License"),
            ("en/docs/creditos.html", "Credits"),
            ("en/docs/historico.html", "Name history"),
            ("en/docs/migracao-msbos.html", "Migration"),
        ]
        upstream = [
            ("https://fedoraproject.org", "Fedora Project"),
            ("https://kde.org", "KDE"),
            ("https://github.com/YaLTeR/niri", "niri"),
            ("https://noctalia.dev", "Noctalia"),
            ("https://github.com/kennylevinsen/greetd", "greetd"),
        ]
        tagline = "A personal Fedora-based distro with niri and Noctalia v5."
        rights = "Personal project · MIT license"

    def links(items):
        out = []
        for h, l in items:
            if h.startswith("http"):
                out.append(f'<li><a href="{h}" rel="noopener">{l}</a></li>')
            else:
                out.append(f'<li><a href="{rel(page, h)}">{l}</a></li>')
        return "".join(out)

    return f"""<footer class="site-footer">
  <div class="container">
    <div class="footer-grid">
      <div class="footer-brand">
        <a class="brand" href="{rel(page, 'index.html')}">
          <img src="{root}/assets/img/msbos-logo.png" alt="" width="30" height="30">
          <span class="brand-word">msbos</span>
        </a>
        <p>{tagline} {rights}.</p>
      </div>
      <div class="footer-col"><h4>{t['footer_docs']}</h4><ul>{links(col_docs)}</ul></div>
      <div class="footer-col"><h4>{t['footer_project']}</h4><ul>{links(col_proj)}</ul></div>
      <div class="footer-col"><h4>{t['footer_upstream']}</h4><ul>{links(upstream)}</ul></div>
    </div>
    <div class="footer-bottom">
      <span>© 2026 msbos</span>
      <p class="disclaimer">{t['footer_note']}</p>
    </div>
  </div>
</footer>"""


def shell(page: str, lang: str, title: str, description: str, body: str,
          active: str = "", has_en: bool = True, body_class: str = "") -> str:
    t = TEXT[lang]
    root = rel(page, ".")
    cls = f' class="{body_class}"' if body_class else ""
    return f"""<!DOCTYPE html>
<html lang="{t['html_lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc(title)}</title>
<meta name="description" content="{esc(description)}">
<meta name="color-scheme" content="dark light">
<meta property="og:type" content="website">
<meta property="og:title" content="{esc(title)}">
<meta property="og:description" content="{esc(description)}">
<meta property="og:image" content="https://marcos2872.github.io/msbos/assets/img/msbos-logo.png">
<meta property="og:url" content="https://marcos2872.github.io/msbos/{page}">
<link rel="icon" href="{root}/assets/img/favicon.png" type="image/png">
<link rel="stylesheet" href="{root}/assets/css/site.css">
</head>
<body{cls}>
{header(page, lang, active, has_en)}
<main id="conteudo">
{body}
</main>
{footer(page, lang)}
</body>
</html>
"""


# ─── páginas de documentação ────────────────────────────────────────────────

def doc_page(key: str, lang: str) -> str | None:
    data = BY_KEY[key]
    src = data[1] if lang == "pt" else data[2]
    if not src:
        return None
    page = f"docs/{key}.html" if lang == "pt" else f"en/docs/{key}.html"
    text = (ROOT / src).read_text(encoding="utf-8")
    lines = text.splitlines()

    title = None
    for line in lines:
        m = HEADING_RE.match(line)
        if m and len(m.group(1)) == 1:
            title = re.sub(r"[`*]", "", m.group(2)).strip()
            break
    title = title or data[3 if lang == "pt" else 4]

    md = Markdown(src, page, lang, make_linkmap(src, page, lang))
    body_html = md.render(lines)
    # remove o H1 do corpo: o cabeçalho da página já o mostra
    body_html = re.sub(r"<h1[^>]*>.*?</h1>", "", body_html, count=1, flags=re.S)

    desc = data[5 if lang == "pt" else 6]
    words = len(strip_tags(body_html).split())
    minutes = max(1, round(words / 210))

    # navegação lateral
    side = []
    for k, *_ in DOCS:
        d = BY_KEY[k]
        if lang == "en" and not d[2]:
            continue
        label = d[3] if lang == "pt" else d[4]
        href = f"{k}.html"
        cur = ' aria-current="page"' if k == key else ""
        side.append(f'<li><a href="{href}"{cur}>{label}</a></li>')

    # sumário da página
    toc_items = []
    for level, anchor, label in md.toc:
        if level > 3:
            continue
        toc_items.append(
            f'<li class="depth-{level}"><a href="#{esc(anchor)}">{esc(label)}</a></li>'
        )
    toc = (
        f'<aside class="toc" aria-label="{TEXT[lang]["on_this_page"]}">'
        f'<h2>{TEXT[lang]["on_this_page"]}</h2><ul>{"".join(toc_items)}</ul></aside>'
        if toc_items else "<aside></aside>"
    )

    # paginador
    order = [k for k, *_ in DOCS if lang == "pt" or BY_KEY[k][2]]
    idx = order.index(key)
    pager = []
    if idx > 0:
        prev_key = order[idx - 1]
        pager.append(
            f'<a href="{prev_key}.html" class="prev"><span>{TEXT[lang]["prev"]}</span>'
            f'{BY_KEY[prev_key][3] if lang == "pt" else BY_KEY[prev_key][4]}</a>'
        )
    if idx + 1 < len(order):
        next_key = order[idx + 1]
        pager.append(
            f'<a href="{next_key}.html" class="next"><span>{TEXT[lang]["next"]}</span>'
            f'{BY_KEY[next_key][3] if lang == "pt" else BY_KEY[next_key][4]}</a>'
        )

    meta = [
        f'<span>{minutes} {TEXT[lang]["read"]}</span>',
        f'<a href="{REPO}/blob/main/{src}" rel="noopener">{TEXT[lang]["edit"]}</a>',
    ]

    body = f"""<div class="container">
  <div class="doc-shell">
    <nav class="doc-side" aria-label="{TEXT[lang]['docs']}">
      <h2>{TEXT[lang]['doc_index']}</h2>
      <ul>{''.join(side)}</ul>
    </nav>
    <article class="doc-main">
      <header class="doc-head">
        <span class="eyebrow">msbos · {esc(data[3] if lang == 'pt' else data[4])}</span>
        <h1>{esc(title)}</h1>
        <p>{esc(desc)}</p>
        <div class="doc-meta">{''.join(meta)}</div>
      </header>
      <div class="prose">
{body_html}
      </div>
      <nav class="doc-pager" aria-label="Paginação">{''.join(pager)}</nav>
    </article>
    {toc}
  </div>
</div>"""

    full_title = f"{title} · msbos" if key != "index" else f"{TEXT[lang]['docs']} · msbos"
    return shell(page, lang, full_title, desc, body, active=key, has_en=bool(data[2]))


# ─── página inicial ─────────────────────────────────────────────────────────

def landing(lang: str) -> str:
    page = "index.html" if lang == "pt" else "en/index.html"
    root = rel(page, ".")
    L = (lambda pt, en: pt if lang == "pt" else en)

    install_cmd = """curl -fsSL https://raw.githubusercontent.com/marcos2872/msbos/main/bootstrap.sh -o /tmp/msbos.sh
sudo bash /tmp/msbos.sh --dry-run   # simula tudo
sudo bash /tmp/msbos.sh             # instala
sudo reboot"""

    # ── o que sempre entra ──────────────────────────────────────────────────
    minimal_rows = [
        (L("Sessão", "Session"),
         "greetd · niri · Noctalia v5 · jemalloc"),
        (L("Áudio", "Audio"),
         "PipeWire · WirePlumber"),
        (L("Portais e polkit", "Portals and polkit"),
         "xdg-desktop-portal (-gtk, -gnome) · polkit-kde"),
        (L("Rede e volumes", "Network and volumes"),
         "NetworkManager · udisks2 · gvfs · ntfs-3g · exFAT"),
        (L("Tema", "Theme"),
         "plasma-integration · plasma-breeze · breeze-gtk-common · pam-kwallet"),
        (L("Terminal e shell", "Terminal and shell"),
         "alacritty · zsh (autosuggestions, syntax highlighting, fzf) · fastfetch"),
        (L("Apps do dia a dia", "Everyday apps"),
         "Dolphin · Konsole · KWrite · Okular · Gwenview · Ark · "
         + L("Configurações do sistema", "System Settings")),
    ]
    minimal_html = "".join(
        f"<tr><th>{esc(camada)}</th><td><code>{esc(pkgs)}</code></td></tr>"
        for camada, pkgs in minimal_rows
    )

    tela = """── Apps opcionais ──
  Desenvolvimento
 > [x] Kit CLI (rg, fd, bat, jq, delta, btop, direnv, strace…)
   [x] Compiladores C/C++ (gcc, g++, make)
   ...
   [ ] Editor Zed
   [ ] Editor VS Code

  11 de 28 marcados · ↑↓ navegam · Espaço marca ·
  a = todos · n = nenhum · Enter confirma"""

    # ── camadas ─────────────────────────────────────────────────────────────
    layers = [
        (L("Aplicativos", "Applications"),
         L("apps KDE essenciais, editores, navegador, escritório — o que você marcar",
           "essential KDE apps, editors, browser, office — whatever you pick")),
        (L("Shell do desktop", "Desktop shell"),
         "Noctalia v5 — " + L("barra, launcher, OSD, lock screen", "bar, launcher, OSD, lock screen")),
        (L("Sessão gráfica", "Graphical session"),
         L("niri — compositor Wayland com tiling rolável", "niri — Wayland compositor with scrollable tiling")),
        ("Login", "greetd + Noctalia Greeter"),
        (L("Sistema", "System"),
         "Fedora 44/45 · systemd · SELinux · dnf"),
    ]
    layers_html = "".join(
        f"<li><strong>{esc(nome)}</strong><span>{esc(desc)}</span></li>" for nome, desc in layers
    )

    # ── etapas ──────────────────────────────────────────────────────────────
    stages_pt = [
        ("10-gpu.sh", "GPU", "Detecta Intel/AMD/NVIDIA (inclusive híbrida) e instala o driver certo; RPM Fusion e <code>nvidia-drm.modeset=1</code> no NVIDIA."),
        ("20-stack.sh", "Núcleo e apps", "niri, Noctalia, greetd, áudio, portais, tema; instala os apps da seleção e agenda a remoção do shell do Plasma para o próximo boot."),
        ("25-devtools.sh", "Desenvolvimento", "Cada item é opcional: kit CLI, gcc/make, Rust, Node, Python (uv), GitHub CLI, PostgreSQL, Azure/AWS CLI, contêineres, virtualização, editores e DataGrip. Mais o baseline do git."),
        ("30-services.sh", "Serviços", "greetd assume o boot, outros DMs mascarados e daemons dispensáveis desligados (abrt, rsyslog, atd, mcelog, stratisd, homed)."),
        ("40-tuning.sh", "Memória e energia", "zram zstd, sysctl, <code>compress=zstd:1</code> no btrfs, oomd, governor e o perfil do tuned-ppd."),
        ("50-configs.sh", "Configuração", "niri, Noctalia, Breeze Dark, greetd/PAM, wallpapers, zsh, autostart, fastfetch e a identidade do sistema em <code>/etc/os-release</code>."),
        ("55-niri-zoom.sh", "Zoom por output", "Opcional (<code>--with-niri-zoom</code>): compila o fork do niri com zoom por monitor em <code>/usr/local/bin/niri</code>."),
        ("60-agent-skill.sh", "Privilégio", "Helper polkit para agentes de IA, listas de root e skills em <code>~/.agents/skills/</code>."),
    ]
    stages_en = [
        ("10-gpu.sh", "GPU", "Detects Intel/AMD/NVIDIA (including hybrid) and installs the right driver; RPM Fusion and <code>nvidia-drm.modeset=1</code> on NVIDIA."),
        ("20-stack.sh", "Core and apps", "niri, Noctalia, greetd, audio, portals, theme; installs the apps you picked and schedules the Plasma shell removal for the next boot."),
        ("25-devtools.sh", "Development", "Every item is optional: CLI kit, gcc/make, Rust, Node, Python (uv), GitHub CLI, PostgreSQL, Azure/AWS CLI, containers, virtualization, editors and DataGrip. Plus the git baseline."),
        ("30-services.sh", "Services", "greetd takes over boot, other DMs masked and dispensable daemons disabled (abrt, rsyslog, atd, mcelog, stratisd, homed)."),
        ("40-tuning.sh", "Memory and power", "zram zstd, sysctl, <code>compress=zstd:1</code> on btrfs, oomd, governor and the tuned-ppd profile."),
        ("50-configs.sh", "Configuration", "niri, Noctalia, Breeze Dark, greetd/PAM, wallpapers, zsh, autostart, fastfetch and the system identity in <code>/etc/os-release</code>."),
        ("55-niri-zoom.sh", "Per-output zoom", "Optional (<code>--with-niri-zoom</code>): builds the niri fork with per-monitor zoom into <code>/usr/local/bin/niri</code>."),
        ("60-agent-skill.sh", "Privilege", "polkit helper for AI agents, root lists and skills in <code>~/.agents/skills/</code>."),
    ]
    stages = stages_pt if lang == "pt" else stages_en
    stages_html = "".join(
        f"<li><code>{name}</code><span><strong>{esc(title)}</strong> — {desc}</span></li>"
        for name, title, desc in stages
    )

    # ── atalhos ─────────────────────────────────────────────────────────────
    keys = [
        ("Super + T", L("Terminal (alacritty)", "Terminal (alacritty)")),
        ("Super + Space", L("Launcher do Noctalia", "Noctalia launcher")),
        ("Super + S", L("Control center", "Control center")),
        ("Super + P", L("Monitores", "Displays")),
        ("Super + O", "Overview"),
        ("Super + Q", L("Fechar a janela", "Close window")),
        ("Super + 1…9", L("Área de trabalho", "Workspace")),
        ("Alt + Tab", L("Window switcher", "Window switcher")),
        ("Super + Alt + L", L("Bloquear a sessão", "Lock the session")),
        ("Super + Shift + /", L("Overlay de atalhos", "Shortcut overlay")),
    ]
    keys_html = "".join(
        "<li><span>"
        + " ".join(f"<kbd>{k.strip()}</kbd>" for k in combo.split("+"))
        + f"</span><span>{esc(label)}</span></li>"
        for combo, label in keys
    )

    # ── documentação ────────────────────────────────────────────────────────
    docs_items = []
    for k, *_ in DOCS:
        d = BY_KEY[k]
        if k == "index" or (lang == "en" and not d[2]):
            continue
        label = d[3] if lang == "pt" else d[4]
        desc = d[5] if lang == "pt" else d[6]
        href = f"docs/{k}.html" if lang == "pt" else f"en/docs/{k}.html"
        docs_items.append(
            f'<li><a href="{rel(page, href)}">{esc(label)}'
            f"<small>{esc(desc)}</small></a></li>"
        )
    docs_html = "".join(docs_items)

    title = L("msbos — Fedora enxuto com niri + Noctalia",
              "msbos — a lean Fedora with niri + Noctalia")
    desc = L("Distro pessoal sobre o Fedora 44/45: niri + Noctalia v5, instalador "
             "minimal com seleção de apps, zram e serviços enxutos.",
             "A personal distro on top of Fedora 44/45: niri + Noctalia v5, a minimal "
             "installer with app selection, zram and a trimmed service list.")

    body = f"""<section class="lede">
  <div class="container">
    <div class="hero">
      <div class="hero__text">
        <span class="eyebrow"><img src="{root}/assets/img/msbos-logo.png" alt="" width="18" height="18">{L("Fedora 44/45 · niri · Noctalia v5", "Fedora 44/45 · niri · Noctalia v5")}</span>
        <h1>msbos</h1>
        <p class="lede__tag">{L("Um Fedora com niri e Noctalia v5, enxuto por padrão e feito para programar.",
                            "A Fedora with niri and Noctalia v5, lean by default and built for programming.")}</p>
        <p class="hero__body">{L("Um orquestrador de scripts bash idempotentes troca o shell do Plasma pelo niri, instala o driver da GPU, corta os daemons que não servem a um desktop de desenvolvimento e ajusta memória — mantendo os apps do KDE e o Breeze Dark.",
         "An orchestrator of idempotent bash scripts swaps the Plasma shell for niri, installs the GPU driver, trims the daemons that a development desktop does not need and tunes memory — keeping the KDE apps and Breeze Dark.")}</p>
        <p class="lede__links">
          <a href="{rel(page, 'docs/instalacao.html' if lang == 'pt' else 'en/docs/instalacao.html')}">{L("Instalação", "Installation")}</a>
          <a href="{rel(page, 'docs/arquitetura.html' if lang == 'pt' else 'en/docs/arquitetura.html')}">{L("Arquitetura", "Architecture")}</a>
          <a href="{rel(page, 'docs/uso.html' if lang == 'pt' else 'en/docs/uso.html')}">{L("Uso diário", "Daily use")}</a>
          <a href="{REPO}" rel="noopener">GitHub</a>
        </p>
      </div>
      <div class="hero__panel">
        <div class="codeblock"><div class="codeblock__head"><span class="codeblock__lang">bash</span></div><pre><code>{esc(install_cmd)}</code></pre></div>
        <p class="hero__note">{L("O <code>--dry-run</code> mostra cada etapa sem alterar nada.\nO reboot só vale depois que a instalação termina.",
                                     "<code>--dry-run</code> shows every step without touching anything.\nThe reboot only counts after the install finishes.")}</p>
      </div>
    </div>
  </div>
</section>

<section class="section" id="minimal">
  <div class="container">
    <span class="eyebrow">{L("01 / Stack", "01 / Stack")}</span>
    <h2>{L("O que entra no minimal", "What goes into the minimal")}</h2>
    <p class="section-intro">{L("O msbos instala só o sistema mais o necessário para o desktop funcionar: sessão, som, rede, portais, tema e os apps KDE que respondem pelos arquivos do dia a dia. Todo o resto é escolha sua na instalação.",
                                "The msbos installs only the system plus what the desktop needs to work: session, sound, network, portals, theme and the KDE apps that handle everyday files. Everything else is your choice at install time.")}</p>
    <div class="table-wrap">
      <table>
        <thead><tr><th>{L("Camada", "Layer")}</th><th>{L("O que entra", "What comes in")}</th></tr></thead>
        <tbody>{minimal_html}</tbody>
      </table>
    </div>
  </div>
</section>

<section class="section" id="selecao">
  <div class="container">
    <span class="eyebrow">{L("02 / Seleção", "02 / Selection")}</span>
    <h2>{L("O resto você marca", "The rest is up to you")}</h2>
    <p class="section-intro">{L("Com terminal, o instalador abre uma tela em bash puro (roda em SSH, serial e VT, sem instalar nada antes) com 28 itens em três grupos: apps do dia a dia, escritório/navegador e desenvolvimento. Setas navegam, Espaço marca, <code>a</code> marca tudo, <code>n</code> limpa e Enter confirma. No fim a mesma tela escolhe o <strong>agente de IA</strong> (pi, opencode ou nenhum) e o <strong>niri</strong> (pacote do Fedora ou fork com zoom).",
                                "With a terminal, the installer opens a plain-bash screen (works over SSH, serial and VT, installing nothing first) with 28 items in three groups: everyday apps, office/browser and development. Arrows navigate, Space toggles, <code>a</code> selects all, <code>n</code> clears and Enter confirms. At the end the same screen picks the <strong>AI agent</strong> (pi, opencode or none) and <strong>niri</strong> (Fedora package or the zoom fork).")}</p>
    <div class="codeblock"><div class="codeblock__head"><span class="codeblock__lang">bash</span></div><pre><code>{esc(tela)}</code></pre></div>
    <p class="section-intro">{L("O que já vem marcado é o perfil de dev: kit CLI (rg, fd, bat, jq, delta, btop, direnv, strace…), gcc, Rust, Node, Python com uv, GitHub CLI, cliente PostgreSQL (<code>pg_dump</code>/<code>pg_restore</code>), Azure e AWS CLI, contêineres e virtualização. Editores (Zed, VS Code) e DataGrip começam desmarcados. Sem terminal valem os mesmos padrões; para escolher sem interação, <code>--with zed,datagrip</code>, <code>--with all</code> ou <code>--with none</code>.",
                                "What comes checked is the dev profile: CLI kit (rg, fd, bat, jq, delta, btop, direnv, strace…), gcc, Rust, Node, Python with uv, GitHub CLI, PostgreSQL client (<code>pg_dump</code>/<code>pg_restore</code>), Azure and AWS CLI, containers and virtualization. Editors (Zed, VS Code) and DataGrip start unchecked. Without a terminal the same defaults apply; to choose non-interactively use <code>--with zed,datagrip</code>, <code>--with all</code> or <code>--with none</code>.")}</p>
  </div>
</section>

<section class="section" id="camadas">
  <div class="container">
    <span class="eyebrow">{L("03 / Camadas", "03 / Layers")}</span>
    <h2>{L("Em camadas", "Layered")}</h2>
    <p class="section-intro">{L("A troca acontece na camada de sessão e de shell. O sistema continua sendo Fedora — systemd, SELinux, dnf e o kernel que já estavam lá.",
                                "The swap happens at the session and shell layers. The system is still Fedora — the systemd, SELinux, dnf and kernel that were already there.")}</p>
    <ol class="layers">{layers_html}</ol>
    <p class="section-intro"><code>install.sh</code> → <code>scripts/NN-*.sh</code> → <code>lib/common.sh</code> + <code>assets/**</code> → <code>/etc · /usr · /var · ~</code></p>
  </div>
</section>

<section class="section" id="etapas">
  <div class="container">
    <span class="eyebrow">{L("04 / Etapas", "04 / Steps")}</span>
    <h2>{L("As etapas", "The steps")}</h2>
    <p class="section-intro">{L("O <code>install.sh</code> descobre <code>scripts/NN-*.sh</code> em ordem e para na primeira falha. Toda etapa detecta antes de agir: rodar de novo é seguro. Em instalação nova, <code>00-migrate-names.sh</code> e <code>99-cleanup-legacy.sh</code> são no-op.",
                                "<code>install.sh</code> discovers <code>scripts/NN-*.sh</code> in order and stops at the first failure. Every step detects before acting: re-running is safe. On a fresh install, <code>00-migrate-names.sh</code> and <code>99-cleanup-legacy.sh</code> are no-ops.")}</p>
    <ul class="pipeline">{stages_html}</ul>
  </div>
</section>

<section class="section" id="atalhos">
  <div class="container">
    <span class="eyebrow">{L("05 / Atalhos", "05 / Shortcuts")}</span>
    <h2>{L("Atalhos essenciais", "Essential shortcuts")}</h2>
    <p class="section-intro">{L("Os padrões instalados em <code>~/.config/niri/config.kdl</code>; suas edições são preservadas nas reexecuções.",
                                "The defaults installed in <code>~/.config/niri/config.kdl</code>; your edits are preserved across re-runs.")}</p>
    <ul class="kbd-grid">{keys_html}</ul>
  </div>
</section>

<section class="section" id="documentacao">
  <div class="container">
    <span class="eyebrow">{L("06 / Documentação", "06 / Docs")}</span>
    <h2>{TEXT[lang]['docs']}</h2>
    <ul class="docs-list">{docs_html}</ul>
  </div>
</section>

<section class="section" id="creditos">
  <div class="container">
    <span class="eyebrow">{L("07 / Créditos", "07 / Credits")}</span>
    <h2>{L("Créditos", "Credits")}</h2>
    <p class="section-intro">{L('O msbos é só a cola pessoal entre projetos excelentes: <a href="https://fedoraproject.org" rel="noopener">Fedora</a> (sistema, dnf, SELinux), <a href="https://kde.org" rel="noopener">KDE</a> (apps e Breeze Dark), <a href="https://github.com/YaLTeR/niri" rel="noopener">niri</a> (compositor, por YaLTeR), <a href="https://noctalia.dev" rel="noopener">Noctalia</a> (shell e greeter) e <a href="https://github.com/kennylevinsen/greetd" rel="noopener">greetd</a> (login). Projeto pessoal, licença MIT, sem afiliação com os upstream.',
                                'The msbos is just the personal glue between excellent projects: <a href="https://fedoraproject.org" rel="noopener">Fedora</a> (system, dnf, SELinux), <a href="https://kde.org" rel="noopener">KDE</a> (apps and Breeze Dark), <a href="https://github.com/YaLTeR/niri" rel="noopener">niri</a> (compositor, by YaLTeR), <a href="https://noctalia.dev" rel="noopener">Noctalia</a> (shell and greeter) and <a href="https://github.com/kennylevinsen/greetd" rel="noopener">greetd</a> (login). Personal project, MIT license, not affiliated with the upstreams.')}</p>
    <p class="section-intro"><a href="{rel(page, 'docs/creditos.html' if lang == 'pt' else 'en/docs/creditos.html')}">{L("Créditos completos", "Full credits")}</a></p>
  </div>
</section>"""

    return shell(page, lang, title, desc, body, active="index-page", has_en=True)


# ─── main ───────────────────────────────────────────────────────────────────

def write(path: str, content: str, check: bool) -> None:
    target = WEB / path
    if check:
        print(f"  (check) {path}")
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(content, encoding="utf-8")
    print(f"  {path}  ({len(content) // 1024} kB)")


def broken_links(files: list[Path]) -> list[str]:
    problems = []
    existing = {p.relative_to(WEB).as_posix() for p in WEB.rglob("*") if p.is_file()}
    id_cache: dict[str, set[str]] = {}

    def ids_of(target: Path) -> set[str]:
        key = target.as_posix()
        if key not in id_cache:
            src = target.read_text(encoding="utf-8")
            found = set(re.findall(r'\sid="([^"]+)"', src))
            id_cache[key] = found
        return id_cache[key]

    for f in files:
        text = f.read_text(encoding="utf-8")
        relf = f.relative_to(WEB).as_posix()
        for m in re.finditer(r'(?:href|src)="([^"]+)"', text):
            href = m.group(1)
            if href.startswith(("http://", "https://", "mailto:", "#", "data:")):
                continue
            path, _, frag = href.partition("#")
            target = (f.parent / path).resolve() if path else f.resolve()
            if not target.exists():
                problems.append(f"{relf}: {href} (arquivo não existe)")
                continue
            if frag and target.suffix == ".html":
                allowed = ids_of(target)
                if frag not in allowed and frag not in ("conteudo",):
                    problems.append(f"{relf}: {href} (âncora não existe)")
    return problems


def main() -> int:
    check = "--check" in sys.argv
    pages: list[str] = []

    print("msbos — gerando o site")
    land_pt = landing("pt")
    land_en = landing("en")
    write("index.html", land_pt, check)
    write("en/index.html", land_en, check)
    pages += ["index.html", "en/index.html"]

    for key, *_ in DOCS:
        for lang in ("pt", "en"):
            data = BY_KEY[key]
            if lang == "en" and not data[2]:
                continue
            page = f"docs/{key}.html" if lang == "pt" else f"en/docs/{key}.html"
            content = doc_page(key, lang)
            if content:
                write(page, content, check)
                pages.append(page)

    html_files = [WEB / p for p in pages] if not check else []
    if not check:
        problems = broken_links(html_files)
        if problems:
            print("\nlinks quebrados:")
            for p in problems:
                print("  " + p)
            return 1
        print(f"\n{len(pages)} páginas geradas; nenhum link quebrado.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
