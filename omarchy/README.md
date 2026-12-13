# omarchy/

Omarchy デスクトップ機だけで使う個人設定。
`$HOME` と同じ構造で置き、`scripts/link.local.sh` が Omarchy のときだけ `$HOME` へ symlink する。
Omarchy が置いた実ファイルは `<元のファイル名>.omarchy` へ退避してから張る。
退避先が既にあるときは何も動かさない。

| ファイル | 内容 |
| --- | --- |
| `.config/hypr/input.lua` | キーボード配列 (jp)・タッチパッドの 2 本指スクロール反転 (`natural_scroll = true`)・クリックでだけフォーカスを移す (`follow_mouse = 2`) |
| `.config/omarchy/shell.json` | 放置時のスクリーンセーバーと画面ロックを実質無効化 (`idle.screensaver` / `idle.lock`)。バーの配置 (既定から世界時計 `omarchy.elsewhen` を外し、メディア `omarchy.media` と電池残量の %、CPU と RAM の使用率 ([nag.sysmon](#cpu-と-ram-の使用率-nagsysmon)) を足し、`omarchy.agents` を [nag.ratewatch](#エージェントのリミット-nagratewatch) に置き換えたもの)、dock の非表示、OmaSwitch の有効化も入っている |
| `.config/hypr/bindings.lua` | 電源ボタン (`XF86PowerOff`) でスリープ (`systemctl suspend`)。Omarchy の既定はシステムメニューを開く。蓋を閉じたときにロックしない (`switch:on:Lid Switch` を表示の調整だけにする)。ウィンドウ操作に vim 風の hjkl を割り当てる (後述)。Alt+F4 など Windows と同じキーを割り当てる (後述) |
| `.config/hypr/windows_like.lua` | Windows 風のウィンドウ操作 (後述)。`bindings.lua` が読み込む |
| `.config/hypr/looknfeel.lua` | 透けた背景の後ろをぼかす ([背景の透過と角丸](#背景の透過と角丸)) |
| `.config/omarchy/shell.toml` | メニュー、通知などの背景の透け具合。テーマを変えても残る |
| `.config/omarchy/themed/herdr-app.json.tpl` | Omarchy のテーマから作る herdr-app の配色に透過を足したもの |
| `.config/ghostty/config` | ghostty の設定。Omarchy の既定に背景の透過を足したもの |
| `.config/hypr/monitors.lua` | 画面のスケールを 1.2 倍 (`scale = 1.2`、作業領域 1600x900) にし、`GDK_SCALE` を 1 にする。Omarchy の既定 (`auto`) では内蔵の 13.3 インチ 1920x1080 が 1.5 倍になり UI が大きい |
| `.config/mise/conf.d/xremap.toml` | xremap (キーリマップ) を mise で入れる。hypr 版を 0.15.14 に固定 |
| `.config/fcitx5/config` | 変換で IME オン、無変換で IME オフ |
| `.config/herdr-app/` | herdr-app (herdr のデスクトップ版) の `keys.json`、`settings.json`、`layouts/translucent.json`、`mods/prefix`。`windows/herdr-app/` を指す symlink で、Windows と共有する (後述) |
| `system/etc/udev/rules.d/99-xremap-uinput.rules` | xremap が仮想入力デバイスを作れるよう、uinput を input グループに開放する。`/` 以下に置く |
| `system/etc/systemd/logind.conf.d/50-endotfiles-lid.conf` | 蓋を閉じてもスリープしない (`HandleLidSwitch=ignore`)。`/` 以下に置く |

画面ロックがかかるのは、明示的にロックしたとき (SUPER + CTRL + L、システムメニューの Lock、`omarchy system lock`) と、スリープする直前だけである。
放置と蓋を閉じたときの自動ロックは上の設定で止めている。
スリープ直前のロックは Omarchy の `omarchy-sleep-lock.service` のまま残す。
蓋を閉じても放置してもスリープしないので、スリープするのは電源ボタン、システムメニュー、`systemctl suspend` で明示したときだけになる。

`system/` 以下は `/` と同じ構造で置く。
`/etc` への書き込みには sudo が要るので、`link` は symlink を張らず、`/` 側と内容が違うときに導入コマンドを表示するだけにしている。

## idle の値を 2000000 秒にしている理由

Omarchy shell の idle サービス (`/usr/share/omarchy/shell/plugins/services/idle/Service.qml`) には、スクリーンセーバーとロックを設定で切る項目がない。
`0` は「無効」ではなく「放置を検知した直後に発動」の意味になる。
負の値や数値でない値は既定値 (150 / 300 秒) に戻る (`IdleModel.js` の `secondsFromConfig`)。
そのため両方を約 23 日 (2000000 秒) にして、実際には発動しないようにしている。
ミリ秒換算 (2×10^9) が 32 ビット符号付き整数に収まる範囲で選んだ。

一時的に放置を許可・禁止したいときは、バーの Stay Awake 表示や `omarchy toggle idle` を使う。

## Hyprland の hjkl

`.config/hypr/bindings.lua` で、Omarchy が矢印キーに割り当てているウィンドウ操作を hjkl にも割り当てている。
修飾キーの組み合わせは矢印キーの既定 (`/usr/share/omarchy/default/hypr/bindings/tiling.lua`) と同じにし、矢印キーの割り当ても残している。

| キー | 動作 |
| --- | --- |
| SUPER + hjkl | フォーカスの移動 |
| SUPER + SHIFT + hjkl | ウィンドウの入れ替え |
| SUPER + ALT + hjkl | 隣のグループへウィンドウを入れる |

ALT 単独 + hjkl は tmux、nvim、herdr のペイン移動で使っている。
Hyprland のキーバインドはアプリより先にキーを取るので、SUPER を含む組み合わせだけを割り当てている。

既定で SUPER + J / K / L と SUPER + ALT + K にある動作は次へ移した。

| 動作 | 既定 | 移動先 |
| --- | --- | --- |
| 分割方向の切り替え | SUPER + J | SUPER + ALT + E |
| キーバインド一覧 | SUPER + K | SUPER + F1 |
| tmux のキーバインド一覧 | SUPER + ALT + K | SUPER + ALT + F1 |
| ワークスペースのレイアウト切り替え | SUPER + L | SUPER + Y |

## Windows 風のウィンドウ操作

ウィンドウを重ねて置く floating ワークスペースを、Windows に近い操作で使うための設定。
キーは `.config/hypr/bindings.lua` と `.config/hypr/windows_like.lua` にある。

| キー | 動作 | Omarchy の既定 |
| --- | --- | --- |
| ALT + TAB / ALT + SHIFT + TAB | 最近使った順に切り替え | 一覧を一周する順に切り替え |
| ALT + TAB の一覧で ALT を押したまま J / K | 次 / 前のウィンドウを選ぶ | なし |
| ALT + F4 | ウィンドウを閉じる | なし |
| SUPER だけを押して離す | アプリの一覧を開く。もう一度押すと閉じる | なし |
| SUPER + F | 上のバーを残して最大化。画面の端にマウスを寄せると dock も出る | バーも隠す全画面 |
| SUPER + ALT + F | バーも隠す全画面 | 最大化 |
| SUPER + ← / → | 画面の左半分 / 右半分に置く | 隣へフォーカスを移す |
| SUPER + ↑ | 最大化 | 上へフォーカスを移す |
| SUPER + ↓ | 最大化か左右半分なら元に戻し、それ以外は最小化 | 下へフォーカスを移す |
| SUPER + D | 全ウィンドウを隠す。もう一度押すと戻す | なし |
| SUPER + E | ファイルマネージャ | なし |
| SUPER + SHIFT + S | 範囲を選んでスクリーンショット | Google マップ |

タイル表示のウィンドウでは、SUPER + 矢印は既定どおりフォーカスを移す。
画面ロックは SUPER + CTRL + L、クリップボード履歴は SUPER + CTRL + V のまま使う。

初回は次の 2 つを実行する。
どちらも `$HOME` の状態を変えるコマンドなので、`link` は実行しない (OmaSwitch は無いときに導入コマンドを表示する)。

```bash
omarchy hyprland workspace layout default floating
omarchy plugin add https://github.com/piyush97/omaswitch.git --enable
```

[OmaSwitch](https://github.com/piyush97/omaswitch) は Omarchy のシェルの中で動く第三者のプラグインである。
2026-12-13 にコミット `c51ee64` のコードを読み、ネットワーク通信が無いことを確かめた。
更新するときは `omarchy plugin update piyush.omaswitch` が表示する差分を読んでから承認する。
OmaSwitch の設定画面にある Alt+Tab の設定ボタンは使わない (`bindings.lua` を書き換えるため)。

Hyprland は 1 つのワークスペースに最大化か全画面のウィンドウを 1 枚しか持てず、2 枚目を最大化すると 1 枚目は元の大きさに戻る。
`windows_like.lua` は最大化と全画面の状態をウィンドウごとにタグ (`win-maximized`、`win-fullscreen`) で覚え、フォーカスが戻ったときに付け直す。

`windows_like.lua` は、最大化か全画面のウィンドウがあると重なり順とクリック先がフォーカスと食い違う不具合も回避している。
上流の omacom/omarchy の Issue [16241](https://github.com/omacom/omarchy/issues/16241) と [17724](https://github.com/omacom/omarchy/issues/17724) で、処理は PR [16404](https://github.com/omacom/omarchy/pull/16404) に合わせた。
上流で修正されたら、`windows_like.lua` の重なり順の処理を外す。

## CPU と RAM の使用率 (nag.sysmon)

バーの電池残量の隣に CPU と RAM の使用率を出す、自作のウィジェットである。
`/proc/stat` と `/proc/meminfo` を 2 秒ごとに読む。
RAM は `MemTotal` から `MemAvailable` を引いた量の割合で、マウスを載せると量を GiB で出す。
クリックすると btop を開く。

中身は `omarchy-plugins/nag.sysmon/` にあり、`.config/omarchy/plugins/nag.sysmon` はそこを指す symlink である。
Omarchy はプラグインのフォルダの中に symlink があると検査 (`omarchy plugin validate`) で拒むので、フォルダごと symlink する。

## エージェントのリミット (nag.ratewatch)

コーディングエージェントのレートリミットをバーに出す、自作のウィジェットである。
中身は `omarchy-plugins/nag.ratewatch/` にあり、`nag.sysmon` と同じくフォルダごと symlink する。

- バーには、アカウントごとに一番使用率の高い枠を 1 つだけ、頭文字と % で出す。頭文字は名前から種類 (`claude-` など) を除いて作る
- 70% 以上は黄、90% 以上は赤にする。取得から 15 分を過ぎた値は薄くする
- クリックすると、全アカウントの枠、使用率のゲージ、リセットまでの残り時間を並べたカードを開く。右クリックで取り直す

取得は [ratewatch](https://github.com/piplupflipper/ratewatch) に任せる。
5 分ごとに `ratewatch --once` を実行し、ratewatch が保存する `~/.cache/ratewatch/snapshots.json` を読む。
ratewatch の TUI などが 5 分以内に取得していれば、実行を見送る。
アカウントは `~/.config/ratewatch/config.toml` で決まる。一度も取得できていないアカウントは出さない。

標準の `omarchy.agents` は `~/.claude` だけを見ていて、`~/.config/ratewatch/config.toml` のアカウントのリミットを出せないので外した。

## 背景の透過と角丸

文字は薄くせず、背景だけを透かす。
Omarchy の Glassy (`omarchy hyprland window transparency glassy`) は、ブラウザを含む全ウィンドウを文字ごと 75% に薄くするので使わない。

| 対象 | 透け具合を決める場所 |
| --- | --- |
| ghostty | `.config/ghostty/config` の `background-opacity` |
| herdr-app | `.config/omarchy/themed/herdr-app.json.tpl` ([herdr-app](#herdr-app)) |
| メニュー、ポップアップ、通知、Alt+Tab の一覧 | `.config/omarchy/shell.toml` の `background-alpha` (1 で不透明) |
| バー | `.config/omarchy/shell.json` の `bar.background` (`glassy`) |

後ろのぼかしは `.config/hypr/looknfeel.lua` が掛ける。

角丸は Omarchy のコマンドで切り替える。
`$HOME` の状態を変えるコマンドなので、`link` は実行しない。

```bash
omarchy hyprland corners rounded
```

## herdr-app

herdr-app の設定の中身は `windows/herdr-app/README.md` が説明している。
Omarchy では `~/.config/herdr-app/` の下を読む。
`.config/herdr-app/` の 3 ファイルと `mods/prefix` ディレクトリは `windows/herdr-app/` を指す相対 symlink で、`link` が `~/.config/herdr-app/` からそれらへ symlink を張る。
`keys.json` の `ctrl-b` は mod `prefix` を開くので、`mods/prefix` が無いと `ctrl-b` のキーがすべて動かない。
herdr-app が symlink の先の mod を読み込めるかは、Omarchy で確かめていない。

Omarchy は `omarchy-refresh-herdr-app` (`/usr/bin/omarchy-refresh-herdr-app`) で `keys.json` を Omarchy の既定の内容に置き換え、元のファイルを `keys.json.bak.<時刻>` に退避する。
この処理は Omarchy のアップデートの migration (`/usr/share/omarchy/migrations/1794068501.sh`) からも実行され、2026-11-29 02:58 に手元の `keys.json` を書き換えた。
同スクリプトは `keys.json` が symlink のときは何も書かないので、Omarchy のアップデート後もこのリポジトリのキーが使われる。

herdr-app は symlink の先のファイルを読むが、リポジトリ側のファイルを保存しても読み直さない。
2026-11-29 に試したところ、symlink の先を不正な JSON にしても `herdr-app status` の `errors` は空のままだった。
`touch -h ~/.config/herdr-app/keys.json` で symlink そのものの時刻を更新すると読み直し、`errors` に構文エラーが出た。
herdr-app は `~/.config/herdr-app/` の中の変更だけを検知しているとみている。
リポジトリ側を編集したあとは、次のコマンドで読み直させる。

```bash
touch -h ~/.config/herdr-app/keys.json ~/.config/herdr-app/settings.json ~/.config/herdr-app/layouts/translucent.json
```

herdr-app はズーム (`app.zoom_in` など) で `settings.json` を書き直す。
2026-11-29 に試したところ、symlink は残り、リポジトリの `windows/herdr-app/settings.json` が書き換わった。
このとき herdr-app は整数を `1.0` の形で書き直すので、ズームを戻しても差分が残る。
差分は `git checkout -- windows/herdr-app/settings.json` で戻す。

`settings.json` が指定するフォント (HackGen Console NF) は Omarchy に入っていないので、AUR の `ttf-hackgen` で入れる。
`ttf-hackgen` は Nerd Font 版 (HackGen Console NF) も含む。
`link` はこのフォントが無いと導入コマンドを表示する。

```bash
yay -S ttf-hackgen
```

`layouts/glass.json` は Omarchy だけで使う透過レイアウトで、herdr-app 0.1.21 の `main` を複製して次を変えた。

- `theme` を `omarchy` にして、Omarchy のテーマの色に合わせる
- `window_blur` を `true`、`terminal_opacity` を `0` にする
- ターミナルの後ろに重なる背景 (`sheet`、`main`、ペイン) を透明な `canvas` にし、ペインの境目を `border` の線で示す

次のコマンドで切り替える。元に戻すときは `glass` を `main` にする。

```bash
herdr-app do layout.switch '{"name":"glass"}'
```

herdr-app のアップデートで `main` が変わっても、`glass.json` には反映されない。

テーマの色は Omarchy の `omarchy-theme-set-herdr-app` が `~/.config/herdr-app/themes/omarchy.json` に書く。
その元になるテンプレートを `.config/omarchy/themed/herdr-app.json.tpl` で上書きし、`background`、`canvas`、`chrome` に透過を足している。
herdr-app はウィンドウの下地にも `background` を塗るので、全体の透け具合は `background` の末尾 2 桁で変える。
変えたあとは `omarchy theme refresh` で作り直す。

## unlink

`dotfiles.sh unlink` はこのディレクトリの symlink を外さない。
戻すときは symlink を消し、`.omarchy` の退避ファイルを元の名前へ戻す。

## xremap

キーリマップの設定 (`userhome/.config/xremap/config.yml`) と常駐用の unit (`userhome/.config/systemd/user/xremap.service`) は、`$HOME` 共通の `userhome/` に置いている。
旧 dotfiles ([piplupflipper/dotfiles@1dd0e72](https://github.com/piplupflipper/dotfiles/blob/1dd0e72fd339525729994a8c6933b3db4cfc3d3f/userhome/.config/xremap/config.yml)) の設定をそのまま持ってきた。
本体を入れる mise の設定と unit の enable は Omarchy のときだけ行うので、他の OS では動かない。

初回は次が要る。`link` は足りないものを見つけると導入コマンドを表示する。

- `mise install` で xremap を入れる
- `sudo gpasswd -a $USER input` で input グループに入り、再ログインする
- `system/etc/udev/rules.d/99-xremap-uinput.rules` を `/etc/udev/rules.d/` に入れる
