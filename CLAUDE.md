dotfiles管理用のリポジトリ
シンボリックリンクを張っているので、このリポジトリ以下のファイルを更新すると即座に反映される

# 対応環境
Linux (Ubuntu / Omarchy) と macOS に対応。Linux はこの 2 つ以外 (素の Arch や Debian 等) を想定せず、`detect_os` で止める。
パッケージマネージャは Ubuntu=apt、Omarchy=pacman、macOS=Homebrew を前提とする (`$OS_KIND` は `ubuntu | omarchy | mac`)。OS パッケージの一覧は `userhome/.config/mise/conf.d/packages.toml` (mise の `[bootstrap.packages]`) に置く。既定では `dotfiles.sh setup` が不足を表示するだけ (sudo なし)。`--system-deps` を付けた時だけ不足を実インストールする (Linux は sudo、mac は brew)。docker (daemon/グループ設定が環境依存) と mac の C toolchain (Xcode CLT は GUI が要る) は一覧に載せず、`setup.sh` が存在だけを確かめる。

Omarchy は `~/.config/nvim` に LazyVim の設定を実ファイルで置くため、`link` は先に `stash_omarchy_nvim` でそれを `nvim-omarchy` (config/data/state/cache) へ退避し、dotfiles の nvim 設定を優先させる。退避した設定は `nvim-omarchy` コマンド (`NVIM_APPNAME`) で開ける。同様に Omarchy が置いた mise の config.toml は `conf.d/omarchy.toml` へ (claude 等を残して併用)、herdr の config.toml は `config.toml.omarchy` へ退避する (対象は common.sh の `for_each_omarchy_file`)。`unlink` は自動で戻さず、戻すコマンドを案内するだけ。
ランタイムと開発ツールは mise で統一管理。

# scripts の構成
よく使う操作は、ルートの `Makefile` から実行する (引数なしの `make` で一覧を表示)。
lint の対象ファイルとコマンドは `Makefile` が持ち、CI も同じターゲットを使う。push の前に `make -j check` を通す。
`make` が呼ぶスクリプトは `scripts/dotfiles.sh` の 1 本だけ。サブコマンドで責務を分ける。
- `setup [--system-deps]`: OS パッケージを確認し、`link` で `$HOME` に配置してから、`mise install` でツールを入れる。初回用。
- `link [--dry-run]`: `$HOME` への配置 (symlink / 個人エントリポイント雛形 / rc 追記)。Omarchy の設定を退避してから `mise dot apply` を呼ぶ。冪等。
- `unlink [--dry-run]`: `link` の逆操作。

公開リポジトリに置けないファイル (社内固有の設定や skill) は別リポジトリに置き、overlay として配置する。
`$HOME` に何を置くかは `userhome/.config/mise/conf.d/dotfiles.toml` の宣言が持つ (mise の dotfile group。mise 2026.12.7 以降が必須)。
この宣言をリポジトリ直下の `mise.toml` に移さない。別のディレクトリで `mise dot apply` を実行したときに、`userhome/` の symlink が全部外れる。
overlay は、自分の `userhome/.config/mise/conf.d/overlay.toml` で `overlay` という名前の group を宣言し、ホストごとにそのファイルを `~/.config/mise/conf.d/overlay.toml` へ symlink して登録する。`link` の後に行う処理は同じファイルの `[bootstrap.hooks]` の `post-dotfiles` に書く。
実ファイルや overlay と同じパスでぶつかると `link` は何も張らずに止まる。上書きは読み込み口に別ファイルを置いて行う: fish の `overlay.d/*.fish`、git の `~/.gitconfig.overlay`、nvim の `lua/overlay/init.lua` と `lua/overlay/plugins/`、Claude Code の `~/.claude/rules/*.md`。

テストは `make test` (`tests/scripts/run.sh`。OS 判定、Omarchy の nvim 退避、配置と overlay。一時 HOME と偽の os-release で動き、実環境には触れない。`MISE_BIN` で使う mise を指定できる)。CI でも実行する。
`windows/herdr-app/update.cmd` のテストは `tests/windows/run.ps1`。Windows が要るので、手元に無ければ CI の結果で確かめる。

実体は `scripts/lib/{setup,link,unlink}.sh` に分かれ、`dotfiles.sh` が全部 source して `cmd_*` を呼ぶ。
`link` と `unlink` が共有する定義 (Omarchy の退避先・個人エントリポイントの一覧・掃除対象ディレクトリ) は、ずれると逆操作が成立しなくなるため必ず `scripts/lib/common.sh` に置き、両者から呼ぶこと。ロガーは `scripts/lib/log.sh`。

# 独立リポジトリのツール
`mrreview` と `agentlog` / `gwq-gc` / `claude-profile` / `dap-probe` は GitHub の `piplupflipper/<名前>` (nvim プラグインは `mrreview.nvim`) が正で、このリポジトリにコードを置かない。特定のリポジトリや職場に固有の都合は独立先に入れず、overlay の設定で吸収する (mrreview の `order` と `scopes` は overlay の `lua/overlay/plugins/` の spec が opts として足す)。
CLI は mise がタグ固定で入れ (`userhome/.config/mise/config.toml` の `http:`)、`postinstall` で `~/.local/bin` に symlink を張る。agentlog は Claude Code と Codex の hook が `~/.local/bin/agentlog` の絶対パスで呼ぶので、このパスを変えない。プラグインは lazy.nvim が `lazy-lock.json` のコミットで入れる。
keifu-wt は `piplupflipper/keifu` (trasta298/keifu の fork) の `keifu-wt` ブランチを、mise が commit 固定で cargo から入れる。

# 想定する用途
WSL 上の Windows Terminal から接続する Linux サーバと、ローカル開発機の macOS、Omarchy のデスクトップ機。
主に Claude Code 検証と tmux 作業に使う。
fish のプロンプトは 1 つの設定で全環境に使い、環境の区別はプロンプト先頭のホスト名の札で行う。札の色はホスト名のハッシュから決まるので、ホストごとの設定は要らない (`userhome/.config/fish/config.common.fish` のプロンプト節)。

# 公開リポジトリとしての注意
このリポジトリは GitHub の public リポジトリで、ブランチは main だけを使う。
職場の情報 (組織名、社内のホスト名や IP、社内リポジトリの URL や Issue 番号、社内プロダクトの名前) は、コメントや例も含めて書かない。それらは overlay のリポジトリに置く。
overlay が配る pre-push hook (`core.hooksPath`) が push の前に検査するので、`--no-verify` で飛ばさない。

ホストごとの上書きは次の読み込み口で行う:
- fish: `userhome/.config/fish/overlay.d/*.fish` (config.common.fish 末尾で source、共通設定の上書きが可能)
- tmux: `userhome/.tmux.local.conf` (.tmux.conf 末尾で source-file -q、テーマ色等の上書きが可能)
- setup: `scripts/setup.local.sh` (`link` 実行の直前に source 実行)
- link: `scripts/link.local.sh` (完了直前に source 実行、$DRY_RUN/run() 等のヘルパー利用可)

# 改修フロー
個人の dotfiles なので、Issue → gwq → PR のあとのユーザーのレビューを待たず、エージェントが反映まで進める。
ブランチ名は自由 (`[verb]/[issue番号]-...` 形式は不要)。PR の説明欄には対応する Issue ごとに `Closes #<issue番号>` を入れる。
Issue と PR は `gh` で作り、Assignee はユーザー本人 (`@me`) にする。

PR を作ったら続けて次を行う。
1. `gh pr checks <PR番号> --watch` で lint の成功を待ち、`gh pr merge <PR番号> --merge --delete-branch` でマージし、`gh pr view <PR番号> --json state` が `MERGED` であることを確かめる。
2. メイン作業ツリー (`$HOME` の symlink 先) で `git pull` する。未コミットの変更があることがあるので `git pull --rebase --autostash` を使う。
3. 新規ファイルを追加した場合は `make link` を実行する。

# neovim
dotfiles 固有のキーバインドやコマンドを追加・変更したら、nvim 上のヘルプ `:DotfilesHelp` の一覧 (`userhome/.config/nvim/lua/core/help.lua`) も必ず更新すること。
キーマップは keymaps.lua / lsp.lua / plugins/*.lua に分散しているので、ヘルプとずれないよう注意。
Python LSP (pyright/ty) の uv プロジェクト時のアタッチ・venv 解決フローは `userhome/.config/nvim/lua/plugins/lspconfig.lua` 冒頭コメントに記載。
