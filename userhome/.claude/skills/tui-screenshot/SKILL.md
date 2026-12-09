---
name: tui-screenshot
description: X も端末エミュレータも無いサーバで、tmux 上の TUI (主に nvim) の画面を PNG にする。tmux capture-pane -e の ANSI をセル幅固定の HTML にして playwright-core + chromium で撮る。等幅フォントは HackGen Console NF、配色はダーク前提。日本語混在でも縦分割線がずれない。nvim のレイアウト・重なり・ハイライトを画像で確かめたいとき、設定変更の before/after を残したいとき、Artifact や HTML 文書に nvim の実写を載せたいときに使う。
---

# tui-screenshot

tmux で TUI を起こし、その画面を PNG にする。
同梱の `tuishot.sh` 1 本で完結する。`SKILLDIR` = このスキルのディレクトリ。

このディレクトリに `local/` があれば、その中の md も読み、本文の規範に加えて従う。
`local/` は環境ごとの補足（所属組織の規約や実例）で、本文と食い違うときは `local/` を優先する。

## いつ使うか

- nvim のレイアウト・フロート・ハイライトを画像で確かめたい (headless では位置関係が見えない)
- 設定変更の before/after を画像で残したい
- Artifact や HTML 文書に nvim や tmux の実写を載せたい

## いつ使わないか

- 文字列の有無だけ確かめたい (`tmux capture-pane -p` のテキストで足りる)
- マウス操作やアニメーションの確認 (静止画 1 枚しか撮れない)

## 使い方

```bash
$SKILLDIR/tuishot.sh -o out.png -k ':25 Enter;;:DotfilesHelp Enter' -- nvim scripts/lib/link.sh
```

| オプション | 意味 | 既定 |
|---|---|---|
| `-o` | 出力 PNG | 必須 |
| `-s` | 端末サイズ `COLSxROWS` | `140x40` |
| `-k` | 起動後に送るキー列。`tmux send-keys` の引数を `;;` 区切りで並べる | なし |
| `-w` | 起動待ち秒 | `4` |
| `-c` | 半角 1 セルの px | `8` |
| `-x` | deviceScaleFactor | `2` |
| `-K` | 撮影後も tmux セッション `tuishot` を残す | 消す |
| `-a` | 既存の tmux セッション名。起動を飛ばして撮るだけ。サイズはそのセッションから取り、撮影後も残す | なし |

`--` の後がコマンド。カレントディレクトリで起動する。
撮った PNG は Read ツールで自分の目で確かめられる。

多段の操作 (デバッガの breakpoint で止めてから撮る、外から curl を投げて止まった画面を撮る等) は、
`-K` で残したセッション、または自分で `tmux new-session -d -s <name> -x 140 -y 40` して起こしたセッションに `tmux send-keys` で操作を送り、
節目ごとに `-a <name>` で撮る。

```bash
tmux new-session -d -s dbg -x 140 -y 40 -c "$PWD"
tmux send-keys -t dbg 'TERM=xterm-256color COLORTERM=truecolor nvim src/app.py' Enter; sleep 4
tmux send-keys -t dbg ':25' Enter F9; sleep 1
$SKILLDIR/tuishot.sh -o 01-breakpoint.png -a dbg
tmux send-keys -t dbg F5; sleep 2                      # 構成選択のプロンプトが出る
$SKILLDIR/tuishot.sh -o 02-config-picker.png -a dbg
```

ファンクションキーは `tmux send-keys` のキー名 (`F5` `F9` `S-F5` など) で送れる。

初回は HackGen NF (約 25MB) と playwright-core を取得する。chromium は `~/.cache/ms-playwright` にある物を使い、無ければ取得する。

## 仕組みと、そうしている理由

1. tmux を detached で起こし、`capture-pane -e -p` で ANSI 付きテキストを取る
2. `ansi2html.py` が各 run を「wcwidth で数えたセル数 × セル px」の固定幅 `inline-block` にする
3. `shot.mjs` が file:// で開き、`body` の実寸で PNG に撮る

**幅をセル数で固定する理由**: フォントの送り幅に任せると、日本語の多い行ほど右へずれて縦分割線が波打つ。

**フォントサイズが 15.1704px のような値になる理由**: Chromium はグリフ送りを整数 px に丸める。HackGen の半角送りは 540/1024 em なので、16px だと半角 8px・全角 17px になって 1:2 が崩れる (2026-09-10 に実測)。半角がちょうど整数 px になる font-size を `CELL × 1024 / 540` で逆算している。`-c` を変えるときもこの関係は保たれる。

**背景色を自分で補う理由**: capture-pane は「未指定の背景色」を持たない。既定は catppuccin mocha 相当 (`#1e1e2e` / `#cdd6f4`) で、`ansi2html.py` 冒頭の `BG` / `FG` で変える。

## 制約

- 本物の端末描画ではない。行間・アンチエイリアスは Windows Terminal の見え方と違う
- 1 枚の静止画。カーソルの点滅や遷移は撮れない
- HackGen 以外のフォントを使うなら `ansi2html.py` の `FONT_PX` の分母 (540) をそのフォントの半角送り幅に変える

## 関連

- 撮った PNG を、本文のバイト数に上限のある公開先へ載せるときは、本文に base64 で埋めず、公開先の画像の同梱手段を使う
