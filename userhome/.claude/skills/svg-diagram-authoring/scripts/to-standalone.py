#!/usr/bin/env python3
"""ページ埋め込み用に書いた <svg> を、GitLab の issue と MR に貼れる単体の .svg に変換する。

使い方: to-standalone.py <in.svg> [out.svg]

<img> で表示される SVG はページの CSS を読めないので、references/svg-style.css のライトの配色トークンと
svg のクラス規則を <style> として SVG の中へ入れ、背景を白で塗り、xmlns と width/height を補う。
out を省くと <in> の拡張子の前に .standalone を付けたパスへ書く。
"""
import re
import sys
from pathlib import Path

CSS = Path(__file__).resolve().parent.parent / "references" / "svg-style.css"


def build_style() -> str:
    css = CSS.read_text(encoding="utf-8")
    tokens = re.search(r":root\{(.*?)\}", css, re.S)
    if tokens is None:
        sys.exit("svg-style.css にライトの :root ブロックが無い")
    rules = [line for line in css.splitlines() if line.startswith("svg")]
    return "svg{" + tokens.group(1).strip() + "}\n" + "\n".join(rules)


def convert(src: str) -> str:
    m = re.search(r"<svg\b([^>]*)>", src)
    if m is None:
        sys.exit("<svg> の開始タグが無い")
    attrs = m.group(1)
    if "xmlns=" not in attrs:
        attrs += ' xmlns="http://www.w3.org/2000/svg"'
    vb = re.search(r'viewBox="\s*[-\d.]+\s+[-\d.]+\s+([\d.]+)\s+([\d.]+)\s*"', attrs)
    if vb is None:
        sys.exit("viewBox が無い")
    if not re.search(r"\swidth=", attrs):
        attrs += f' width="{vb.group(1)}" height="{vb.group(2)}"'
    if "class=" not in attrs:
        attrs += ' class="fig"'
    head = f"<svg{attrs}>\n<style>\n{build_style()}\n</style>\n<rect x=\"0\" y=\"0\" width=\"100%\" height=\"100%\" fill=\"#ffffff\"/>\n"
    return src[: m.start()] + head + src[m.end():]


def main() -> None:
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    src = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) == 3 else src.with_suffix(".standalone.svg")
    text = src.read_text(encoding="utf-8")
    start = text.find("<svg")
    end = text.rfind("</svg>")
    if start < 0 or end < 0:
        sys.exit("<svg> から </svg> までが見つからない")
    out.write_text('<?xml version="1.0" encoding="UTF-8"?>\n' + convert(text[start : end + len("</svg>")]) + "\n", encoding="utf-8")
    print(out)


if __name__ == "__main__":
    main()
