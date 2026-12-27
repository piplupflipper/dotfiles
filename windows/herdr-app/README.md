# herdr-app (herdr のデスクトップ版) の設定

herdr-app は Windows で動く herdr のデスクトップアプリで、TUI 版の herdr とは別の設定ファイルを読む。
内容を確かめたのは herdr-app 0.1.18 である。
`mods/prefix/` は 2026-12-05 に Windows の herdr-app で動かした ([prefix の表示](#prefix-ctrlb-の表示))。

このディレクトリで管理するファイルは次のとおりである。

| ファイル | 決めること |
| --- | --- |
| `keys.json` | キーバインド。TUI 版の `userhome/.config/herdr/config.toml` のキーを herdr-app のコマンドに置き換えたもの |
| `settings.json` | フォント、フォントサイズ、ズーム、音 |
| `layouts/translucent.json` | ウィンドウを半透明にしたレイアウト。同梱の `main` を複製して透過の設定と vi-imitation の mod の帯を足したもの |
| `mods/prefix/` | prefix (`ctrl+b`) を押したことを画面に出し、次の 1 打鍵でコマンドを実行する mod。[prefix の表示](#prefix-ctrlb-の表示) |
| `mods/copy-mode/` | ターミナルの画面と履歴を `$EDITOR` で開く mod (herdr-app の JavaScript 拡張)。[コピーモードの代わり](#コピーモードの代わり-ctrl-b-) |
| `update.cmd` | 上のファイルと vi-imitation の mod を Windows へ反映するバッチファイル。[Windows 側への反映](#windows-側への反映) |

設定フォルダにある他のファイルは管理しない。
`view.json`、`shared.json`、`window.json`、`seen.json`、`installed.json`、`data/` は herdr-app が書く状態ファイルである。
`layouts/` (`translucent.json` を除く)、`mods/` (`vi-imitation/` を除く)、`icons/`、`frame/` は herdr-app に同梱のもので、herdr-app が書き直す。
`mods/vi-imitation/` は vi-imitation の配布物から写す ([vi-imitation の mod](#vi-imitation-の-mod))。
`layouts/.state/` はレイアウト上のクリック (幅の変更や表示の切り替え) を herdr-app が記録するところで、編集しない。
`layouts/` と `mods/` の中身がすべて同梱品であることは、`installed.json` に載っていることで確かめた (2026-11-26)。
`themes/` の 2 つのファイルも、herdr-app をインストールした時刻に置かれていたので同梱品とみている。
どのファイルを誰が書くかは、設定フォルダの `AGENTS.md` の「The files」節が定めている。
自分でレイアウトや mod を作ったときは、それもこのディレクトリに足す。

## Windows 側への反映

herdr-app が読むのは `%USERPROFILE%\.config\herdr-app\` の下のファイルである。
`link` の対象外なので、`update.cmd` で Linux サーバからコピーして反映する。
`update.cmd` は、このディレクトリの設定と、vi-imitation の配布物の mod ([vi-imitation の mod](#vi-imitation-の-mod)) をまとめて反映する。

初回だけ、Windows の PowerShell で `update.cmd` を取り出す。
`devbox` は Linux サーバの SSH の接続先の名前で、環境に合わせて置き換える。

```powershell
scp 'devbox:~/ghq/github.com/piplupflipper/dotfiles/windows/herdr-app/update.cmd' ([Environment]::GetFolderPath('Desktop'))
```

取り出した `update.cmd` をダブルクリックする。
初回は接続先の入力を求め、2 回目からは前回の接続先を使う。
接続先を変えるときは `update.cmd <接続先>` のように引数で渡す。

- 内容の違うファイルだけを置き換え、置き換えたファイルの名前を表示する。違いが無ければ「既に最新です」と表示する
- 更新したときは herdr-app の再起動を促す。再起動は自動ではしない
- Windows 側で直接編集した `keys.json` や `settings.json` も、内容が違えば置き換える。置き換える前のファイルは `%LOCALAPPDATA%\herdr-app-update\backup\<日時>\` に残す
- 反映するのは Linux サーバの作業ツリーと配布物の内容である。サーバ側の `git pull` はしない
- `update.cmd` 自身は更新しない。変えたときは取り出し直す

herdr-app は `keys.json` と `settings.json` の保存を検知して、再起動せずに読み直す。
不正な内容なら直前の設定のまま動き、理由を同じフォルダの `keys.error` か `settings.error` に書く。
`herdr-app status` の `errors` にも同じ内容が出る。

シンボリックリンクにせずコピーにしているのは、Windows のフォルダから WSL のファイルを指したときに herdr-app が保存を検知できるかを確かめていないためである。

herdr-app の既定の `keys.json` は、一度でも編集するとアップデートで新しい既定のキーが足されなくなる (設定フォルダの `AGENTS.md` の「Keys: `keys.json`」節)。
新しい既定のキーが要るときは、手で足す。

## 半透明のレイアウト (`layouts/translucent.json`)

Windows Terminal の背景のように、ウィンドウの裏の画面を透かすレイアウトである。
2026-11-26 に herdr-app 0.1.18 の同梱 `main` を `layout.clone` で複製し、ルートに次の 3 つを足した。

| キー | 値 | 意味 (設定フォルダの `AGENTS.md` による) |
| --- | --- | --- |
| `window_blur` | `true` | ウィンドウの裏をすりガラス越しに透かす。ルートにだけ書ける。alpha 付きの色の部分だけが透ける |
| `terminal_opacity` | `0.85` | 1 未満にすると、ターミナルの文字の裏にあるペイン枠の背景が透ける |
| `colors` | `canvas` / `chrome` / `background` を alpha 付きにする | 順にカードの裏、サイドバーとバー、ターミナルとカードの色 |

`AGENTS.md` は、`window_blur` を使うときは `background` と `canvas` を透明にし、`chrome` を半透明にするよう書いている。
色の RGB は、同梱の `terminals` レイアウトが `graphite` テーマで使う `background` (`#131619`) に寄せた。
透け具合は `colors` の alpha (末尾 2 桁) と `terminal_opacity` で変える。
`colors` は light と dark のどちらにも効くので、light テーマにすると暗い色が乗る。

同梱の `main` は読み取り専用で、直接編集すると次の起動で `main-edited` に退避されて元に戻る (`AGENTS.md` の「Layouts」節)。
そのため複製したファイルを管理している。
複製は herdr-app のアップデートで更新されない。
同梱の `main` が変わったときは、`herdr-app do layout.clone '{"name":"main","as":"translucent-new"}'` で複製し直し、上の 3 つを移す。

ルートの 3 つのほかに、`work` の列の末尾へ vi-imitation の mod の帯 (`id` が `vi-imitation` のブロック) を足した ([vi-imitation の mod](#vi-imitation-の-mod))。

ファイルを置いたあと、`herdr-app do layout.switch '{"name":"translucent"}'` か `ctrl-shift-l` で切り替える。
表示中のレイアウトの名前は `shared.json` に herdr-app が書くので、このリポジトリでは管理しない。

## vi-imitation の mod

[vi-imitation](https://github.com/piplupflipper/vi-imitation) は、herdr-app の中でペインを分割するとき (`:MrReview` の見比べなど)、herdr-app の mod `vi-imitation` に分割を依頼する。
mod は vi-imitation の配布物の `herdr-app-mod/` を正とし、このリポジトリには置かない。
vi-imitation を動かす Linux サーバの配布物から、Windows の `%USERPROFILE%\.config\herdr-app\mods\vi-imitation\` へ写す。

vi-imitation を入れ直したら、Windows で `update.cmd` を実行する ([Windows 側への反映](#windows-側への反映))。
手で写すときは、PowerShell で次を打つ。
`devbox` は Linux サーバの SSH の接続先の名前で、環境に合わせて置き換える。

```powershell
New-Item -ItemType Directory -Force "$HOME\.config\herdr-app\mods\vi-imitation"
scp 'devbox:~/.local/share/vi-imitation/current/herdr-app-mod/*' "$HOME\.config\herdr-app\mods\vi-imitation\"
herdr-app check "$HOME\.config\herdr-app\mods\vi-imitation"
```

写す先は `$HOME` で書く。
PowerShell は `scp.exe` のような外部のコマンドに渡す `~` を展開しない。
vi-imitation の `docs/usage.md` にある `~/.config/herdr-app/mods/vi-imitation/` をそのまま打つと、`local mkdir "~/.config/herdr-app/mods/vi-imitation/": No such file or directory` で失敗した (2026-12-07)。
`scp` は写す先のフォルダを作らないので、先に `New-Item` で作っておく。
`herdr-app check` が `check passed` を出したら、herdr-app を再起動する。
再起動せずに mod を読み直すかは確かめていない。

mod は画面の下の帯 (`vi-imitation: 待機中` の 1 行) の中で動き、帯の無いレイアウトでは動かない。
herdr-app は、mod を最初に表示していたレイアウトにしか自動で置かない (vi-imitation の `docs/usage.md` の「herdr app に mod を入れる」)。
そのため `layouts/translucent.json` に帯のブロックを書いてある。
2026-12-07 には、Windows に `mods\vi-imitation\` が無く、`translucent.json` にも帯が無かったので、vi-imitation がペインを分割できなかった。
mod を写し、帯を足して直った。
Omarchy の herdr-app も、`omarchy/.config/herdr-app/` の symlink で同じ `translucent.json` を読む。
Omarchy に mod `vi-imitation` を入れていないときに、herdr-app がこの帯のブロックをどう扱うかは確かめていない。

帯が出ないときは、`herdr-app status` の `errors` を見る。
レイアウトの JSON が壊れていると `layouts/translucent.json was not applied: ...` が出て、herdr-app はそのレイアウトを当てない (2026-12-07 に確認)。
mod が vi-imitation の依頼を受け取っているかは、Linux サーバの `~/.local/state/vi-imitation/herdr-app-server.log` で確かめる。
`"event":"probe"` の行に `"ok":true` が出ていれば受け取っている。
`no mod claimed the request in 10s` が出ていれば、mod が動いていない。

`update.cmd` を実行するまで、古い mod に気づく仕組みは無い。
vi-imitation の本体は mod の版を確かめず、mod の知らない操作を頼んだときにだけ誤りを出す (vi-imitation の `internal/mux/herdrapp.go` の `ErrHerdrAppModOutdated`)。
vi-imitation を入れ直したときに、`update.cmd` で写し直す。

## prefix (`ctrl+b`) の表示

`ctrl+b` を押すと、mod `prefix` (`mods/prefix/`) がウィンドウの上部に「PREFIX」と次に押せるキーの一覧を出す。
次の 1 打鍵で対応するコマンドを実行して閉じる。
Esc と対応の無いキーでは、何も実行せずに閉じる。

herdr-app には、prefix の入力中であることを表示する設定が無い。
2026-12-05 に Windows の設定フォルダの `AGENTS.md` を `chord`、`sequence`、`prefix`、`pending` で検索し、キー入力に関する記述が無いことを確かめた。
`keys.json` に 2 打鍵のキーをスペース区切りで書く方法 (`"ctrl-b c"`) では、`ctrl+b` を押した時点で何も表示されない。
そのため `keys.json` には `"ctrl-b": "mod.open:prefix"` だけを書き、2 打鍵目とコマンドの対応は `mods/prefix/bindings.js` に書いている。

`ctrl-b` のキーを足すときと変えるときは、`mods/prefix/bindings.js` を編集する。
`ctrl-b ?` のキー一覧 (`app.help`) は `keys.json` を読むので、`ctrl-b` の 2 打鍵目は載らない。

`ctrl+b` を prefix にしたので、端末の中のプログラム (nvim の上スクロール、シェルの 1 文字戻る) には `ctrl+b` が届かない。
`ctrl+b ctrl+b` を押すと、prefix を開く前にフォーカスのあったターミナルへ `ctrl+b` を送る (`terminal.send_key`)。
2 回目の `ctrl+b` は、mod の `on_key_down` と、`keys.json` の `mod:prefix` セクションの `"ctrl-b": "prefix.send"` の両方で受ける。
開いている mod に対して `mod.open` をもう一度実行すると閉じるので (`AGENTS.md` の「Commands」節)、`global` の `ctrl-b` が先に処理されると `ctrl+b` を送らずに閉じるためである。
どちらが先に処理されるかは確かめていない。

2 打鍵目は、打鍵が入力する文字 (`KeyEvent` の `key_char`) と、`keys.json` と同じ書き方のキー名 (`keystroke`) の両方で照合する。
記号と大文字のキーが配列によってどちらで届くかを確かめていないためである。
`"` には、JIS 配列の `shift-2` と US 配列の `shift-'` も当てている。

2026-12-05 に Windows の herdr-app で動かし、次の点を確かめた。

- `ctrl+b` を押すと表示が出る
- `ctrl+b` の直後に素早く押した 2 打鍵目が mod に届く。mod は開いた直後と 50 ms、200 ms、600 ms 後にフォーカスを取り直している
- `ctrl-b [` で mod `copy-mode` が開き、画面と履歴を読める
- IME がオンのときも 2 打鍵目が届く

`ctrl+b ctrl+b` で `ctrl+b` を送れるかは確かめていない。
`ctrl-b` のキーのうち、上に挙げていないものを 1 つずつ確かめた記録も無い。

## キーの対応

| 操作 | TUI 版 (config.toml) | herdr-app (`ctrl-b` は mods/prefix/bindings.js、他は keys.json) |
| --- | --- | --- |
| ペインのフォーカス移動 | `alt+hjkl` (nvim 内なら nvim の分割移動) | `alt-hjkl` と `ctrl-b hjkl` (`pane.go`) |
| ペインの入れ替え | `prefix+shift+hjkl` | `ctrl-b shift-hjkl` (`pane.swap`) |
| タブの前 / 次 | `alt+shift+h` / `l` | 同じ (`tab.prev` / `tab.next`)。`ctrl-b p` / `n` も同じ |
| workspace の前 / 次 | `alt+shift+k` / `j` | 同じ (`space.prev` / `space.next`) |
| エージェントの前 / 次 | `alt+[` / `alt+]` | 同じ (`agent.prev` / `agent.next`) |
| 左右 / 上下に分割 | `prefix+%` / `prefix+"` | `ctrl-b %` / `ctrl-b "` (`pane.split`) |
| タブ名の変更 | `prefix+,` | `ctrl-b ,` と `ctrl-b shift-t` (`tab.rename`) |
| タブの並び替え | 無し (TUI 版は CLI からも操作できない) | `ctrl-b <` / `ctrl-b >` (`tab.move` の `by`) |
| タブの作成 / 選択 / 閉じる | `prefix+c` / `prefix+1..9` / `prefix+shift+x` | 同じ (`tab.new` / `tab.select` / `tab.close`) |
| workspace の作成 / 名前の変更 / 閉じる | `prefix+shift+n` / `w` / `d` | 同じ (`space.new` / `space.rename` / `space.close`) |
| ペインを閉じる / ズーム / 名前の変更 | `prefix+x` / `z` / `shift+p` | 同じ (`pane.close` / `pane.zoom` / `pane.rename`) |
| sidebar の表示切替 | `prefix+b` | 同じ (`layout.toggle:sidebar`) |
| 画面と履歴を `$EDITOR` で開く | `prefix+ctrl+p` (`edit_scrollback`) | `ctrl-b [` (mod `copy-mode`) |
| ウィンドウの最大化と戻し | 無し (端末側の機能) | `alt-enter` (`alt-return`) と `f11` (`window.maximize`) |
| キー一覧 / 設定 | `prefix+?` / `prefix+s` | 同じ (`app.help` / `app.settings`) |

herdr-app の既定で `alt-shift-hjkl` に割り当てられていた `pane.swap` は、TUI 版と同じ `ctrl-b shift-hjkl` へ移した。
既定で `alt-[` / `alt-]` に割り当てられていた `tab.prev` / `tab.next` は外した。
タブの移動は `alt-shift-h` / `l` で行う。

alt+Enter と `f11` は、Windows Terminal などの全画面の切り替えに合わせたキーである。
herdr-app 0.1.18 の `herdr-app commands` には全画面のコマンドが無いので、ウィンドウの最大化と戻しを切り替える `window.maximize` を割り当てた。

Enter キーの名前は herdr-app のバージョンで違う。
0.1.18 では `return` と書き、`alt-enter` は `keys.error` を出さずに無視された (2026-12-03、Windows の herdr-app で確認)。
0.1.20 では逆に `enter` と書き、`alt-return` は無視された (2026-12-04 に確認)。
どちらのバージョンでも alt+Enter が効くように、`alt-enter` と `alt-return` の両方を書いてある。

`f2` と `f11` は、`keys.json` の `terminal` セクションで `terminal` を割り当て、ターミナルで動くプログラムに渡す。
vi-imitation が `<F2>` を `:rename`、`<F11>` をデバッグのステップインに使うためである。
`terminal` セクションは、ターミナルにフォーカスがあるときに `global` より優先される (設定フォルダの `AGENTS.md` の「Keys: `keys.json`」節)。
このため `f2` (`tab.rename`) と `f11` (`window.maximize`) が効くのは、サイドバーなどターミナル以外にフォーカスがあるときだけである。
ターミナルにフォーカスがあるときは、最大化に `alt-enter`、タブ名の変更に `ctrl-b ,` を使う。

### 移せなかったキー

herdr-app 0.1.18 の `herdr-app commands` に対応するコマンドが無く、次のキーは移していない。

- `alt+hjkl` の nvim への透過。`keys.json` には、ペインで動いているプログラムによって割り当てを変える書き方が無い。mod (herdr-app の JavaScript 拡張) で実現できる見込みはあるが、試していない
- `prefix+alt+j` / `k` / `n` と `prefix+alt+shift+j` / `k` (タブやペインを別の workspace へ移す)
- `prefix+r` (設定の再読み込み)。herdr-app は保存を検知して読み直すので要らない
- `prefix+shift+r` (リサイズモード)。herdr-app には `pane.resize` はあるがモードは無い

## コピーモードの代わり (`ctrl-b [`)

herdr-app 0.1.18 にはコピーモードが無い。
選択を作るコマンド (`terminal.select`、`terminal.adjust_selection`) はあるが、設定フォルダの `AGENTS.md` には「add no default keys or copy mode」とある。
そのため、tmux の `prefix [` の代わりに、ターミナルの画面と履歴を `$EDITOR` で開く。

`ctrl-b [` を押すと次のように動く。

1. mod `prefix` が `mod.open` で mod `copy-mode` を開く (`mods/prefix/bindings.js`)
2. mod は、フォーカス中のターミナルのマシンで `hc run` を使い、`herdr-app-copy-mode <ターミナルの番地>` (`userhome/.local/bin/herdr-app-copy-mode`) を起動する
3. mod は自分を閉じてから、起動したターミナルを `terminal.peek` でタブの上に重ねて出す
4. `herdr-app-copy-mode` は `hc read` で画面と履歴を読み、行末の空白と末尾の空行を除いて `$EDITOR` で開く。nvim と vim では、tmux 版 (`tmux-pane-history-view`) と同じく保存の要らないバッファにし、末尾から始め、`q` で閉じる

peek を `q` 以外 (閉じるボタンや Esc) で閉じると、`herdr-app-copy-mode` のターミナルは nvim ごと動き続ける。
herdr-app の mod からは peek が閉じられたことを知れないので、`herdr-app-copy-mode` は起動したときに、自分以外の `herdr-app-copy-mode` のターミナルを `hc kill` で終わらせる。
残るのは、最後に開いた 1 つまでである。

`ctrl-b [` に mod のコマンド (`copy-mode.<コマンド>`) ではなく `mod.open` を割り当てているのは、mod のコマンドが表示中の mod にしか届かないためである (`AGENTS.md` の「Mods」節)。

`hc run` で起動したターミナルは herdr-core の環境を継ぎ、`$EDITOR` も mise の PATH も持たない (2026-12-03 に確認)。
`herdr-app-copy-mode` は fish で書いてあり、fish の設定 (`config.common.fish`) を読んで `$EDITOR` と nvim をそろえる。
fish が無いマシン (Windows の herdr-core) のターミナルでは動かない。

nvim や less のような、alternate screen (全画面のプログラムが使う別の画面) で動くプログラムの出力は履歴に残らないので、開けるのはその時点の画面だけである。
色は落ちる。

## pochamap の ctrl-j

[pochamap](https://github.com/piplupflipper/pochamap) の `ctrl-j` (IME をオフにして Esc) は、herdr-app の中で変換中に押すと Esc がプログラムに届かなかった。
pochamap 側で、herdr-app がアクティブなときだけ確定と Esc の間で待つように直している (piplupflipper/pochamap#3)。
