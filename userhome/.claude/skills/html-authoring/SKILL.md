---
name: html-authoring
description: 技術ドキュメントを HTML 形式で書き起こすときの、形式に固有の作法。略語の abbr とアクセシブルなツールチップ（キーボード・タッチ対応、重要情報を隠さない）、素性ヘッダ/巻末フッターの HTML 雛形、コミット固定 permalink のリンク形、自己完結（CSS/JS インライン・外部依存なし）、ダーク/ライト 2 系統、本文カラム幅と図表のはみ出し、表を不要に横スクロールさせないレイアウト規範、章のカードと左に追随する目次、絵文字と判定の 3 重表示、重要度の低い項目の既定非表示（details）、図の置き方と mermaid のテーマ固定と実寸描画、幅とテーマを変えた表示の機械検査（雛形と検査スクリプトを同梱）を定める。文書の作り方（想定読者・出典・事実と推測・鮮度・用語集・構造）は tech-doc-authoring、文章規範は japanese-tech-writing、組み立て方は html-doc-build に委譲する。調査レポート・解説、改修・デプロイ・動作確認の報告を HTML で書く/推敲するときに使う。
---

# HTML 記述の作法

技術ドキュメントを **HTML 文書**として書き起こすときの、**HTML 形式に固有の作法**を定める。

文書の作り方そのもの（想定読者の設定、出典、事実と推測、素性と鮮度、用語集、構造）は `tech-doc-authoring` に委譲する。
本スキルはそれを満たす前提で、HTML でどう表現するかだけを扱う。

このディレクトリに `local/` があれば、その中の md も読み、本文の規範に加えて従う。
`local/` は環境ごとの補足（所属組織の規約や実例）で、本文と食い違うときは `local/` を優先する。

## いつ使うか

- 調査結果・解説・設計メモを HTML 文書にして共有・公開する
- 改修、デプロイ、動作確認の報告を HTML 文書にして公開する（報告の構成は `tech-doc-authoring`「改修、デプロイ、動作確認の報告」）
- 既存の HTML 文書を、この作法に沿って推敲・リライトする

## いつ使わないか

- 単発の図やダッシュボードで、モデルからの生成が主目的（専用の生成器を使う）
- Markdown やチャットで完結する短い回答（HTML 文書にする必要がない）

## 位置づけ

skill 群の階層は `tech-doc-authoring`「位置づけと委譲」に一覧がある。本スキルはその HTML 層にあたる。

**HTML 文書でも、まず `tech-doc-authoring`（何を書くか）を満たす。**
本スキルはそれを HTML でどう表現するかだけを扱い、生成スクリプトでの組み立ては `html-doc-build` が持つ。公開先への投入の手順は本スキルの外に置く。

## 略語とツールチップ

`tech-doc-authoring` の「略称・用語」を HTML でどう表現するかを定める。

- **略語は `<abbr title="正式名称">略語</abbr>`** で書く。セマンティックで、既定の下線が付く
- **`<abbr title>` を書いただけで済ませない。** `title` 属性のツールチップはマウスのホバーでしか出ず、スマートフォンでタップしても何も起きない。読み込み時に JS で `title` を `data-tip` へ移し、次項と同じ固定配置のツールチップで出す（「タッチとキーボードで出す」）
- **注釈・ソース場所など略語以外は `data-tip` + CSS** のツールチップにする（後述のスニペット）
- **ツールチップをホバー専用にしない。** マウスのホバー、キーボードのフォーカス、タッチのタップの 3 経路すべてで内容が出るようにする
- **重要情報をツールチップだけに隠さない。** 本文か脚注か用語集に必ず残す。印刷・スクリーンリーダー・ホバー不可環境でも失われないようにする

ツールチップは初出時の補助であって、用語集の代わりではない。
`tech-doc-authoring` の「語を開く基準」で**開くと判断した語は、ツールチップではなく本文で開く**。

### 中身を各出現に持たせない

用語をリンクにして**全ての出現**にツールチップを付けると、文書が長いほど同じ説明文が何度も複製される。
1 つ 200 バイト前後の吹き出しが 300 箇所あれば、それだけで 65KB になる（実測）。
公開先に読み戻せるバイト数の上限がある場合、本文より先にこれが予算を食う。

**中身は用語集の表の行に 1 つだけ置き、本文側はそこへのリンクだけにする。**

```html
<!-- 本文（1 箇所 40 バイト前後） -->
<a class="tt" href="#g-4">offset</a>

<!-- 用語集の表。短い言い換えを data 属性に持たせ、長い説明はセルに書く -->
<tr id="g-4" data-short="partition の中で 0 から順に振られる通し番号">
  <td><code>offset</code></td><td>Kafka</td><td>…（長い説明）…</td>
</tr>
```

JS は hover と focus のときに、リンク先の行から語・出自・短い説明を読んで吹き出しを組み立てる。
この形には副次的な利点がある。

- **JS が動かなくても壊れない。** リンクなので押せば用語集の行へ飛ぶ。重要情報をツールチップだけに隠さない規範を、実装で満たす
- **用語集と本文が食い違わない。** 説明の実体が 1 箇所しかない
- 本文は点線の下線だけにし、リンク色にはしない（`color: inherit`）。出典の permalink と見分けが付かなくなる

### 地の文の語は生成側で機械的にリンクにする

手で `t("offset")` のように書くと、必ず付け忘れる。
生成の最後に本文全体を走査して、用語集にある語をリンクへ変える。要点は 4 つある。

- **タグの外側のテキストだけを対象にする。** タグの属性値の中を書き換えない
- **`code` / `pre` / `a` / `h1`〜`h3` / `summary` の内側と、用語集の表そのものは除外する。** 深さを数えて出入りを追う
- **長い語から順に当てる。** 「offset」を先に当てると「offset 三つ組」が壊れる
- **英数字の語は前後が英数字でないことを確かめる。** `Sensor` が `SensorCreate` の一部に当たるのを防ぐ。日本語には語の境界が無いので、この検査は英数字の語にだけ効かせる

**リンクにした後、日本語の語の前後に残る半角スペースを詰める。**
`japanese-tech-writing` の「日本語と英数字の間に半角スペース」は英数字の語のための規則で、「影の消費者」のような日本語の語に適用すると「これを 影の消費者 と呼ぶ」になる。
前後の文字が日本語のときだけスペースを落とす。

## 一文一行を HTML で表す

`japanese-tech-writing` の一文一行は原稿の整形規範だが、HTML では描画にも効かせられる。
句点で区切って各文を block の要素で包むと、段落の中でも論理の一歩ごとに行が変わる。

```html
<p><span class="s">…です。</span><span class="s">…します。</span></p>
```
```css
.s { display: block; }
```

分割は生成側で機械的に行う。タグの深さを数え、**深さ 0 の句点でだけ切る**（リンクやコード片の内側にある句点で切らない）。
図のキャプションにも同じ処理を当てる。

`<span>` で包むと 1 文あたり 24 バイト、`<br>` だけなら 5 バイトになる。
文数が 400 を超える文書では 1 割近い差が出るので、**公開先の予算が厳しいときは `<br>` にする**。
span を選ぶのは、文ごとに背景や余白を当てるなど、行に対して CSS を効かせたいときだけでよい。

## 重要度の低い項目を折りたたむ

想定読者を下げると、知っている読者には冗長な前提の説明が増える。
報告の文書では、確かめたい読者だけが読む記録（コマンドの記録、生の値、ファイル単位の変更）が増える。
どちらも `<details>` に畳んで閉じた状態で置くと、初見の読者は開いたままの本文だけで筋を追え、確かめたい読者は開いて読める。
初見の読者の理解を優先し、HTML では `open` を付けない（2026-11-06 の報告へのユーザーのレビュー指摘）。

畳むもの。

- 章の頭に置く前提の説明（その章を読むのに要る一般知識）
- 長い payload、コマンドの全出力、実行したコマンドの記録
- 判定の根拠になった生の値（クエリの結果の表、ログの抜粋、時刻と出典の一覧）
- ファイル単位の変更の一覧
- 用語集のうち、本文を読むのに要らない語の部分（本文に出る語の行は開いたまま置く）
- ある判断をその形にした理由の補足

畳まないもの。

- サマリ、改修の一覧、判定の表、残作業、決めてほしいこと
- 観測した事実そのもの。生の値を畳むときは、判定に使った値を判定の表か本文に開いたまま残す
- 手順
- 落とし穴と確認の限界

`<summary>` には中に何があるかを特定する句を書く（「📊 2026-11-06 11:02:03 の問い合わせの値」「📄 ファイル単位の変更」）。
「詳細」「補足」だけの `<summary>` では、読者は開くかどうかを決められない。

**1 つの見出し（h2 か h3）の直下に 3 個までにする。** 畳んだ見出しが並ぶと、読者は開くかどうかの判断を連続で迫られる。
2026-11-06 の報告は、h2 の章を h3 の節に分けて節ごとに 1 個か 2 個を置き、文書全体では 19 個になった。

この折りたたみは「重要情報をツールチップだけに隠さない」（「略語とツールチップ」）と両立する。
`<summary>` が中身の所在を示し、次の実装でページ内検索、アンカー移動、印刷のときに開くので、中身は読者から失われない。
畳まないものに挙げた項目を畳むと、この規範に反する。

実装で外せない点が 2 つある。

- **ページ内検索とアンカー移動で開く。** `hashchange` と初期表示で、対象の祖先にある `details` を開く JS を置く。畳んだ中身は `Ctrl+F` に掛からないので、これが無いと読者は「あるはずの語が無い」と判断する
- **印刷では開く。** `beforeprint` で `details` を開き、`@media print` で `details { break-inside: avoid }` を当て、マーカーを消す

「すべて開く」ボタンは付けない。読者が押す前提の操作を増やすだけで、畳んだ意味が薄れる。

## 自己完結とテーマ

- **自己完結にする。** CSS/JS はインライン、外部 CDN に依存しない。画像は data URI か ZIP 同梱。社内・オフライン・リンク切れに耐える。大きなライブラリだけは例外で、公開先がサイト資産の同梱を許すならそちらに置く
- **ダーク/ライト両対応にする。** 閲覧側のテーマ指定は 2 経路あるので、両方に効かせる（媒体のトグルと OS 設定。実装は `html-doc-build` の「テーマ 2 系統への対応」）

## コードブロックのシンタックスハイライト

**コードブロックはすべてシンタックスハイライトする。**
外部 CDN の highlight.js などは使わず、生成時に Pygments で `span` を付けて HTML に焼き込む（自己完結のため）。

- 言語名は Markdown のフェンスの言語名（` ```python ` など）から取る。言語名の無いフェンスは書かない（`japanese-tech-writing`「整形」）
- 出力やログは `text` を付け、着色しないことを明示する
- 色はトークンクラスごとに `--t-<class>` の CSS 変数にし、light（Pygments の `default`）と dark（`github-dark`）で変数だけ差し替える。出現したクラスだけを出す（2 テーマのスタイルシートを丸ごと貼ると 20KB 超になる。`html-doc-build`「シンタックスハイライト」）
- そのテーマに色の指定が無いクラスは `inherit` にする。もう一方のテーマの色を借りると、`default` が色を持たない `p`（括弧）や `n`（名前）に dark の明るい色が乗り、light の地で読めなくなる（2026-11-09 にスクリーンショットで確認）

`references/gen_report.py` はこの処理を組み込んである。
言語名の無いフェンスと Pygments が知らない言語名（綴りの誤りを含む）では生成を止める。
生成器を使わずに HTML を書くときも、同じ方式で着色したものを貼る。

## レイアウト

**本文カラムは 55〜60 全角字（880px 前後）で、図・表・コードだけを段いっぱいまで広げる。**
`main` に `max-width` を置かず、`p, ul, ol, h3, h4` の側に置くと両立する。
本文カラムを 66ch（約 37 全角字）で切ると狭すぎて、改行位置が不自然になる。

**本文は横スクロールさせない。** body の横スクロール量は常にゼロにする。
広いテーブル・図・コードブロックは、それぞれ `overflow-x: auto` のコンテナに入れてその中だけでスクロールさせる。

### 表を不要に横スクロールさせない

`.tbl-wrap { overflow-x: auto }` は保険として必要だが、**中身が収まる表にまでスクロールバーを出さない**。

やってはいけない指定が 2 つある。

| 指定 | 何が起きるか |
|---|---|
| `table { min-width: 34rem }` | 2 列の小さな表でも常に溢れる |
| `th, td code { white-space: nowrap }` | 長いパスや環境変数名 1 個で表全体が横に伸びる |

代わりに `th, td { overflow-wrap: anywhere }` を置いて折り返させる。
横スクロールが出るのは、本当に列が多い表だけになる。

### 章をカードで区切る

公開する報告では、h2 の章ごとに `<section class="card">` で包み、矩形の背景で章を区切る（2026-11-06 のユーザーのレビュー指摘）。
長い文書でも、読者は背景の矩形で今どの章にいるかを見分けられる。

- ページ地（`--bg`）とカード地（`--surface`）とカードの枠線（`--card-line`）を、ライトとダークの両方の token に持つ。ダークで地とカードの明度が近いと区切りが消えるので、両方で見分けられることを表示の検査で確かめる（「表示をブラウザで確かめる」）
- 2026-11-06 の報告の値は、ライトが地 `#eceff3` とカード `#ffffff`、ダークが地 `#0b0f14` とカード `#161c24` である
- サマリの章のカードだけ、左罫をアクセント色にしてよい
- 本文カラムの幅（880px 前後）はカードの内側で守る。幅 999px 以下ではカードの左右の余白を 16px に詰める

カードの包み込みは生成側で、h2 の位置で本文を切って行う（`references/gen_report.py`）。

### 目次を左に置いて追随させる

公開する報告では、目次を左に置いてスクロールに追随させ、現在の章をハイライトする（2026-11-06 のユーザーのレビュー指摘）。
台帳型の文書で使う sticky サイドバーと同じ型で、ここでは 2 テーマの文書で使う形を定める。

- **幅 1000px 以上では左カラム（280px）に `position: sticky` で置く。** 目次が画面より長いときは、`max-height: calc(100vh - 32px)` と `overflow-y: auto` で目次の中だけをスクロールさせる
- **現在の章をハイライトする。** `scroll` を `requestAnimationFrame` で間引き、上端を過ぎた最後の見出しの項目に `.on` と `aria-current` を付ける。h3 の項目なら親の h2 の項目にも印を付ける。ページの末尾に達したら最後の見出しを選ぶ
- **ハイライトした項目が目次の枠の外に出たら、目次の中だけをスクロールする。** `scrollIntoView` はページごと動かすので使わない
- **幅 999px 以下では左カラムをやめ、本文の上に sticky で置いた `<details>` の目次にする。** 既定で閉じ、リンクを押したら閉じる。左カラムを狭い幅に残すと本文の幅が削られる
- **見出しの `scroll-margin-top` を sticky の目次の高さに合わせる。** 狭い幅で、移動した見出しが目次の下に隠れない
- **目次は生成側で h2 と h3 から作る。** 手で書かない（`html-doc-build`「節番号と目次は手で書かない」）

CSS と JS の一式は `references/report-template.html` にある。

## 絵文字と判定の表示

公開する報告 HTML では、絵文字を多めに使う（2026-11-06 のユーザーのレビュー指摘）。
置く場所は、h1 と h2 の見出しの先頭、`<summary>` の先頭、囲み（callout）の見出し、残作業の表の状態の列、サマリの段落の先頭である。

| 置く場所 | 2026-11-06 の報告の例 |
|---|---|
| h1、h2 | 📈 文書の題、🧭 サマリ、🛠️ 改修の一覧、🚀 デプロイの記録、✅ 動作確認の結果、📋 残作業、⚖️ 裁定待ちの論点、📖 用語集、🔗 出典 |
| `<summary>` | 📄 ファイル単位の変更、📊 問い合わせの値、🧾 実行の記録、🕒 時刻と出典の一覧 |
| 囲みの見出し | ⚠️ 注意と確認の限界、🔎 MR がレビューで判断を求めた点 |
| 残作業の状態 | ⏳ 裁定待ち、🔁 継続、⏸️ 停止中、📝 未作成 |

**判定（OK、NG、保留）は、絵文字と文字と class の 3 重で表す。**
絵文字だけ、色だけでは、絵文字のフォントの差、色覚の差、スクリーンリーダーで意味が落ちる。

```html
<span class="pill ok"><span aria-hidden="true">✅</span> OK</span>
<span class="pill ng"><span aria-hidden="true">❌</span> NG</span>
<span class="pill hold"><span aria-hidden="true">⏸️</span> 保留</span>
```

- 絵文字は `aria-hidden="true"` にし、意味は文字の側に持たせる
- 判定のピルは生成側の 1 つの関数か置換（`{{J:ok}}` など）から出し、手で書かない。絵文字と文字と class の組がずれると、検査が拾う（「表示をブラウザで確かめる」）
- 見出しの絵文字は目印であり、見出しの文言は絵文字を除いても内容を特定できる句にする（`japanese-tech-writing`「見出しの付け方」）
- 見出しに絵文字を入れるので、アンカーの `id` は見出しの文字列から作らず、ソースに明示する（`## 🧭 サマリ {#summary}`）

**この節は公開する報告 HTML の見た目の規則であり、文体は変えない。**
文は `japanese-tech-writing` に従って書き、絵文字を文の途中に挟んで感情や強調を足さない。強調は「演出の抑制」のとおり文の順序と構造で行う。
チャットの会話文の口調の規則（`~/.claude/rules/conversation-tone.md` のギャル口調）とは別物である。あちらは会話文だけに適用し、成果物には適用しない。
リポジトリ内の docs と GitLab の本文に絵文字を使うかは、この節では定めない。

## ツールチップは固定配置の 1 個で作る

`::after` の絶対配置は、**祖先に `overflow` があると切られる**。
`.tbl-wrap { overflow-x: auto }` の中のリンクや、図の `<svg>` の中のノードでは、吹き出しが枠内で途切れて読めなくなる。

`body` 直下に `position: fixed` の要素を 1 個だけ置き、JS で位置を計算して動かす。
これなら overflow にも stacking context にも影響されず、SVG の要素にも同じ仕組みで付けられる（`::after` は SVG に効かない）。

実装で外せない点が 3 つある。

- **消すのは `pointerout` で、`relatedTarget` を見て判定する。** 「`pointerover` で対象外の要素を見たら消す」と書くと、子要素をまたぐたびに消えて点滅する。ページが動いている間（smooth scroll の途中など）はとくに顕著に出る
- **スクロールでは消さず、追従させる。** 消す実装は、表の中で少し動かしただけで吹き出しが飛ぶ
- **ビューポートからはみ出す側で反転する。** 下に出ないときは上へ、右にはみ出すときは左端へ寄せる

### タッチとキーボードで出す

ホバーの実装だけでは、スマートフォンとキーボードの読者に内容が届かない。
2026-10-13 に mypub へ公開した文書は、略語を `<abbr title>` だけで書いていたため、スマートフォンで正式名称を出せなかった。

経路ごとに使うイベントを分ける。

| 経路 | 出すとき | 消すとき |
|---|---|---|
| マウス | `pointerover`（`pointerType` が `mouse` のときだけ） | `pointerout` |
| タッチ、ペン | `pointerdown` と `pointerup` で判定したタップ | 同じ語をもう一度タップ、または語の外をタップ |
| キーボード | `focusin`（対象に `tabindex="0"` を付ける） | `focusout`、`Escape` |

実装で外せない点は次のとおりである。

- **`abbr` の `title` は JS で `data-tip` へ移し、`title` を消す。** 残すと、PC ではブラウザのツールチップと自前のツールチップが二重に出る。HTML には `title` のまま書くので、JS が動かない環境でもホバーの表示は残る
- **タップの判定に `click` を使わない。** iOS の Safari は、`abbr` や `span` のような対話要素でない要素に、`document` へ委譲した `click` を届けないことがある（MDN の click イベントのページにある Safari Mobile の注記）。`pointerdown` と `pointerup` はどの要素でも届く
- **指が動いたらタップとみなさない。** `pointerdown` の座標を覚え、`pointerup` までに 10px を超えて動いていたら何もしない。これが無いと、語の上からスクロールを始めただけで吹き出しが出る
- **`pointerover` はマウスに限る。** タッチでも `pointerover` は発火するので、限らないとタップの判定と二重に動き、出した直後に消える
- **タップの直後の `focusin` と `focusout` を無視する。** タッチでもタップの後にフォーカスが移る。タップした時刻を覚え、700ms 以内のフォーカスのイベントは捨てる

**スクリーンショットではこの不具合を検出できない。**
ホバーもタップもしない静止画には、ツールチップが出るかどうかが写らない。
公開の前に、タッチを有効にしたブラウザのコンテキストでタップして確かめる。
playwright-core なら次の形になる。

```js
const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
const page = await ctx.newPage();
await page.goto(url);
await page.locator('abbr').first().tap();
const shown = await page.evaluate(() => {
  const b = document.getElementById('tipbox'), r = b.getBoundingClientRect();
  return b.classList.contains('on') && r.left >= 0 && r.right <= innerWidth && r.top >= 0 && r.bottom <= innerHeight;
});
```

確かめるのは、タップで出ること、同じ語のタップと語の外のタップで消えること、吹き出しがビューポートに収まることである。
配信先が iframe で包む場合（mypub の外枠ページなど）は、iframe の中でも同じ確認をする。
エミュレーションで確かめられるのは Chromium の挙動までで、実機の iOS Safari での確認の代わりにはならない。

## ツールチップの実装スニペット

```html
<!-- 略語: セマンティックな abbr。JS が title を data-tip へ移し、tabindex を付ける -->
本システムは <abbr title="Merge Request">MR</abbr> を GitLab で管理する。

<!-- 注釈・ソース場所: data-tip 方式 -->
サイトの保存は
<span class="tip" tabindex="0"
      data-tip="src/adapter/site_repository.ts が担当 (commit eabd21f)">
  リポジトリ層
</span>
が受け持つ。
```

```css
abbr[title], abbr[data-tip] { text-decoration: underline dotted; text-underline-offset: 2px; cursor: help; }
[data-tip]:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }

.tip {
  position: relative;
  border-bottom: 1px dotted currentColor;
  cursor: help;
}
.tip:focus { outline: 2px solid var(--accent); outline-offset: 2px; }

/* 吹き出しの実体は body 直下に 1 個だけ置く（overflow に切られない） */
#tipbox {
  position: fixed; z-index: 9999;
  max-width: min(88vw, 34rem);
  padding: .55rem .75rem; border-radius: 4px;
  background: var(--tip-bg); color: var(--tip-fg);
  font-size: 12px; line-height: 1.7;
  white-space: pre-wrap;          /* 複数行の注釈やコード片を入れられる */
  box-shadow: 0 4px 16px rgba(0,0,0,.32);
  left: 0; top: 0;                /* 位置は transform で動かす */
  pointer-events: none; opacity: 0; visibility: hidden;
}
#tipbox.on { opacity: 1; visibility: visible; }
svg [data-tip] { cursor: help; }
```

```js
(() => {
  // title 属性のツールチップはマウスのホバーでしか出ない。title を data-tip へ移し、タップとキーボードでも出す
  for (const el of document.querySelectorAll('abbr[title]')) {
    el.dataset.tip = el.title;
    el.removeAttribute('title');
    el.tabIndex = 0;
  }
  const box = document.createElement('div');
  box.id = 'tipbox';
  box.setAttribute('role', 'tooltip');
  document.body.appendChild(box);
  let current = null, down = null, lastTouch = 0;
  const place = el => {
    const r = el.getBoundingClientRect(), b = box.getBoundingClientRect(), m = 8;
    let top = r.bottom + 6;
    if (top + b.height > innerHeight - m) top = r.top - b.height - 6;
    if (top < m) top = m;
    const left = Math.max(m, Math.min(r.left, innerWidth - b.width - m));
    box.style.transform = `translate(${Math.round(left)}px,${Math.round(top)}px)`;
  };
  const show = el => {
    current?.removeAttribute('aria-describedby');
    current = el;
    box.textContent = el.dataset.tip;
    el.setAttribute('aria-describedby', 'tipbox');
    box.classList.add('on');
    place(el);
  };
  const hide = () => {
    current?.removeAttribute('aria-describedby');
    current = null;
    box.classList.remove('on');
  };
  const tipOf = t => t?.closest?.('[data-tip]');
  // マウス: ホバーで出す。タッチの pointerover はここで受けない（直後のタップ判定と二重になる）
  document.addEventListener('pointerover', e => {
    if (e.pointerType !== 'mouse') return;
    const el = tipOf(e.target);
    if (el && el !== current) show(el);
  }, true);
  document.addEventListener('pointerout', e => {
    if (e.pointerType !== 'mouse' || !current) return;
    const to = tipOf(e.relatedTarget);
    if (to === current) return;
    to ? show(to) : hide();
  }, true);
  // タッチとペン: 指を動かさずに離したときだけタップとみなす。click は iOS で abbr や span に届かないことがあるので使わない
  document.addEventListener('pointerdown', e => {
    down = e.pointerType === 'mouse' ? null : { x: e.clientX, y: e.clientY };
  }, true);
  document.addEventListener('pointerup', e => {
    if (e.pointerType === 'mouse' || !down) return;
    const moved = Math.hypot(e.clientX - down.x, e.clientY - down.y) > 10;
    down = null;
    if (moved) return;
    lastTouch = Date.now();
    const el = tipOf(e.target);
    if (!el) hide();
    else if (el === current) hide();
    else show(el);
  }, true);
  // キーボード: フォーカスで出す。タップの直後に来る focusin は、タップ判定の結果を上書きしないよう無視する
  document.addEventListener('focusin', e => {
    if (Date.now() - lastTouch < 700) return;
    const el = tipOf(e.target);
    if (el) show(el);
  });
  document.addEventListener('focusout', e => {
    if (Date.now() - lastTouch < 700) return;
    if (tipOf(e.target) === current) hide();
  });
  document.addEventListener('keydown', e => { if (e.key === 'Escape') hide(); });
  addEventListener('scroll', () => current && place(current), true);
  addEventListener('resize', () => current && place(current));
})();
```

## 図

公開する報告と調査レポートには、図を適宜置く（2026-11-06 のユーザーのレビュー指摘）。
手書きのインライン SVG で描き、作法（ページの CSS 変数を SVG のクラスから参照する、1 図 1 主張、矢印のラベル、marker id の一意化、はみ出しの確認）は `svg-diagram-authoring` に従う。
改修の報告では、2026-11-06 の報告で描いた次の 3 種をまず検討する。

| 図の型 | 主張の例 |
|---|---|
| データの流れの改修前後 | 改修後は、worker ごとの値が 2 つのデータの流れで収集先に届く |
| issue と MR の依存と merge の順 | ある MR は先の 3 本を前提にし、その上に積んだ 1 本は未 merge である |
| 時間軸 | 外から書き込める状態が、あるデプロイから設定の反映まで約 15 時間続いた |

- 図は `<figure class="fig">` の中の `overflow-x: auto` の容器に入れる。幅 999px 以下では `svg` に `min-width` を与え、容器の中で横スクロールさせる（文字が縮んで読めなくなるのを防ぐ）
- `svg` の中に色の値、`<style>`、`<script>` を書かない。色はクラスから CSS 変数で取る

### mermaid

配信先が mermaid をネイティブに描く場合（Claude Artifact など）でも、次の 2 点は自分で押さえる。

- **テーマを図の側で固定する。** 閲覧側のダーク指定でホストがダークテーマを選ぶと、明色の `classDef` に明色の文字が乗って読めなくなる。各図の先頭に `%%{init: {"theme":"base","themeVariables":{…}}}%%` を置き、配色を明示する（図の枠にも明色の地を敷く）
- **縮小させない。** mermaid は svg に `max-width` を付けるため、本文カラムより広い図は縮小され、16px の文字が 10px 相当まで潰れる。描画後に `svg.style.width = viewBox.width + 'px'; svg.style.maxWidth = 'none'` を当て、枠側（`overflow-x: auto`）を横スクロールさせる。図を本文より広く取る指定は「レイアウト」節

**書体を `themeVariables` で指定しない。** 採寸と描画で解決結果がずれると、ノードのラベルが枠から欠ける。既定のまま使う。

ノードに注釈を付けるなら、描画後の svg を走査してラベル文字列から引き当て、`data-tip` を配る。
flowchart と classDiagram は `g.node`、sequenceDiagram は `text.actor` が対象になる。
描画完了の時点が読めないので、`MutationObserver` と段階的なタイマーを併用する。

## 素性ヘッダ/フッターの雛形

項目の定義は `tech-doc-authoring` の「素性と鮮度」に従う。ここではその HTML 表現だけを示す。
素性を置くのはリポジトリの外へ出る一回性の文書だけで、リポジトリ内の docs を HTML で書く場合は置かない。

```html
<!-- ヘッダ: 冒頭に置く -->
<dl class="doc-meta">
  <dt>リポジトリ</dt><dd>example/app</dd>
  <dt>ブランチ</dt><dd>develop</dd>
  <dt>コミット</dt>
  <dd><a href="https://gitlab.example.com/example/app/-/tree/eabd21f...">eabd21f</a></dd>
  <dt>調査日付</dt><dd><time datetime="2026-07-05">2026-07-05</time></dd>
</dl>

<!-- フッター: 巻末に素性を再掲 -->
<footer class="doc-meta">
  <p>example/app @ eabd21f (branch: develop) / 調査日 2026-07-05</p>
</footer>
```

`<dl class="doc-meta">` に **「対象読者」の欄を作らない**（`tech-doc-authoring`「想定読者を決めてから書く」）。
姉妹編や関連文書への導線は `<dt>関連文書</dt>` に置く。

コード行への固定リンクは、GitLab なら `https://<GitLab のホスト>/<namespace>/<repo>/-/blob/<long-commit>/<path>#L<line>`、GitHub なら `https://github.com/<owner>/<repo>/blob/<long-commit>/<path>#L<line>` の形にする。

## 表示をブラウザで確かめる

カード、目次の追随、折りたたみ、図のはみ出しは、HTML の構造の検査（`html-doc-build`「検証スニペット」）では確かめられない。
公開する報告では、次の 2 つの検査を通してから公開する。
2026-11-06 の報告で使った検査から、文書に固有の値を除いたものを `references/` に置いた。

`references/check_report.py`（静的な検査。`python3 -I check_report.py report.html`）が見るもの。

- タグの対応、`id` の重複、ページ内リンクの到達先、未展開のプレースホルダ、バイト数の上限
- `details` に `open` 属性が無いこと（目次の `details` も HTML では閉じ、JS が幅で開く）
- 判定のピルが絵文字、文字、class の組でそろっていること
- 本文の h2 と h3 がすべて目次に載っていること
- `svg` の marker の参照が同じ `svg` の中で閉じ、`svg` の中に色の値と `style` と `script` が無いこと
- コードブロック（`pre > code`）がすべて `language-*` の class を持ち、`text` 以外は着色の `span` を持つこと

`references/render_check.mjs`（headless Chromium。`node render_check.mjs report.html shots`）が、幅 1280px と 390px、ライトとダークの 4 通りで見るもの。

- body の横スクロールが 0 であること（`overflow-x` の容器の中の要素は数えない）
- SVG の `text` が viewBox からも、その文字を囲む最小の `rect` からもはみ出さず、`text` どうしが重ならないこと
- `details.fold` が閉じていること。目次が幅 1280px で開き、幅 390px で閉じていること
- 目次の先頭、中ほど、末尾のリンクを押すと見出しが上端の近くへ移動し、その項目がハイライトされること。幅 390px では押した後に目次が閉じること
- スクロールだけでハイライトが変わること
- ページ地とカード地の色が違うこと
- 幅 390px で `abbr` をタップするとツールチップが出てビューポートに収まり、もう一度のタップで消えること（「タッチとキーボードで出す」）
- `pageerror` が無いこと

`render_check.mjs` は全体、先頭、図ごとのスクリーンショットを保存する。
ダークで図の色が沈んでいないか、カードの区切りが見えるかは、スクリーンショットを目視して確かめる。
playwright-core と chromium の場所は環境変数 `PLAYWRIGHT_CORE` と `CHROME` で渡す（既定はこの host の `~/.cache/tuishot/node_modules/playwright-core/index.mjs` と `~/.cache/ms-playwright/chromium-1234/chrome-linux64/chrome`、2026-11-06 時点）。

雛形は `references/report-template.html`（CSS と JS の一式）と `references/gen_report.py`（Markdown のソースから HTML を作る生成器。`uv run --quiet --no-project --with markdown --with pygments python gen_report.py src.md report.html`）である。
生成器は、見出しの `{#id}`、判定の `{{J:ok}}`、折りたたみの `:::fold 見出し`、囲みの `:::warn 見出し` と `:::note 見出し`、図の `{{FIG:name}}` を展開し、フェンスのコードを着色し、h2 ごとにカードで包み、目次を作る。
issue、MR、permalink へのリンクの展開は文書ごとに足す。

## 公開前チェックリスト

`tech-doc-authoring` のチェックリストを通したうえで、HTML 固有の次を確認する。

- [ ] 略語は `<abbr title>`、それ以外の注釈は `data-tip` 方式に統一し、`abbr` の `title` も JS で固定配置のツールチップへ乗せた
- [ ] ツールチップは `body` 直下の固定配置 1 個で、表と図の overflow に切られない
- [ ] 図はテーマを固定し、縮小されず実寸で描かれる
- [ ] ツールチップはホバー、フォーカス、タップの 3 経路で表示され、重要情報は本文/用語集にも残した
- [ ] タッチを有効にしたブラウザのコンテキスト（幅 390px）で語をタップし、ツールチップが出てビューポートに収まることを確かめた
- [ ] 素性ヘッダと巻末フッターを HTML 雛形の形で置いた（「対象読者」欄は作らない）
- [ ] 自己完結（CSS/JS インライン・外部依存なし）である
- [ ] ダーク/ライト両対応（媒体トグルと OS 設定の 2 経路）である
- [ ] コードブロックはすべてフェンスの言語名で Pygments ハイライトし、light と dark の両方で全トークンが読める
- [ ] 本文カラムは 880px 前後で、図・表・コードだけが段いっぱいに広がる
- [ ] body の横スクロールがゼロで、広い要素だけが自身のコンテナ内で横スクロールする
- [ ] 表に `min-width` と `nowrap` を置いていない
- [ ] 公開する報告なら、章をカードで区切り、目次を左に追随させて現在の章をハイライトした（幅 999px 以下では上部の閉じた目次）
- [ ] 判定を絵文字と文字と class の 3 重で表し、絵文字は `aria-hidden` にした。文の途中に絵文字を挟んでいない
- [ ] 重要度の低い項目だけを `<details>` に畳んで既定で閉じた。サマリ、一覧、判定の表、残作業、決めてほしいことは開いたまま置いた
- [ ] `check_report.py` と `render_check.mjs` を通し、4 通りのスクリーンショットを目視した
