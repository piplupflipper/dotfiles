"""公開する報告 HTML の静的な検査

実行: python3 -I check_report.py <report.html> [--max-bytes 200000]
- タグの対応（void 要素を除く）、id の重複、ページ内リンク（href="#..."）の到達先
- 未展開のプレースホルダ（{{...}}、%%...%%）が残っていないか、バイト数が上限以内か
- details が既定で閉じていること（open 属性を持たない。目次の details も HTML では閉じ、JS が幅で開く）
- 判定のピルが絵文字、文字、class の 3 つをそろえていること
- 目次（#toc）のリンクが本文の h2 と h3 をすべて指していること
- 図の SVG が同じ svg の中の marker だけを参照し、色の値、style、script を中に持たないこと
- コードブロック（pre > code）がすべて言語名の class を持ち、着色されていること（言語名 text の出力やログは着色を問わない）
permalink のコミットと行範囲、地の文の禁止語の検査は文書ごとに足す（html-doc-build「規範違反を機械で拾う」）。
"""

import argparse
import html
import re
import sys
from html.parser import HTMLParser
from pathlib import Path

VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"}
PILL_OF = {"ok": ("✅", "OK"), "ng": ("❌", "NG"), "hold": ("⏸️", "保留")}


class P(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.stack: list[str] = []
        self.errors: list[str] = []
        self.ids: dict[str, int] = {}
        self.hrefs: list[str] = []

    def _attrs(self, attrs: list[tuple[str, str | None]]) -> dict[str, str | None]:
        a = dict(attrs)
        if a.get("id"):
            self.ids[a["id"]] = self.ids.get(a["id"], 0) + 1
        return a

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        a = self._attrs(attrs)
        if tag == "a" and a.get("href"):
            self.hrefs.append(a["href"] or "")
        if tag not in VOID:
            self.stack.append(tag)

    def handle_startendtag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        self._attrs(attrs)

    def handle_endtag(self, tag: str) -> None:
        if tag in VOID:
            return
        if not self.stack or self.stack[-1] != tag:
            self.errors.append(f"終了タグの不一致: </{tag}>（開いているのは {self.stack[-3:]}）、位置 {self.getpos()}")
            if tag in self.stack:
                while self.stack and self.stack.pop() != tag:
                    pass
            return
        self.stack.pop()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("html")
    ap.add_argument("--max-bytes", type=int, default=200_000)
    a = ap.parse_args()
    text = Path(a.html).read_text()
    problems: list[str] = []

    size = len(text.encode())
    print(f"bytes: {size}")
    if size > a.max_bytes:
        problems.append(f"{a.max_bytes} バイトを超えた: {size}")

    p = P()
    p.feed(text)
    p.close()
    problems += p.errors
    if p.stack:
        problems.append(f"閉じていないタグ: {p.stack}")
    dup = {k: v for k, v in p.ids.items() if v > 1}
    if dup:
        problems.append(f"id の重複: {dup}")
    internal = [h for h in p.hrefs if h.startswith("#")]
    for h in internal:
        if html.unescape(h[1:]) not in p.ids:
            problems.append(f"ページ内リンクの到達先が無い: {h}")
    print(f"ids: {len(p.ids)}, internal links: {len(internal)}")

    body = re.sub(r"<(style|script)[^>]*>.*?</\1>", " ", text, flags=re.S)
    for pat in (r"\{\{[^}]*\}\}", r"%%[A-Z]+[^%]*%%"):
        for m in re.finditer(pat, body):
            problems.append(f"未展開: {m.group(0)[:60]}")

    opened = [d for d in re.findall(r"<details[^>]*>", text) if re.search(r"\sopen(\s|>|=)", d)]
    print(f"details: {len(re.findall(r'<details', text))}, folds: {len(re.findall(r'<details class=\"fold\"', text))}")
    if opened:
        problems.append(f"既定で開いている details: {opened}")

    pills = re.findall(r'<span class="pill (ok|ng|hold)"><span aria-hidden="true">([^<]+)</span> ([^<]+)</span>', text)
    print(f"pills: {len(pills)}")
    if len(pills) != text.count('<span class="pill '):
        problems.append("判定のピルに、絵文字と文字と class の形をしていないものがある")
    for k, e, w in pills:
        if PILL_OF[k] != (e, w):
            problems.append(f"判定のピルの組がずれている: class={k} 絵文字={e} 文字={w}")

    m = re.search(r'<details class="toc" id="toc">.*?</details>', text, flags=re.S)
    if not m:
        problems.append("目次（details#toc）が無い")
    else:
        toc_ids = set(re.findall(r'href="#([^"]+)"', m.group(0)))
        head_ids = set(re.findall(r'<h[23] id="([^"]+)"', text))
        if head_ids - toc_ids:
            problems.append(f"目次に無い見出し: {sorted(head_ids - toc_ids)}")

    svgs = re.findall(r"<svg.*?</svg>", text, flags=re.S)
    for i, svg in enumerate(svgs, 1):
        defined = set(re.findall(r'<marker id="([^"]+)"', svg))
        used = set(re.findall(r"url\(#([^)]+)\)", svg))
        if used - defined:
            problems.append(f"図 {i}: 同じ svg に無い marker を参照: {used - defined}")
        if re.search(r'(fill|stroke)="#', svg) or "<style" in svg or "<script" in svg:
            problems.append(f"図 {i}: svg の中に色の値か style か script がある")
    print(f"svgs: {len(svgs)}")

    codes = re.findall(r"<pre[^>]*>\s*<code([^>]*)>(.*?)</code>", text, flags=re.S)
    for i, (attrs, inner) in enumerate(codes, 1):
        m = re.search(r'class="[^"]*language-([\w+#.-]+)', attrs)
        if not m:
            problems.append(f"コードブロック {i}: 言語名が無い（出力やログなら language-text）: {html.unescape(inner)[:40]!r}")
        elif m.group(1) not in ("text", "plaintext", "txt") and "<span class=" not in inner:
            problems.append(f"コードブロック {i}: language-{m.group(1)} なのに着色されていない")
    print(f"code blocks: {len(codes)}")

    for x in problems:
        print("NG", x)
    print("OK" if not problems else f"{len(problems)} 件")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
