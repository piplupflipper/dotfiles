# fish ⚡ — abbr と便利関数

fish はログインシェルにはしない。PATH などは bash 側で用意し、bash から fish を起動する方針だよ 🐟
`dotfiles.sh link` が `~/.bashrc` と `~/.zshrc` の末尾にブロックを足し、対話シェルを `exec fish` で置き換える (`~/.bashrc.exec-fish`)。`exit` 1 回でログアウトできるよ 👋

- fish から `bash` と打ったときと、`bash -ic '...'` のときは bash のまま
- ホスト固有の設定は、このブロックより上に書く (下の行は読まれない) ⚠️
- 手書きの `fish` の行があると `link` が warn を出すので、その行を消す (残すと `exit` が 2 回要る)
- fish が壊れて入れなくなったら `ssh -t <host> bash --norc` 🛟

## 🧱 二段構造

- 個人ファイル `~/.config/fish/config.fish` (実体・dotfiles 管理外) が、共通ファイル `config.common.fish` (symlink) を source する
- 未作成なら `dotfiles.sh link` が 1 行の雛形を作ってくれる 📝
- ホスト固有の設定は個人ファイル側へ。共通設定を上書きしたいときは `~/.config/fish/overlay.d/*.fish` に置くと、共通設定の**後**に読み込まれる 🎨

## ⌨️ abbr (見えるエイリアス)

入力して Space / Enter で展開されるので、実行されるコマンドがいつも見える 👀
全一覧は `abbr` (fish 組み込み)。絞るなら `abbr | grep 'git '` 🔎

### 基本

| abbr | 展開 |
|---|---|
| `vi` / `view` | `nvim` / `nvim -R` |
| `ll` / `tree` | `ls -lah` / `eza --tree --git-ignore -a` |
| `cd` / `po` / `cdrr` | `pushd` / `popd` / リポジトリルートへ pushd |
| `f` | `fzf --exit-0 \| xargs -r` |
| `gg` | `ghq get -p` |
| `fr` / `fw` / `fn` | fzf でリポジトリ / worktree (`~/worktrees`) / ファイルへ 🚀 |
| `fw [クエリ]` | (関数) 候補はパスとブランチ名の 2 列。`fw feature/2105-...` のようにブランチ名をそのまま渡せる 🌿 |
| `kf` | 今のリポジトリを `keifu-wt` で開く ([docs/keifu-wt.md](keifu-wt.md)) 🧬 |
| `ta` | `tmux new-session -A -s main` (main セッションへ attach / 作成) |

### git (`g` のあとに 2〜3 文字) 🌿

| abbr | 展開 |
|---|---|
| `s` / `ss` | `status` / `status -s` |
| `a` / `aa` | `add` / `add -A` |
| `cm` / `cma` / `cane` | `commit` / `commit --amend` / `commit --amend --no-edit` |
| `co` / `sw` / `swc` | `checkout` / `switch` / `switch -c` |
| `df` / `dc` | `diff` / `diff --cached` |
| `lo` / `lol` | `log --oneline` / `+ --graph --all` |
| `rb` / `rbi` / `rba` / `rbc` | `rebase` / `-i` / `--abort` / `--continue` |
| `sta` / `stp` / `stl` | `stash` / `stash pop` / `stash list` |
| `wt` / `wta` / `wtl` / `wtr` | `worktree` / `add` / `list` / `remove` |
| `ps` / `pf` | `push` / `push --force-with-lease` 🛡️ |

`push --force` と `reset --hard` の abbr は事故防止のため無いよ 🙅

### docker (`d` から) 🐳 / gh・glab

- docker: `i`=image `il`=image ls `c`=container `cl`=container ls -a `r`=run -it `l`/`lf`=logs / -f `sp`=system prune
- gh: `prc` / `prv` / `prl` / `prm` / `prch` / `prd` (PR)、`isc` / `isv` / `isl` (issue)
- glab (`gl`): `mrc` / `mrv` / `mrl` / `mrm` / `mrch` (MR)、`isc` / `isv` / `isl` (issue)

## 🧰 便利関数

| 関数 | なに |
|---|---|
| `gcp b` / `h` / `r` | ブランチ名 / 短縮 SHA / origin URL をクリップボードへ 📋 |
| `cpd` | 今いるディレクトリのパスをコピー |
| `greprep A B` | プロジェクト横断の一括置換 (内容 + ファイル名、確認付き) |

## 🖥️ プロンプト

```
  devbox  ~/proj/dirty (main*)                       2026-10-05 21:35:01
❯
```

1 行目の先頭はホスト名の札で、背景色はホスト名のハッシュから決まる。
同じ設定を全ホストに入れても、ホストごとに違う色になる 🎨
札の先頭は OS アイコン (Linux はペンギン、macOS はリンゴ)、右端は矢羽根で、どちらも Nerd Font (HackGen Console NF など) の記号。

| 色 | 意味 |
|---|---|
| ブランチ名が緑 | 変更なし |
| ブランチ名が赤 + `*` | 未ステージの変更か、未追跡ファイルがある |
| ブランチ名がオレンジ + `+` | ステージ済みの変更だけがある (commit 待ち) |
| `↑n` / `↓n` | push 待ち / pull 待ちのコミット数 |
| `❯` が赤 | 直前のコマンドが失敗した |

札の色相は 175 / 205 / 235 / 265 / 295 / 325 (シアンから青、紫、マゼンタまで) の 6 候補から選ぶ。
候補どうしは 30 度離してあるので、別の候補になったホストは目で見分けられる。
git の状態色の赤、オレンジ、緑とは被らない。

候補は 6 つしかないので、ホストによっては同じ色になる。
そのときは、そのホストの `overlay.d/*.fish` で色相を直接指定する。

```fish
set -g dotfiles_prompt_hue 295
```

`set -g dotfiles_prompt_host <name>` で、ホスト名の代わりに使う名前を差し替えられる (表示と色が両方変わる)。

## 🔄 こまかいこと

- コマンド履歴は多端末で共有される (`fish_postexec` で history merge)
- プロンプト 1 行目の右端に時刻を自前描画 (`fish_right_prompt` は無効)。プロンプトの読み方は上の「プロンプト」
- tmux ウィンドウ名の機械リネームは無効化中。手動 `tmux rename-window` (prefix `,`) で管理
