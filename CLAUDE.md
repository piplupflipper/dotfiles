dotfiles管理用のリポジトリ
シンボリックリンクを張っているので、このリポジトリ以下のファイルを更新すると即座に反映される

# 対応環境
Linux (Ubuntu / Omarchy) と macOS に対応。Linux はこの 2 つ以外 (素の Arch や Debian 等) を想定せず、`detect_os` で止める。
パッケージマネージャは Ubuntu=apt、Omarchy=pacman、macOS=Homebrew を前提とする (`$OS_KIND` は `ubuntu | omarchy | mac`)。既定では `dotfiles.sh setup` の `ensure_preinstalled_*` が存在確認のみ行う (sudo なし)。`--system-deps` を付けた時だけ `install_system_deps_*` が不足パッケージを実インストールする (Linux は sudo、mac は brew)。docker (daemon/グループ設定が環境依存) と mac の C toolchain (Xcode CLT は GUI が要る) は `--system-deps` でも対象外で warn hint のまま。Linux の build-essential / base-devel は対象に含む (mise の cargo ビルドに必須)。

Omarchy は `~/.config/nvim` に LazyVim の設定を実ファイルで置くため、`link` は先に `stash_omarchy_nvim` でそれを `nvim-omarchy` (config/data/state/cache) へ退避し、dotfiles の nvim 設定を優先させる。退避した設定は `nvim-omarchy` コマンド (`NVIM_APPNAME`) で開ける。同様に Omarchy が置いた mise の config.toml は `conf.d/omarchy.toml` へ (claude 等を残して併用)、herdr の config.toml は `config.toml.omarchy` へ退避する (対象は common.sh の `for_each_omarchy_file`)。`unlink` は自動で戻さず、戻すコマンドを案内するだけ。
ランタイムと開発ツールは mise で統一管理。

# scripts の構成
エントリポイントは `scripts/dotfiles.sh` の 1 本だけ。サブコマンドで責務を分ける。
- `setup [--system-deps] [--lite]`: マシン側の準備 (OS パッケージ確認 → mise ツール → DAP adapter) をしてから `link` を呼ぶ。初回用。`--lite` は Raspberry Pi (Ubuntu arm64) 等の非力なホスト向けで、`scripts/lib/mise-lite.toml` を `~/.config/mise/conf.d/lite.toml` へ symlink して mise の `disable_tools` でツールを絞る (config.toml は単一の源泉のまま)。コアランタイムの先行導入は node/python だけにし (名指しの `mise install` は disable を無視して入るため)、DAP adapter と keifu-wt は飛ばす。symlink の定義は common.sh (`MISE_LITE_SRC` / `mise_lite_dest`) に置き、`unlink` が外す。
- `link [--dry-run]`: `$HOME` への配置 (symlink / 個人エントリポイント雛形 / rc 追記)。冪等。
- `unlink [--dry-run]`: `link` の逆操作。

公開リポジトリに置けないファイル (社内固有の設定や skill) は別リポジトリに置き、overlay として配置する。
ホストごとの `~/.config/endotfiles/overlays` に 1 行 1 リポジトリでパスを書くと、`link` がその `userhome/` もこのリポジトリと同じ規則で symlink し、`unlink` が外す。
overlay の `overlay/{setup,link,unlink}.sh` があれば各コマンドの最後に source する (`$REPO_ROOT` と `$OVERLAY_ROOT` が使える)。
このリポジトリと overlay が同じパスを持つと `link` は何も張らずに止まる。上書きは読み込み口に別ファイルを置いて行う: fish の `overlay.d/*.fish`、git の `~/.gitconfig.overlay`、nvim の `lua/overlay/init.lua` と `lua/overlay/plugins/`、Claude Code の `~/.claude/rules/*.md`。
定義は common.sh の overlay 節。

テストは `bash tests/scripts/run.sh` (OS 判定と Omarchy の nvim 退避。一時 HOME と偽の os-release で動き、実環境には触れない)。CI でも実行する。
`windows/herdr-app/update.cmd` のテストは `tests/windows/run.ps1`。Windows が要るので、手元に無ければ CI の結果で確かめる。

実体は `scripts/lib/{setup,link,unlink}.sh` に分かれ、`dotfiles.sh` が全部 source して `cmd_*` を呼ぶ。
`link` と `unlink` が共有する定義 (エントリポイントの雛形内容・rc のマーカー・掃除対象ディレクトリ) は、ずれると逆操作が成立しなくなるため必ず `scripts/lib/common.sh` に置き、両者から呼ぶこと。ロガーは `scripts/lib/log.sh`。

# 独立リポジトリのツール
`mrreview` と `agentlog` / `gwq-gc` / `claude-profile` / `dap-probe` は GitHub の `piplupflipper/<名前>` (nvim プラグインは `mrreview.nvim`) が正で、このリポジトリにコードを置かない。特定のリポジトリや職場に固有の都合は独立先に入れず、overlay の設定で吸収する (mrreview の `order` と `scopes` は overlay の `lua/overlay/plugins/` の spec が opts として足す)。
CLI は `setup` がタグ固定で `~/.local/bin` へ入れる (`scripts/lib/setup.sh` の `STANDALONE_TOOLS`)。プラグインは lazy.nvim が `lazy-lock.json` のコミットで入れる。
keifu-wt は `piplupflipper/keifu` (trasta298/keifu の fork) の `keifu-wt` ブランチを `setup` が cargo で入れる。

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
3. 新規ファイルを追加した場合は `scripts/dotfiles.sh link` を実行する。

# neovim
dotfiles 固有のキーバインドやコマンドを追加・変更したら、nvim 上のヘルプ `:DotfilesHelp` の一覧 (`userhome/.config/nvim/lua/core/help.lua`) も必ず更新すること。
キーマップは keymaps.lua / lsp.lua / plugins/*.lua に分散しているので、ヘルプとずれないよう注意。
Python LSP (pyright/ty) の uv プロジェクト時のアタッチ・venv 解決フローは `userhome/.config/nvim/lua/plugins/lspconfig.lua` 冒頭コメントに記載。
