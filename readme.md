# endotfiles 🏠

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
# clone → setup (apt / pacman 依存 → mise ツール → symlink まで一気に)
git clone https://github.com/piplupflipper/endotfiles.git \
  ~/ghq/github.com/piplupflipper/endotfiles \
  && bash ~/ghq/github.com/piplupflipper/endotfiles/scripts/dotfiles.sh setup --system-deps
```

ラズパイみたいな非力なマシンには `--lite` を足してね 🍓
mise のツールを `scripts/lib/mise-lite.toml` の `disable_tools` で絞って (LSP / DAP / rust / go / bun などを外す。node / python / neovim / herdr は残る)、DAP adapter と keifu-wt は飛ばすよ。
絞り方は `~/.config/mise/conf.d/lite.toml` への symlink で持つので、`unlink` で外れる 🔗

```sh
command -v mise >/dev/null 2>&1 || curl -fsSL https://mise.run | sh
export PATH="$HOME/.local/bin:$PATH"
git clone https://github.com/piplupflipper/endotfiles.git \
  ~/ghq/github.com/piplupflipper/endotfiles \
  && bash ~/ghq/github.com/piplupflipper/endotfiles/scripts/dotfiles.sh setup --system-deps --lite
```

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
- `.bashrc` は Omarchy の記述の後ろに endotfiles ブロックが追記される

2 回目以降 (既に clone 済み) は下の `bash scripts/dotfiles.sh setup` だけで OK 🔁

### 📦 既にリポジトリがある場合

叩くスクリプトは `scripts/dotfiles.sh` ひとつ。サブコマンドで使い分けるよ 🎛️

| サブコマンド | なに | いつ |
|---|---|---|
| `setup [--system-deps] [--lite]` | マシン側の準備 (OS パッケージ確認 → mise ツール → DAP adapter) のあと `link` まで実行。`--lite` は mise のツールを絞って DAP adapter と keifu-wt を飛ばす軽量版 | 新しいマシンの初回 💪 (`--lite` はラズパイ 🍓) |
| `link [--dry-run]` | `$HOME` に symlink / 個人エントリポイント / rc 追記を配置 (冪等) | ファイルを追加したとき 🔁 |
| `unlink [--dry-run]` | `link` が配置したものを撤去 | やめたくなったとき 🧹 |

```sh
bash scripts/dotfiles.sh setup           # 全部入り: ツール導入 → symlink まで一気に 💪
bash scripts/dotfiles.sh link            # symlink だけ張り直し。何回叩いても OK 🔁
bash scripts/dotfiles.sh link --dry-run  # 何が起きるか見るだけ (慎重派向け 👀)
bash scripts/dotfiles.sh unlink          # symlink と .bashrc 追記を全部巻き戻す 🧹
bash scripts/dotfiles.sh --help          # 使い方 📖
```

既存の実ファイルは**絶対に上書きしない**ので安心してね 🛡️
(ぶつかったら skip して教えてくれる。退避してから再実行すれば OK)

実体は `scripts/lib/` にサブコマンドごとに分かれている (`setup.sh` / `link.sh` / `unlink.sh`)。
`link` と `unlink` が共有する定義 (エントリポイントの雛形・rc のマーカー・掃除対象) は
ずれると逆操作が成立しなくなるので `scripts/lib/common.sh` に集約してある 🔗

### 🧩 公開できない設定を足す (overlay)

職場向けの設定や skill みたいに公開リポジトリに置けないファイルは、別のリポジトリに同じ `userhome/` の形で置いて overlay として重ねられるよ 🥞
`~/.config/endotfiles/overlays` に 1 行 1 リポジトリでパスを書くと、`link` がその `userhome/` も symlink して、`unlink` が外す。

```sh
mkdir -p ~/.config/endotfiles
echo '~/path/to/my-overlay' >> ~/.config/endotfiles/overlays
bash scripts/dotfiles.sh link
```

- このリポジトリと同じパスのファイルを overlay が持つと、`link` は何も張らずに止まる 🛑
- 設定を上書きしたいときは読み込み口に別ファイルを置く: fish の `~/.config/fish/overlay.d/*.fish`、git の `~/.gitconfig.overlay`、nvim の `lua/overlay/init.lua` と `lua/overlay/plugins/`、Claude Code の `~/.claude/rules/*.md`
- overlay の `overlay/{setup,link,unlink}.sh` があれば、各コマンドの最後に実行される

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
