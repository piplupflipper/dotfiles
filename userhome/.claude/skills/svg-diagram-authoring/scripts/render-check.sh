#!/usr/bin/env bash
# 使い方: render-check.sh <page.html> [out_dir]
# ページ本体（<title> と <style> から始まる Artifact 用 HTML、または完全な HTML）を headless Chrome で
# 幅 1100 と 400 の 2 通りで描画し、PNG を 2600px ごとに分割して out_dir に置く。
# Read ツールで PNG を開き、ラベルの重なり・箱からの文字はみ出し・矢印とラベルの衝突を目で確認する。
set -euo pipefail
page=$(readlink -f "$1"); out=${2:-$(dirname "$page")/render-check}; mkdir -p "$out"
CH=$(ls -d ~/.cache/ms-playwright/chromium-*/chrome-linux*/chrome 2>/dev/null | tail -1)
[ -z "$CH" ] && CH=$(command -v google-chrome chromium chromium-browser 2>/dev/null | head -1)
[ -z "$CH" ] && { echo "chrome not found" >&2; exit 1; }
wrap="$out/wrap.html"
if grep -qi '<html' "$page"; then cp "$page" "$wrap"; else
  printf '<!doctype html><html lang="ja"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head><body style="margin:0;font:14px system-ui">' > "$wrap"
  cat "$page" >> "$wrap"; echo '</body></html>' >> "$wrap"; fi
for w in 1100 400; do
  timeout 120 "$CH" --headless=new --no-sandbox --disable-gpu --hide-scrollbars --window-size=${w},24000 --screenshot="$out/shot-$w.png" "file://$wrap" >/dev/null 2>&1 || true
done
python3 -I - "$out" <<'PY'
import sys
from PIL import Image
out=sys.argv[1]
for w in (1100,400):
    im=Image.open(f'{out}/shot-{w}.png'); W,H=im.size; g=im.convert('L')
    bottom=H-1
    for y in range(H-1,0,-40):
        if g.crop((0,y,W,y+1)).getextrema()[0]<200: bottom=y; break
    step=2600; i=0
    for a in range(0,bottom+1,step):
        im.crop((0,a,W,min(a+step,bottom+60,H))).save(f'{out}/w{w}-part{i:02d}.png'); i+=1
    print(f'width {w}: content height {bottom}px, {i} parts')
PY
echo "PNG: $out"
