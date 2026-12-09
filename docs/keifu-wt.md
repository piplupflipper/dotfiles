# keifu-wt 🧬

[piplupflipper/keifu の keifu-wt ブランチ](https://github.com/piplupflipper/keifu/tree/keifu-wt) は commit グラフの TUI である [trasta298/keifu](https://github.com/trasta298/keifu) の個人 fork。
gwq の worktree 運用に合わせて、読み取りと移動の専用ツールにしてある 👀
checkout・commit・push などの書き換えは外してあるので、どの worktree から開いても安全。
fork 側の詳しい差分は keifu-wt ブランチの `FORK.md` にある。

## 使い方

| 操作 | なに |
|---|---|
| `kf` (fish の abbr) | 今のリポジトリを `keifu-wt` で開く |
| tmux の `prefix g` | 今の pane のディレクトリを `keifu-wt` で新しい window に開く |
| `keifu-wt` の Enter | commit の全画面ビュー (メッセージ全文 + 全ファイルの diff)。`p` で `git show` (delta) に抜ける |
| `keifu-wt` の `Ctrl+o` | 選択ブランチの worktree を開く 🚪 |

グラフのブランチ名の後ろに出る印は `⌂` が worktree あり、`⌂*` が未コミットあり、`⌂✓` が片付け候補。
`⌂✓` の判定は `gwq-gc` の既定と同じなので、見つけたら `gwq-gc --apply` で片付ければ OK 🧹

## Ctrl+o のしくみ

`keifu-wt` は開き方を知らない。
`~/.config/keifu/config.toml` の `open_command` に書いた `keifu-open` (`~/.local/bin`) を呼ぶだけ。

`keifu-open` がやること:

- herdr の中 → ブランチ名を label にした tab を、`keifu-wt` が居る workspace に作ってそこへ移る
- tmux の中 → ブランチ名の window を作ってそこへ移る
- 同じ名前の tab / window が既にあれば、新しく作らずそこへ移る
- worktree が無いブランチ → `keifu-wt` が確認を出し、OK なら `gwq add` で作ってから開く。リモートにしか無いブランチは、追跡するローカルブランチを先に作る
- herdr でも tmux でもない → 失敗にして、理由を `keifu-wt` のエラー表示に出す

herdr で worktree ごとに workspace を分けたいなら、`KEIFU_OPEN_HERDR=workspace` を環境に入れておく (`herdr worktree open` を使う)。

## 入れ方

`dotfiles.sh setup` の `install_keifu_wt` (`scripts/lib/setup.sh`) が、GitHub の keifu-wt ブランチから `cargo install` して `~/.local/bin/keifu-wt` に置く。
cargo は mise 管理の rust を使う。
mise の `github:trasta298/keifu` (upstream の `keifu`) とはバイナリ名が違うので同居できる。
更新したいときは `~/.local/bin/keifu-wt` を消して `dotfiles.sh setup` をもう一度。

## まだ無いもの

- herdr から `keifu-wt` を開くキー。まだ割り当てていないので、足すなら herdr の設定 (`~/.config/herdr/config.toml`) に書く
