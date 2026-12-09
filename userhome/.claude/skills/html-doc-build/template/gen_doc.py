"""template.html から公開用 HTML を組み立てる。

やること 3 つ:
1. {{SNIP:key}} を実ソースの抜粋（Pygments ハイライト + 行番号 + permalink）へ置換する
2. h2 単位のセクションを章へまとめ、単一 HTML 内の SPA（章切替）へ再構成する
3. Pygments のスタイル定義を light / dark 両方ぶん埋め込む

引用の無改変を保証するため、抜粋は必ずリポジトリの実ファイルから読む（手写ししない）。
実行: uv run --with pygments python gen_doc.py
"""

import html
import pathlib
import re
import sys

from pygments import highlight
from pygments.formatters import HtmlFormatter
from pygments.lexers import DockerLexer, MakefileLexer, PythonLexer, TOMLLexer

REPOS = {
    # 短縮キー -> (namespace/repo, ローカルチェックアウト, 引用を固定する long commit)
    "P": ("__namespace__/__repo__", "__ローカルチェックアウトのパス__", "__40 桁の long hash__"),
}

# permalink の形。{slug} は REPOS の namespace/repo、{start} と {end} は抜粋の行範囲
PERMALINK = "https://gitlab.example.com/{slug}/-/blob/{commit}/{path}#L{start}-{end}"
# GitHub なら次の形にする
# PERMALINK = "https://github.com/{slug}/blob/{commit}/{path}#L{start}-L{end}"

SRC = "src/__module__"  # よく使うディレクトリを短縮定数にしておくと SNIPPETS が読みやすい

# key -> (repo, path, 開始行アンカー, 終了行アンカー, caption)
# 行番号ではなく内容で範囲を決める。アンカーが一意に当たらなければビルドが落ちる。
# 終了アンカーは "2:pattern" のように「開始行より後の N 個目の一致」を選べる（閉じ括弧や return が複数ある場合）
SNIPPETS: dict[str, tuple[str, str, str, str, str]] = {
    "example": ("P", f"{SRC}/__file__.py", "def __target_function__(", "    return __value__", "__この抜粋で何を示すか__"),
}

# 章 = (page id, 章番号, ナビ表示名, モバイル短縮名, その章に入れる h2 の id 列)
# "__head__" は最初の h2 より前（hero + doc-meta）を指す
CHAPTERS: list[tuple[str, str, str, str, list[str]]] = [
    ("intro", "0", "読み方とサマリ", "読み方", ["__head__", "summary"]),
    ("first", "1", "__章名__", "__短__", ["first"]),
    ("second", "2", "__章名__", "__短__", ["second"]),
    ("glossary", "3", "用語集", "用語", ["glossary"]),
]

# 出力ファイル名の幹（<stem>.html と <stem>.artifact.html を書く）
OUTPUT_STEM = "doc"

LIGHT_STYLE = "default"
DARK_STYLE = "github-dark"

# 実際に出現した Pygments のトークンクラス。使った分だけ CSS を出す
USED_TOKEN_CLASSES: set[str] = set()


def lexer_for(path: str):
    """ファイル名から lexer を決める（拡張子のない Dockerfile / .mk を含む）"""
    name = path.rsplit("/", 1)[-1]
    if name == "Dockerfile":
        return DockerLexer()
    if name.endswith(".mk") or name == "Makefile":
        return MakefileLexer()
    if name.endswith(".toml"):
        return TOMLLexer()
    return PythonLexer()


def resolve_range(key: str, lines: list[str], start_pat: str, end_pat: str) -> tuple[int, int]:
    """開始行・終了行を内容アンカーで解決する（1-origin, 両端含む）

    行番号を設定に直書きすると、コミットが進んだときに範囲が静かにずれて別のコードを引用してしまう。
    アンカーが一意に見つからなければビルドを落とし、ずれを必ず顕在化させる
    """
    starts = [i for i, ln in enumerate(lines) if start_pat in ln]
    if len(starts) != 1:
        raise SystemExit(f"{key}: start anchor {start_pat!r} matched {len(starts)} lines (need exactly 1)")
    start = starts[0]
    # 終了アンカーは "N:pattern" で「開始行より後の N 個目の一致」を選べる（同じ行が複数回現れる閉じ括弧・return 用）
    nth, _, pat = end_pat.partition(":")
    if nth.isdigit():
        index = int(nth)
    else:
        index, pat = 1, end_pat
    ends = [i for i, ln in enumerate(lines) if i > start and pat in ln]
    if len(ends) < index:
        raise SystemExit(f"{key}: end anchor {pat!r} occurrence #{index} not found after line {start + 1} (found {len(ends)})")
    return start + 1, ends[index - 1] + 1


def render(key: str) -> str:
    repo_key, path, start_pat, end_pat, caption = SNIPPETS[key]
    slug, root, commit = REPOS[repo_key]
    lines = pathlib.Path(root, path).read_text(encoding="utf-8").splitlines()
    start, end = resolve_range(key, lines, start_pat, end_pat)
    excerpt = "\n".join(lines[start - 1 : end])
    # nowrap=True でも Pygments は複数行トークン（docstring 等）を行ごとの span に割るため、
    # 出力を改行で分割して自前の行番号 gutter を前置しても span が壊れない
    marked_src = highlight(excerpt, lexer_for(path), HtmlFormatter(nowrap=True)).rstrip("\n")
    # 空白トークンの span は色を持たず嵩むだけなので中身に畳む
    marked_src = re.sub(r'<span class="w">(\s*)</span>', r"\1", marked_src)
    USED_TOKEN_CLASSES.update(re.findall(r'<span class="([\w-]+)">', marked_src))
    marked = marked_src.split("\n")
    body = "\n".join(f'<span class="ln">{start + i}</span>{line}' for i, line in enumerate(marked))
    url = PERMALINK.format(slug=slug, commit=commit, path=path, start=start, end=end)
    label = f"{path}:{start}-{end}" if repo_key == "P" else f"{slug.split('/')[1]}: {path}:{start}-{end}"
    return (
        '<figure class="code">\n'
        f'  <figcaption>{html.escape(caption)} — <a class="src" href="{url}"><code>{html.escape(label)}</code></a></figcaption>\n'
        f'  <div class="code-wrap"><pre>{body}</pre></div>\n'
        "</figure>"
    )


def _style_rules(style: str) -> dict[str, dict[str, str]]:
    """Pygments のスタイル定義を {トークンクラス: {プロパティ: 値}} へ解す"""
    rules: dict[str, dict[str, str]] = {}
    for line in HtmlFormatter(style=style).get_style_defs(".x").splitlines():
        m = re.match(r"^\.x \.([\w-]+) \{ (.*?) \}", line)
        if m is None:
            continue
        props: dict[str, str] = {}
        for decl in m.group(2).split(";"):
            key, _, value = decl.partition(":")
            if key.strip() and value.strip():
                props[key.strip()] = value.strip()
        rules[m.group(1)] = props
    return rules


def pygments_css() -> str:
    """トークン色を CSS 変数に逃がし、テーマごとに変数だけ差し替える

    Pygments のスタイルシートをテーマぶん丸ごと 2 枚貼ると 20KB 超になるため、
    実際に出現したクラスに絞り、色は `--t-<class>` 変数で共有する（太字/斜体は light 側の指定を両テーマ共通で使う）
    """
    light = _style_rules(LIGHT_STYLE)
    dark = _style_rules(DARK_STYLE)
    classes = sorted(c for c in USED_TOKEN_CLASSES if c in light or c in dark)

    base: list[str] = []
    for cls in classes:
        emphasis = {k: v for k, v in light.get(cls, {}).items() if k in ("font-weight", "font-style", "text-decoration")}
        decls = "".join(f" {k}: {v};" for k, v in emphasis.items())
        base.append(f".code-wrap pre .{cls} {{ color: var(--t-{cls});{decls} }}")

    # そのテーマに色の指定が無いクラスは地の文の色（inherit）にする。他方のテーマの色を借りると、
    # dark の明るい色が light の地に乗って読めなくなる（default の p や n）
    def vars_block(rules: dict[str, dict[str, str]]) -> str:
        out = []
        for cls in classes:
            color = rules.get(cls, {}).get("color") or "inherit"
            out.append(f"  --t-{cls}: {color};")
        return "\n".join(out)

    return "\n".join(
        [
            "\n".join(base),
            ":root {",
            vars_block(light),
            "}",
            "@media (prefers-color-scheme: dark) {",
            '  :root:not([data-theme="light"]) {',
            vars_block(dark),
            "  }",
            "}",
            ':root[data-theme="dark"] {',
            vars_block(dark),
            "}",
            ':root[data-theme="light"] {',
            vars_block(light),
            "}",
        ]
    )


# 採番しない節（サマリなど）
UNNUMBERED_SECTIONS = {"summary"}


def number_sections(doc: str) -> str:
    """h2 を出現順に採番し、`<a href="#id">§</a>` の相互参照へ同じ番号を埋める

    節を足し引きしても番号と参照が自動で揃う。手書き番号は必ずどこかで腐るため置かない
    """
    order = [sid for sid in re.findall(r'<h2 id="([a-z0-9-]+)"', doc) if sid not in UNNUMBERED_SECTIONS]
    num = {sid: i + 1 for i, sid in enumerate(order)}

    def head(m: re.Match[str]) -> str:
        sid = m.group(1)
        return m.group(0) if sid in UNNUMBERED_SECTIONS else f'{m.group(0)}{num[sid]}. '

    doc = re.sub(r'<h2 id="([a-z0-9-]+)">', head, doc)

    def xref(m: re.Match[str]) -> str:
        sid = m.group(1)
        if sid not in num:
            raise SystemExit(f"xref to unnumbered/unknown section: #{sid}")
        return f'<a href="#{sid}">§{num[sid]}</a>'

    return re.sub(r'<a href="#([a-z0-9-]+)">§</a>', xref, doc)


def render_toc(doc: str) -> str:
    """{{TOC}} を h2 の採番済みリストへ置換する（節の増減に自動追随させる）"""
    items = []
    for sid, title in re.findall(r'<h2 id="([a-z0-9-]+)">(.*?)<a class="anchor"', doc, re.S):
        if sid in UNNUMBERED_SECTIONS:
            continue
        items.append(f'    <li><a href="#{sid}">{title.strip()}</a></li>')
    body = "\n".join(items)
    return doc.replace("{{TOC}}", f'<nav class="toc" aria-label="目次">\n  <h2>目次</h2>\n  <ol>\n{body}\n  </ol>\n</nav>')


def build_spa(body: str) -> str:
    """h2 単位のセクションを章 article へまとめ、章ナビと切替 JS を付ける"""
    parts = re.split(r'(?=<h2 id="[a-z0-9-]+")', body)
    sections: dict[str, str] = {"__head__": parts[0]}
    order: list[str] = ["__head__"]
    for part in parts[1:]:
        m = re.match(r'<h2 id="([a-z0-9-]+)"', part)
        if m is None:
            raise SystemExit("section without id")
        sections[m.group(1)] = part
        order.append(m.group(1))

    mapped = [sid for _, _, _, _, ids in CHAPTERS for sid in ids]
    missing = [sid for sid in order if sid not in mapped]
    if missing:
        raise SystemExit(f"sections not assigned to a chapter: {missing}")

    articles: list[str] = []
    for idx, (page, num, label, _short, ids) in enumerate(CHAPTERS):
        chunks = [sections[sid] for sid in ids]
        prev_btn = (
            f'<button type="button" data-goto="{CHAPTERS[idx - 1][0]}">← {CHAPTERS[idx - 1][1]}. {CHAPTERS[idx - 1][2]}</button>'
            if idx > 0
            else "<button type=\"button\" disabled>← 前の章</button>"
        )
        next_btn = (
            f'<button type="button" data-goto="{CHAPTERS[idx + 1][0]}">{CHAPTERS[idx + 1][1]}. {CHAPTERS[idx + 1][2]} →</button>'
            if idx < len(CHAPTERS) - 1
            else "<button type=\"button\" disabled>次の章 →</button>"
        )
        articles.append(
            f'<article class="page{" active" if idx == 0 else ""}" id="page-{page}" data-page="{page}" aria-label="{html.escape(num + ". " + label)}">\n'
            + "".join(chunks).rstrip()
            + f'\n<div class="page-nav">{prev_btn}{next_btn}</div>\n</article>'
        )

    side = "\n".join(
        f'  <button type="button" data-goto="{page}"><span class="n">{num}</span><span class="t">{html.escape(label)}</span></button>'
        for page, num, label, _short, _ids in CHAPTERS
    )
    bar = "\n".join(f'  <button type="button" data-goto="{page}">{html.escape(short)}</button>' for page, _num, _label, short, _ids in CHAPTERS)

    script = """
<script>
(function () {
  var pages = Array.prototype.slice.call(document.querySelectorAll("article.page"));
  var ids = pages.map(function (p) { return p.getAttribute("data-page"); });
  var navButtons = Array.prototype.slice.call(document.querySelectorAll("nav.side button, nav.mobile-bar button"));

  function setActive(id) {
    pages.forEach(function (p) { p.classList.toggle("active", p.getAttribute("data-page") === id); });
    navButtons.forEach(function (b) { b.setAttribute("aria-current", b.getAttribute("data-goto") === id ? "true" : "false"); });
  }
  function go(id, anchor) {
    if (ids.indexOf(id) < 0) { return; }
    setActive(id);
    var target = anchor ? document.getElementById(anchor) : null;
    if (target) { target.scrollIntoView(); } else { window.scrollTo(0, 0); }
  }
  function pageOf(el) {
    var a = el.closest ? el.closest("article.page") : null;
    return a ? a.getAttribute("data-page") : null;
  }
  function route() {
    var h = "";
    try { h = decodeURIComponent(location.hash.replace(/^#/, "")); } catch (e) { h = ""; }
    if (!h) { go(ids[0]); return; }
    if (ids.indexOf(h) >= 0) { go(h); return; }
    var el = document.getElementById(h);
    var page = el ? pageOf(el) : null;
    if (page) { go(page, h); } else { go(ids[0]); }
  }
  document.addEventListener("click", function (e) {
    var t = e.target;
    if (!t || !t.closest) { return; }
    var btn = t.closest("[data-goto]");
    if (btn) {
      e.preventDefault();
      var id = btn.getAttribute("data-goto");
      if (ids.indexOf(id) >= 0) { history.replaceState(null, "", "#" + id); go(id); }
      return;
    }
    var a = t.closest('a[href^="#"]');
    if (!a) { return; }
    var hash = a.getAttribute("href").slice(1);
    if (!hash) { return; }
    var el = document.getElementById(hash);
    if (!el) { return; }
    e.preventDefault();
    history.replaceState(null, "", "#" + hash);
    if (ids.indexOf(hash) >= 0) { go(hash); } else { go(pageOf(el), hash); }
  });
  window.addEventListener("hashchange", route);
  route();
})();
</script>
""".strip()

    return (
        '<div class="shell">\n'
        '<nav class="side" aria-label="章ナビゲーション">\n'
        '  <div class="side-title">CHAPTERS</div>\n'
        f"{side}\n"
        '  <div class="side-foot">__namespace/repo__<br>@ __shorthash__ / __YYYY-MM-DD__</div>\n'
        "</nav>\n"
        '<main class="wrap">\n'
        + "\n\n".join(articles)
        + "\n</main>\n</div>\n"
        '<nav class="mobile-bar" aria-label="章（モバイル）">\n'
        f"{bar}\n"
        "</nav>\n"
        + script
    )


def main() -> None:
    here = pathlib.Path(__file__).parent
    template = (here / "template.html").read_text(encoding="utf-8")
    used: set[str] = set()

    def sub(m: re.Match[str]) -> str:
        key = m.group(1)
        if key not in SNIPPETS:
            raise SystemExit(f"unknown snippet key: {key}")
        used.add(key)
        return render(key)

    out = re.sub(r"\{\{SNIP:([a-z_]+)\}\}", sub, template)
    if "{{SNIP" in out:
        raise SystemExit("unreplaced placeholder remains")
    unused = set(SNIPPETS) - used
    if unused:
        print(f"warning: unused snippets: {sorted(unused)}", file=sys.stderr)

    out = out.replace("/*{{PYGMENTS_CSS}}*/", pygments_css())

    out = number_sections(out)
    out = render_toc(out)
    if "{{TOC}}" in out:
        raise SystemExit("TOC placeholder not replaced")

    m = re.search(r'<div class="wrap">\n(.*)\n</div>\n</body>', out, re.S)
    if m is None:
        raise SystemExit("failed to locate body wrapper")
    out = out[: m.start()] + build_spa(m.group(1)) + "\n</body>" + out[m.end() :]

    (here / f"{OUTPUT_STEM}.html").write_text(out, encoding="utf-8")

    # Artifact 版: doctype/html/head/body を外し、title と style は本文先頭に残す
    head = re.search(r"<title>.*?</style>", out, re.S)
    inner = re.search(r"<body>(.*)</body>", out, re.S)
    if head is None or inner is None:
        raise SystemExit("failed to split for artifact variant")
    (here / f"{OUTPUT_STEM}.artifact.html").write_text(head.group(0) + "\n" + inner.group(1), encoding="utf-8")
    print(f"ok: {len(used)} snippets, {len(CHAPTERS)} chapters, {len(out)} chars")


if __name__ == "__main__":
    main()
