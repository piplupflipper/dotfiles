#!/usr/bin/env bash
# tmux 上で TUI (nvim など) を起こし、画面を PNG にする。
#   tuishot.sh -o out.png [-s 140x40] [-k 'keys;;keys'] [-w 4] [-c 8] [-x 2] [-K] -- <command...>
#   tuishot.sh -o out.png -a <session> [-k 'keys;;keys'] [-c 8] [-x 2]
#     -o  出力 PNG (必須)
#     -a  既存の tmux セッションを撮る (起動せず、サイズはそのセッションから取り、撮影後も残す)。
#         多段操作 (breakpoint で止めてから撮る等) は自分で tmux send-keys してから -a で撮る
#     -s  端末サイズ COLSxROWS (既定 140x40)
#     -k  起動後に送るキー列。tmux send-keys の引数を ';;' 区切りで並べる (例 ':25 Enter;;:DotfilesHelp Enter')
#     -w  起動待ち秒 (既定 4)
#     -c  半角 1 セルの px (既定 8。HackGen の半角送り 540/1024em が整数 px になる font-size を逆算する)
#     -x  deviceScaleFactor (既定 2)
#     -K  撮影後も tmux セッション (tuishot) を残す
# 依存: tmux, uv (wcwidth), node/npm, ~/.cache/ms-playwright の chromium。HackGen NF は無ければ取得する。
set -euo pipefail
SKILLDIR=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
CACHE=${TUISHOT_CACHE:-$HOME/.cache/tuishot}
FONTDIR=$HOME/.local/share/fonts/HackGen
PW_VER=${TUISHOT_PW_VER:-1.62.1}   # ~/.cache/ms-playwright/chromium-1234 に対応する playwright-core
SESSION=tuishot

out=""; size=140x40; keys=""; wait_s=4; cell=8; scale=2; keep=0; attach=""
while getopts 'o:s:k:w:c:x:Ka:' opt; do
  case $opt in
    o) out=$OPTARG;; s) size=$OPTARG;; k) keys=$OPTARG;; w) wait_s=$OPTARG;;
    c) cell=$OPTARG;; x) scale=$OPTARG;; K) keep=1;; a) attach=$OPTARG;; *) exit 2;;
  esac
done
shift $((OPTIND - 1))
if [ -n "$attach" ]; then
  [ -n "$out" ] || { sed -n '2,15p' "$0"; exit 2; }
  SESSION=$attach; keep=1
  tmux has-session -t "$SESSION" 2>/dev/null || { echo "[tuishot] tmux session not found: $SESSION" >&2; exit 1; }
  cols=$(tmux display-message -p -t "$SESSION" '#{pane_width}'); rows=$(tmux display-message -p -t "$SESSION" '#{pane_height}')
else
  [ -n "$out" ] && [ $# -gt 0 ] || { sed -n '2,15p' "$0"; exit 2; }
  cols=${size%x*}; rows=${size#*x}
fi
mkdir -p "$CACHE"

# --- 依存の用意 (初回だけ) ---
if [ ! -f "$FONTDIR/HackGenConsoleNF-Regular.ttf" ]; then
  echo "[tuishot] HackGen NF を取得: $FONTDIR" >&2
  mkdir -p "$FONTDIR"
  curl -sSLo "$CACHE/hackgen_nf.zip" https://github.com/yuru7/HackGen/releases/download/v2.10.0/HackGen_NF_v2.10.0.zip
  unzip -o -j -q "$CACHE/hackgen_nf.zip" '*.ttf' -d "$FONTDIR"
  fc-cache -f "$HOME/.local/share/fonts" >/dev/null || true
fi
if [ ! -d "$CACHE/node_modules/playwright-core" ]; then
  echo "[tuishot] playwright-core@$PW_VER を $CACHE に導入" >&2
  (cd "$CACHE" && npm install --silent --no-package-lock --no-save "playwright-core@$PW_VER" >/dev/null)
fi

# --- tmux で起動して capture (-a なら起動を飛ばして既存セッションを撮る) ---
if [ -z "$attach" ]; then
  tmux kill-session -t "$SESSION" 2>/dev/null || true
  tmux new-session -d -s "$SESSION" -x "$cols" -y "$rows" -c "$PWD"
  tmux send-keys -t "$SESSION" "TERM=xterm-256color COLORTERM=truecolor $*" Enter
  sleep "$wait_s"
fi
if [ -n "$keys" ]; then
  while IFS= read -r -d '' k; do
    # shellcheck disable=SC2086
    tmux send-keys -t "$SESSION" $k
    sleep 0.7
  done < <(printf '%s' "$keys" | sed 's/;;/\x0/g'; printf '\0')
fi
sleep 1
tmux capture-pane -t "$SESSION" -e -p > "$CACHE/cap.ansi"
tmux capture-pane -t "$SESSION" -p > "$CACHE/cap.txt"
[ "$keep" = 1 ] || tmux kill-session -t "$SESSION"

# --- HTML → PNG ---
uv run --quiet --with wcwidth python "$SKILLDIR/ansi2html.py" "$CACHE/cap.ansi" "$CACHE/cap.html" "$cols" "$FONTDIR" "$cell"
TUISHOT_CACHE="$CACHE" SCALE="$scale" node "$SKILLDIR/shot.mjs" "$CACHE/cap.html" "$out"
echo "$out"
