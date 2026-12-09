# Neovim ⌨️

起動は `vi` (= nvim の abbr)。Leader は `Space` 🚀
個人ファイル `~/.config/nvim/init.lua` (管理外) が共通の `init.common.lua` (symlink) を読む二段構造だよ。

## 📖 まずこの 2 つ

| コマンド | なに |
|---|---|
| `:DotfilesHelp` | dotfiles 固有のキーマップ / コマンド一覧 (手書きの正。`q` で閉じる) |
| `:DotfilesStatus` | LSP / formatter / DAP / Treesitter の導入状況 🩺。足りなければ `mise use -g ...` の hint が出る 💡 |

機能ごとの動的ヘルプもある: `<leader>l?` (LSP) / `<leader>g?` (Git) / `<leader>m?` (MrReview) / `<leader>d?` (DAP) / `g?` (gitlab.nvim)

## 🧭 よく使うキー

| 場面 | キー |
|---|---|
| バッファ | `Tab` / `S-Tab` 次 / 前、`<leader>x` 閉じる |
| 検索 (fzf-lua) | `<C-p>` / `<leader>ff` ファイル、`<leader>fg` live grep、`<leader>fb` バッファ、`<leader>ft` TODO 一覧 |
| ファイルツリー (neo-tree) | `<leader>e` フロート、`<leader>E` 左サイドバー常駐 |
| LSP | `<F2>` rename、`<C-.>` code action、`<F12>` definition、`<S-F12>` references、`<F8>` / `<S-F8>` 診断 次 / 前 |
| Git (gitsigns) | `]h` / `[h` hunk 移動、`<leader>gb` blame、`<leader>gs` / `gr` stage / reset |
| Diff (diffview) | `<leader>gv` 作業ツリー差分、`<leader>gH` ファイル履歴 |
| DAP | `<F5>` 開始、`<F9>` ブレークポイント、`<F10>` / `<F11>` step over / into、`<leader>du` UI |
| 編集 | `saiw(` / `sr("` (sandwich)、`<C-_>` コメント、`<C-a>` / `<C-x>` 増減 (dial) |
| 移動 | `Alt-h/j/k/l` tmux / herdr のペインと透過移動 ✨ |

## 🔍 MR レビュー (2 系統)

| 方式 | 入口 | 向き |
|---|---|---|
| MrReview (自作、要 glab) | `:MrReview [base]` / `:MrReviewScope` | 差分を順に見て `<leader>x` で確認済みに。`:MrComment` / `:MrThread` でコメント、draft は `:MrDraftToggle` → `:MrDraftPublish` |
| gitlab.nvim (要 GITLAB_TOKEN) | `glS` | discussion ツリー (`gld`)、approve `glA`、merge `glM` |

MrReview の statusline は `MR !番号` と進捗 `i/N` を出す。⚠ が出たらローカルが古い (赤 = base 不一致、黄 = HEAD ずれ) 🚦

## 🔧 LSP / formatter の方針

- Mason は使わず **mise 一本管理**。shell と nvim で同じバイナリを使う
- プロジェクト内の `node_modules/.bin` / `.venv/bin` があればグローバルより優先 📦
- 保存時に自動 format (conform.nvim) 🧽
- Python (pyright / ty) の uv プロジェクトでのアタッチと venv 解決は `lua/plugins/lspconfig.lua` 冒頭コメントが正

## 🐞 DAP

Python / JS / TS 対応。`:DapScratch` (`<leader>ds`) でカーソル下の Python 関数を狙い撃ちする pytest 雛形を `~/.cache/nvim/dap-scratch/` に生成できる 🎯

## 🔄 こまかいこと

- クリップボードは OSC52。ssh 越しでもホスト側に届く 📋
- `:ReloadConfig` で設定を再読み込み、`:BDel[!]` でバッファ削除
- dotfiles 固有のキーを追加・変更したら `lua/core/help.lua` (`:DotfilesHelp`) も更新すること
