"""src.md から公開する報告 HTML を作る生成器の雛形

実行: uv run --quiet --no-project --with markdown --with pygments python gen_report.py <src.md> <out.html> [--figs <dir>]
- 1 行目の `# 見出し` を h1、2 行目から最初の `## ` までを素性の表として扱う
- 見出しの末尾の `{#id}` を id にする。h2 と h3 に id が無いと止まる（見出しに絵文字を入れるので、文字列から id を作らない）
- h2 ごとにカードの section で包み、h2 と h3 から左の目次を作る。id が summary の章だけ左罫を付ける
- `{{J:ok}}`、`{{J:ng}}`、`{{J:hold}}` を判定のピル（絵文字、文字、class の 3 つ）に展開する
- `:::fold 見出し` から `:::` までを既定で閉じた details に、`:::warn 見出し` と `:::note 見出し` を囲みにする。見出しの絵文字は src.md に書く
- `{{FIG:name}}` を <figs>/name.html（figure 要素 1 つ、手書きのインライン SVG）に置き換える
- 段落と箇条書きの中の改行を <br> にする（一文一行）。最後の <hr /> より後を footer にする
- ABBR の略語を、code、pre、a、見出し、summary の外側でだけ abbr に包む
- フェンスのコードを、フェンスの言語名の lexer で Pygments ハイライトする。言語名の無いフェンスと未知の言語名では止まる（出力やログは `text`）
  トークンの色は出現したクラスだけを CSS 変数にし、light と dark で変数だけ差し替える（html-doc-build「シンタックスハイライト」と同じ方式）
リンクの展開（issue、MR、commit、permalink）は文書ごとに足す。permalink の行範囲の検査は html-doc-build の手順に従う。
"""

import argparse
import html
import re
import sys
from pathlib import Path

import markdown
from pygments import highlight
from pygments.formatters import HtmlFormatter
from pygments.lexers import get_lexer_by_name
from pygments.util import ClassNotFound

HERE = Path(__file__).resolve().parent

# 文書ごとに書き換える
ABBR: dict[str, str] = {
    "MR": "Merge Request",
}

PILLS = {
    "ok": '<span class="pill ok"><span aria-hidden="true">✅</span> OK</span>',
    "ng": '<span class="pill ng"><span aria-hidden="true">❌</span> NG</span>',
    "hold": '<span class="pill hold"><span aria-hidden="true">⏸️</span> 保留</span>',
}


LIGHT_STYLE = "default"
DARK_STYLE = "github-dark"


def highlight_fences(body: str) -> tuple[str, set[str]]:
    """fenced_code が出した <pre><code class="language-x"> を Pygments で着色する"""
    used: set[str] = set()

    def one(m: re.Match[str]) -> str:
        lang, src = m.group(1), html.unescape(m.group(2))
        if not lang:
            sys.exit(f"言語名の無いフェンス（出力やログなら text を付ける）: {src[:60]!r}")
        try:
            lexer = get_lexer_by_name(lang)
        except ClassNotFound:
            sys.exit(f"Pygments が知らない言語名: {lang}")
        out = highlight(src, lexer, HtmlFormatter(nowrap=True)).rstrip("\n")
        # 空白トークンの span は色を持たず嵩むだけなので中身に畳む
        out = re.sub(r'<span class="w">(\s*)</span>', r"\1", out)
        used.update(re.findall(r'<span class="([\w-]+)">', out))
        return f'<pre class="hl"><code class="language-{lang}">{out}</code></pre>'

    body = re.sub(r'<pre><code(?: class="language-([\w+#.-]+)")?>(.*?)</code></pre>', one, body, flags=re.S)
    return body, used


def _style_rules(style: str) -> dict[str, dict[str, str]]:
    rules: dict[str, dict[str, str]] = {}
    for line in HtmlFormatter(style=style).get_style_defs(".x").splitlines():
        m = re.match(r"^\.x \.([\w-]+) \{ (.*?) \}", line)
        if m:
            rules[m.group(1)] = {k.strip(): v.strip() for k, _, v in (d.partition(":") for d in m.group(2).split(";")) if k.strip() and v.strip()}
    return rules


def pygments_css(used: set[str]) -> str:
    """出現したトークンクラスだけ、色を --t-<class> 変数にして light と dark で差し替える"""
    light, dark = _style_rules(LIGHT_STYLE), _style_rules(DARK_STYLE)
    classes = sorted(c for c in used if c in light or c in dark)
    if not classes:
        return ""
    base = []
    for c in classes:
        emph = "".join(f" {k}: {v};" for k, v in light.get(c, {}).items() if k in ("font-weight", "font-style", "text-decoration"))
        base.append(f"pre.hl .{c} {{ color: var(--t-{c});{emph} }}")

    # そのテーマに色の指定が無いクラスは地の文の色（inherit）にする。他方のテーマの色を借りると、
    # dark の明るい色が light の地に乗って読めなくなる（default の p や n）
    def vars_of(rules: dict[str, dict[str, str]], ind: str) -> str:
        return "\n".join(f"{ind}--t-{c}: {rules.get(c, {}).get('color') or 'inherit'};" for c in classes)

    return "\n".join([
        *base,
        ":root {", vars_of(light, "  "), "}",
        "@media (prefers-color-scheme: dark) {", '  :root:not([data-theme="light"]) {', vars_of(dark, "    "), "  }", "}",
        ':root[data-theme="dark"] {', vars_of(dark, "  "), "}",
        ':root[data-theme="light"] {', vars_of(light, "  "), "}",
    ])


def expand(text: str) -> str:
    return re.sub(r"\{\{J:(ok|ng|hold)\}\}", lambda m: PILLS[m.group(1)], text)


def headings(text: str) -> list[tuple[int, str, str]]:
    out = []
    in_code = False
    for line in text.split("\n"):
        if line.startswith("```"):
            in_code = not in_code
        if in_code:
            continue
        m = re.match(r"^(###?) (.+?)\s*\{#([A-Za-z0-9_-]+)\}\s*$", line)
        if m:
            out.append((len(m.group(1)), m.group(2), m.group(3)))
        elif re.match(r"^###? ", line):
            sys.exit(f"見出しに id が無い: {line}")
    return out


def inline_md(text: str) -> str:
    return re.sub(r"^<p>(.*)</p>$", r"\1", markdown.markdown(text), flags=re.S)


def blocks(src: str) -> tuple[str, list[tuple[str, str]]]:
    found: list[tuple[str, str]] = []
    out = []
    depth = 0
    for line in src.split("\n"):
        m = re.match(r"^:::(fold|warn|note) (.+)$", line)
        if m:
            found.append((m.group(1), inline_md(m.group(2))))
            out.append(f"\n%%BOXOPEN {len(found) - 1}%%\n")
            depth += 1
        elif line.strip() == ":::":
            out.append("\n%%BOXCLOSE%%\n")
            depth -= 1
        else:
            out.append(line)
    if depth != 0:
        sys.exit("::: の開始と終了が対応していない")
    return "\n".join(out), found


def wrap_abbr(text: str) -> str:
    if not ABBR:
        return text
    skip = {"code", "pre", "a", "h1", "h2", "h3", "h4", "abbr", "svg", "title", "style", "script", "summary"}
    pat = re.compile(r"(?<![A-Za-z0-9_.-])(" + "|".join(sorted(map(re.escape, ABBR), key=len, reverse=True)) + r")(?![A-Za-z0-9_])")
    out, depth = [], 0
    for part in re.split(r"(<[^>]+>)", text):
        if part.startswith("<"):
            m = re.match(r"<(/?)([a-zA-Z0-9]+)", part)
            if m and m.group(2).lower() in skip and not part.endswith("/>"):
                depth += -1 if m.group(1) else 1
            out.append(part)
        elif depth == 0:
            out.append(pat.sub(lambda m: f'<abbr title="{ABBR[m.group(1)]}">{m.group(1)}</abbr>', part))
        else:
            out.append(part)
    return "".join(out)


def toc_html(hs: list[tuple[int, str, str]]) -> str:
    items = []
    for lv, t, hid in hs:
        plain = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", t)
        label = re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(plain, quote=False))
        items.append(f'<li class="l{lv}"><a href="#{hid}">{label}</a></li>')
    return '<details class="toc" id="toc"><summary><span aria-hidden="true">📑</span> 目次</summary><nav aria-label="目次"><ol>' + "".join(items) + "</ol></nav></details>"


def build(src: str, figs: Path) -> str:
    body_md = expand(src)
    h1, rest = body_md.split("\n", 1)
    meta_md, rest = rest.split("\n## ", 1)
    rest = "## " + rest
    hs = headings(rest)
    rest, boxes = blocks(rest)
    fig_names = re.findall(r"\{\{FIG:([a-z0-9-]+)\}\}", rest)
    rest = re.sub(r"\{\{FIG:([a-z0-9-]+)\}\}", r"\n%%FIG \1%%\n", rest)
    body = markdown.Markdown(extensions=["tables", "fenced_code", "attr_list"]).convert(rest)
    body, used_tokens = highlight_fences(body)
    meta = markdown.markdown(meta_md, extensions=["tables"])

    def br(m: re.Match[str]) -> str:
        return m.group(1) + m.group(2).strip("\n").replace("\n", "<br>\n") + m.group(3)

    body = re.sub(r"(<p(?![a-zA-Z])[^>]*>)(.*?)(</p>)", br, body, flags=re.S)
    body = re.sub(r"(<li>)([^<]*(?:<(?!/?(?:ul|ol|li)\b)[^<]*)*)(</li>|<ul>|<ol>)", br, body, flags=re.S)
    body = body.replace("<table>", '<div class="tbl-wrap"><table>').replace("</table>", "</table></div>")
    meta = meta.replace("<table>", '<div class="tbl-wrap"><table class="meta">').replace("</table>", "</table></div>")

    def box_open(m: re.Match[str]) -> str:
        kind, title = boxes[int(m.group(1))]
        if kind == "fold":
            return f'<details class="fold"><summary>{title}</summary><div class="fold-body">'
        return f'<div class="callout {kind}"><p class="callout-h">{title}</p>'

    body = re.sub(r"<p>%%BOXOPEN (\d+)%%</p>", box_open, body)
    body = body.replace("<p>%%BOXCLOSE%%</p>", "%%CLOSE%%")
    parts = re.split(r"(<details class=\"fold\">|<div class=\"callout [a-z]+\">|%%CLOSE%%)", body)
    stack: list[str] = []
    for i, p in enumerate(parts):
        if p == '<details class="fold">':
            stack.append("</div></details>")
        elif p.startswith('<div class="callout'):
            stack.append("</div>")
        elif p == "%%CLOSE%%":
            parts[i] = stack.pop()
    body = "".join(parts)
    for name in fig_names:
        body = body.replace(f"<p>%%FIG {name}%%</p>", (figs / f"{name}.html").read_text().strip())

    i = body.rfind("<hr />")
    footer = ""
    if i != -1:
        footer = "<footer>" + body[i:].replace("<hr />", "") + "</footer>"
        body = body[:i]
    cards = []
    for c in re.split(r"(?=<h2[ >])", body):
        if not c.strip():
            continue
        m = re.match(r'<h2 id="([^"]+)"', c)
        cls = "card summary" if m and m.group(1) == "summary" else "card"
        cards.append(f'<section class="{cls}">{c}</section>')
    body = wrap_abbr("\n".join(cards))
    title = re.sub(r"^#\s*", "", h1).strip()
    tpl = (HERE / "report-template.html").read_text()
    return (
        tpl.replace("%%TITLE%%", html.escape(re.sub(r"^\W+\s*", "", title)))
        .replace("%%H1%%", html.escape(title))
        .replace("%%META%%", wrap_abbr(meta))
        .replace("%%TOC%%", toc_html(hs))
        .replace("%%BODY%%", body)
        .replace("%%FOOTER%%", wrap_abbr(footer))
        .replace("/*%%PYGMENTS_CSS%%*/", pygments_css(used_tokens))
    )


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--figs", default="figs")
    a = ap.parse_args()
    out = build(Path(a.src).read_text(), Path(a.figs))
    Path(a.out).write_text(out)
    print(a.out, len(out.encode()), "bytes")


if __name__ == "__main__":
    main()
