"""tmux capture-pane -e の出力を、セル幅固定の HTML にする。

usage: ansi2html.py <cap.ansi> <out.html> <cols> <fontdir> [cell_px]

Chromium はグリフ送りを整数 px に丸めるので、フォントサイズは HackGen の半角送り (540/1024 em) が
ちょうど cell_px になる値を逆算する。各 run は wcwidth で数えたセル数 × cell_px の固定幅で置く。
"""
import html, re, sys, unicodedata
from wcwidth import wcswidth

BG, FG = "#1e1e2e", "#cdd6f4"
CELL = int(sys.argv[5]) if len(sys.argv) > 5 else 8  # px。半角 1 セル
FONT_PX = CELL * 1024 / 540  # HackGen の半角送り幅 540/1024 em から逆算
LINE_PX = round(FONT_PX * 1.25)
ANSI16 = ["#45475a","#f38ba8","#a6e3a1","#f9e2af","#89b4fa","#f5c2e7","#94e2d5","#bac2de",
          "#585b70","#f38ba8","#a6e3a1","#f9e2af","#89b4fa","#f5c2e7","#94e2d5","#a6adc8"]

def c256(n):
    if n < 16: return ANSI16[n]
    if n < 232:
        n -= 16; r, g, b = n // 36, (n // 6) % 6, n % 6
        f = lambda v: 0 if v == 0 else 55 + 40 * v
        return "#%02x%02x%02x" % (f(r), f(g), f(b))
    v = 8 + 10 * (n - 232); return "#%02x%02x%02x" % (v, v, v)

class St:
    def __init__(s): s.fg = s.bg = None; s.bold = s.ital = s.ul = s.rev = False
    def css(s):
        fg, bg = s.fg or FG, s.bg or BG
        if s.rev: fg, bg = bg, fg
        d = [f"color:{fg}", f"background:{bg}"]
        if s.bold: d.append("font-weight:bold")
        if s.ital: d.append("font-style:italic")
        if s.ul: d.append("text-decoration:underline")
        return ";".join(d)

def apply(st, params):
    p = [int(x) if x else 0 for x in params.split(";")] if params else [0]
    i = 0
    while i < len(p):
        n = p[i]
        if n == 0: st.__init__()
        elif n == 1: st.bold = True
        elif n == 3: st.ital = True
        elif n == 4: st.ul = True
        elif n == 7: st.rev = True
        elif n == 22: st.bold = False
        elif n == 23: st.ital = False
        elif n == 24: st.ul = False
        elif n == 27: st.rev = False
        elif 30 <= n <= 37: st.fg = ANSI16[n - 30]
        elif 90 <= n <= 97: st.fg = ANSI16[n - 90 + 8]
        elif 40 <= n <= 47: st.bg = ANSI16[n - 40]
        elif 100 <= n <= 107: st.bg = ANSI16[n - 100 + 8]
        elif n == 39: st.fg = None
        elif n == 49: st.bg = None
        elif n in (38, 48):
            attr = "fg" if n == 38 else "bg"
            if i + 1 < len(p) and p[i + 1] == 5 and i + 2 < len(p):
                setattr(st, attr, c256(p[i + 2])); i += 2
            elif i + 1 < len(p) and p[i + 1] == 2 and i + 4 < len(p):
                setattr(st, attr, "#%02x%02x%02x" % tuple(p[i + 2:i + 5])); i += 4
        i += 1

SGR = re.compile(r"\x1b\[([0-9;]*)m")

def render_line(line, cols):
    st, out, pos, used = St(), [], 0, 0
    for m in SGR.finditer(line):
        txt = line[pos:m.start()]
        if txt:
            w = wcswidth(txt); w = len(txt) if w < 0 else w
            out.append(f'<span style="{st.css()};width:{w*CELL}px">{html.escape(txt)}</span>'); used += w
        apply(st, m.group(1)); pos = m.end()
    txt = line[pos:]
    if txt:
        w = wcswidth(txt); w = len(txt) if w < 0 else w
        out.append(f'<span style="{st.css()};width:{w*CELL}px">{html.escape(txt)}</span>'); used += w
    if used < cols:
        out.append(f'<span style="background:{BG};width:{(cols-used)*CELL}px"> </span>')
    return "<div>" + "".join(out) + "</div>"

src, dst, cols, font = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
lines = open(src, encoding="utf-8").read().rstrip("\n").split("\n")
body = "\n".join(render_line(l, cols) for l in lines)
open(dst, "w", encoding="utf-8").write(f"""<!doctype html><meta charset="utf-8"><style>
@font-face{{font-family:HG;src:url("file://{font}/HackGenConsoleNF-Regular.ttf")}}
@font-face{{font-family:HG;font-weight:bold;src:url("file://{font}/HackGenConsoleNF-Bold.ttf")}}
body{{margin:0;background:{BG};display:inline-block;padding:12px}}
#t{{font-family:HG,"HackGen Console NF",monospace;font-size:{FONT_PX:.4f}px;line-height:{LINE_PX}px;color:{FG};background:{BG}}}
#t div{{white-space:pre;height:{LINE_PX}px;display:flex}}
#t span{{display:inline-block;overflow:hidden;flex:none}}
</style><div id="t">{body}</div>""")
