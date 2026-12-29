# dotfiles 🏠

piplupflipper の dotfiles だよ。Linux (Ubuntu / Omarchy) と macOS に対応 🐧🍎
ツールは全部 mise で統一管理。symlink 方式だから、リポジトリを編集すれば即反映 ⚡

## 🚀 インストール

### 🆕 まっさらなマシン (clone 前) — ワンライナー

リポジトリすら無いところから一発で入れるならこれ 👇 (bash/zsh で実行してね。fish は非対応)

前提: `git` と `curl` が入っていること 🔑
(`--system-deps` で apt / pacman パッケージも入れるので、途中で **sudo パスワードを聞かれます** 🔑)

```sh
# mise が無ければ sudo-free インストーラで導入 (~/.local/bin/mise に入る)
command -v mise >/dev/null 2>&1 || curl -fsSL https://mise.run | sh
# mise.run 直後は現在シェルに PATH が乗らないので通す
export PATH="$HOME/.local/bin:$PATH"
# clone → setup (apt / pacman 依存 → symlink → mise ツールまで一気に)
git clone https://github.com/piplupflipper/dotfiles.git \
  ~/ghq/github.com/piplupflipper/dotfiles \
  && bash ~/ghq/github.com/piplupflipper/dotfiles/scripts/dotfiles.sh setup --system-deps
```

(まっさらなマシンには `make` が無いことがあるので、ここだけスクリプトを直接呼ぶよ)

`--system-deps` を外すと apt / pacman 実インストールはせず、不足ツールは warn するだけ (sudo なし) 🙅
`--system-deps` でも **docker.io だけは対象外** (daemon/グループ設定が環境依存なので warn hint のまま。必要なら `sudo apt-get install -y docker.io && sudo usermod -aG docker $USER` を手動で) 🐳
build-essential / base-devel (C toolchain) は `--system-deps` で入ります (mise の cargo ビルドに必須) 🔧

### 🐧 Omarchy の場合

Omarchy は `~/.config/nvim` に LazyVim の設定を置いているので、`link` がそれを別プロファイルへ退避してから dotfiles の nvim 設定を配置するよ 🔀

- 退避先: `~/.config/nvim-omarchy` (data / state / cache も `nvim-omarchy` に分ける。プラグインが混ざらないように)
- Omarchy の設定で開きたいときは `nvim-omarchy` コマンド (`NVIM_APPNAME=nvim-omarchy nvim` と同じ)
- Omarchy が置いた mise / herdr の設定も脇へ退ける 📦
  - `~/.config/mise/config.toml` → `~/.config/mise/conf.d/omarchy.toml` (mise が併せて読むので、Omarchy が入れた claude / codex 等はそのまま使える。重複したツールは dotfiles 側の版が勝つ)
  - `~/.config/herdr/config.toml` → `~/.config/herdr/config.toml.omarchy`
- 退避先が既にあるときは何も動かさない。`unlink` も自動では戻さず、戻すコマンドを表示するだけ
- `.bashrc` は Omarchy の記述の後ろに mise の endotfiles ブロックが追記される

2 回目以降 (既に clone 済み) は下の `make setup` だけで OK 🔁

### 📦 既にリポジトリがある場合

リポジトリの中で `make` を叩けば OK。引数なしなら全部の一覧が出るよ 🎛️

| コマンド | なに | いつ |
|---|---|---|
| `make setup` | OS パッケージ確認 → 配置 → mise ツール導入まで一気に実行 (sudo なし) | 新しいマシンの初回 💪 |
| `make setup-system` | `setup` に加えて、不足する OS パッケージも入れる | 初回で OS パッケージも足りないとき 🔑 |
| `make link` | `$HOME` に symlink / 個人エントリポイント / rc 追記を配置 (何回叩いても OK) | ファイルを追加したとき 🔁 |
| `make pull` | 最新を取り込んで `link` し直す | ほかのマシンの変更を取り込むとき 📥 |
| `make unlink` | `link` が配置したものを外す | やめたくなったとき 🧹 |
| `make status` | 配置・OS パッケージ・ツールの不足を表示 | ズレてないか見たいとき 👀 |
| `make tools` / `make outdated` | ツールを入れる / 新しい版があるか見る | `config.toml` を書き換えたとき 🔧 |
| `make check` | lint とテスト (`make -j check` で並列) | push する前 ✅ |

`make link-dry-run` と `make unlink-dry-run` は、何が変わるかだけを見せてくれる (慎重派向け 👀)

既存の実ファイルは**絶対に上書きしない**ので安心してね 🛡️
(ぶつかったら何も張らずに止まって、ぶつかったパスを教えてくれる。退避してから再実行すれば OK)

`make` が呼ぶ `scripts/dotfiles.sh` の実体は、`scripts/lib/` にサブコマンドごとに分かれている (`setup.sh` / `link.sh` / `unlink.sh`)。
`$HOME` に何を置くかは `userhome/.config/mise/conf.d/dotfiles.toml` に書いてあって、`link` は [mise の dotfiles 機能](https://mise.jdx.dev/dotfiles.html) でそれを適用する 🔗
**mise 2026.12.7 以降**が必要だよ。古いと上げ方を表示して止まる ⬆️

### 🧩 公開できない設定を足す (overlay)

職場向けの設定や skill みたいに公開リポジトリに置けないファイルは、別のリポジトリに同じ `userhome/` の形で置いて overlay として重ねられるよ 🥞
overlay 側の `userhome/.config/mise/conf.d/overlay.toml` で、`overlay` という名前の group を宣言してね。

```toml
[dotfile_groups.overlay]
root = "~/path/to/my-overlay/userhome"
```

ホストでは、そのファイルを 1 本だけ symlink してから `link` する。`unlink` は overlay の分も外すよ。

```sh
mkdir -p ~/.config/mise/conf.d
ln -s ~/path/to/my-overlay/userhome/.config/mise/conf.d/overlay.toml ~/.config/mise/conf.d/overlay.toml
make link
```

- このリポジトリと同じパスのファイルを overlay が持つと、`link` は何も張らずに止まる 🛑
- 設定を上書きしたいときは読み込み口に別ファイルを置く: fish の `~/.config/fish/overlay.d/*.fish`、git の `~/.gitconfig.overlay`、nvim の `lua/overlay/init.lua` と `lua/overlay/plugins/`、Claude Code の `~/.claude/rules/*.md`
- `link` の後に実行したい処理は、`overlay.toml` の `[bootstrap.hooks]` に `post-dotfiles` で書く
- 以前の `~/.config/endotfiles/overlays` に登録したホストでは、`link` がこの symlink を自動で張る

## 🎓 チュートリアル

まずはこれ! 対話形式で全体をひとまわりできるよ 🚶

```sh
dotfiles-tour
```

依存の入れ方から fish の abbr、tmux、nvim、GitLab MR レビュー、Claude 並行開発まで全 10 章 📚
全文を検索したいときは `dotfiles-tour --print | less -R` でどうぞ 🔎

## 📚 ドキュメント

| なに | どこ |
|---|---|
| fish の abbr と便利関数 ⚡ | [docs/fish.md](docs/fish.md) |
| tmux と herdr のキー 🪟🤖 | [docs/tmux-herdr.md](docs/tmux-herdr.md) |
| Neovim (ヘルプ・LSP・MR レビュー・DAP) ⌨️ | [docs/neovim.md](docs/neovim.md) |
| AI エージェントのセッション計測 (agentlog) 📈 | [piplupflipper/agentlog](https://github.com/piplupflipper/agentlog) |
| commit グラフと worktree 移動 (keifu-wt) 🧬 | [docs/keifu-wt.md](docs/keifu-wt.md) |

nvim の中では `:DotfilesHelp` / `:DotfilesStatus`、シェルでは `abbr` と `dotfiles-tour` がいつでも手元のヘルプ 📖
