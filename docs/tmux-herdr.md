# tmux 🪟 / herdr 🤖

どちらも prefix は `C-b`。herdr のキーは tmux に揃えてあるので、覚えるのは 1 セットで OK 👍

## tmux

設定は `~/.tmux.conf` (symlink)。ホスト固有の上書きは `~/.tmux.local.conf` に書けば末尾で読み込まれる 🎨

### キー

| キー | なに |
|---|---|
| `prefix %` / `prefix "` | 左右 / 上下に分割 (今のディレクトリを引き継ぐ) |
| `Alt-h/j/k/l` | ペイン移動。中が nvim ならそのウィンドウ移動になる (透過) ✨ |
| `Alt-H` / `Alt-L` | ウィンドウ 前 / 次 |
| `prefix < ` / `prefix >` | ウィンドウの並び順を入替 |
| `prefix !` / `prefix J` | ペインを新ウィンドウへ分離 / 既存ウィンドウへ統合 (join-pane) |
| `prefix C-p` / `prefix P` | ペイン履歴を nvim で開く (popup / 新ウィンドウ) 🔍 |
| `prefix g` | 今のディレクトリのリポジトリを `keifu-wt` で新ウィンドウに開く ([docs/keifu-wt.md](keifu-wt.md)) 🧬 |
| `prefix r` | `~/.tmux.conf` をリロード |
| `prefix ,` | ウィンドウ名を変更 (自動リネームは無効化中) |

コピーモードは vi キー (`v` で選択開始)。標準のコピーモードは text-object が効かないので、履歴は `prefix C-p` で nvim に流すのが本命 💪

### こまかいこと

- ヤンクは OSC52 でホスト側クリップボードへ届く (ssh 越しでも) 📋
- `update-environment` に PATH を**追記**している (置換すると SSH agent forwarding が壊れる)
- `history-limit` は 50000 行

## herdr

AI コーディングエージェント向けのターミナルワークスペース ([ogulcancelik/herdr](https://github.com/ogulcancelik/herdr))。
設定は `~/.config/herdr/config.toml` (symlink)、pane のシェルは `herdr-shell` (bash → fish) 🐟

### tmux との対応

| 操作 | tmux | herdr |
|---|---|---|
| ペイン移動 (vim 透過) | `Alt-h/j/k/l` | 同じ (`herdr-pane-nav` が振り分け) |
| ペイン位置の入替 | - | `prefix Shift-h/j/k/l` |
| タブ (ウィンドウ) 前 / 次 | `Alt-H` / `Alt-L` | 同じ |
| workspace 前 / 次 | - | `Alt-K` / `Alt-J` |
| エージェント 前 / 次 | - | `Alt-[` / `Alt-]` (`Ctrl-Alt-[` / `]` も) |
| 分割 左右 / 上下 | `prefix %` / `"` | 同じ |
| タブ名変更 | `prefix ,` | 同じ |
| 履歴を nvim で | `prefix C-p` | 同じ (edit_scrollback) |
| リロード | `prefix r` | 同じ (resize は `prefix R` へ退避) |
| タブの並び替え | `prefix <` / `>` | 未対応 (0.7.3 時点。CLI/API から不可) |

### 知っておくこと

- 設定変更は再アタッチでは反映されない。`herdr server reload-config` か server 再起動 🔁
- Windows Terminal で `Alt-[` / `Alt-]` が効かないときは CSI-u 変換が要る。手順は `userhome/.config/herdr/README.md` (2026-08-12 調査)
- Windows Terminal → WSL → SSH 経由で重い問題は、upstream の未解決バグ ([#930](https://github.com/ogulcancelik/herdr/issues/930)) とみて経過観察中 (2026-07-04 時点)
- herdr のデスクトップ版 (herdr-app、Windows) は別の設定ファイルを読む。同じキーにそろえた `keys.json` と反映手順は `windows/herdr-app/README.md` 🖥️
- 補助スクリプト: `herdr-pane-nav` / `herdr-pane-move-workspace` / `herdr-tab-move-workspace` (`~/.local/bin`)
