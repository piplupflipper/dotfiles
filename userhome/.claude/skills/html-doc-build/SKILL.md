---
name: html-doc-build
description: 実コードを引用する技術 HTML 文書を「生成スクリプト + テンプレート」で組み立てる手順。章分割 SPA（単一 HTML）、実ソースからの抜粋埋め込み（無改変・行番号・commit 固定 permalink・内容アンカーによる範囲指定）、mermaid の実パース検証、Pygments ハイライトの CSS 変数化、light/dark と媒体側テーマトグルの両立、1 スクリプトで複数文書を作る分割構成、既存の生成物からビルド入力を復元する逆変換、公開前の機械検証を定める。文書の作り方は tech-doc-authoring、HTML 固有の作法は html-authoring、文章規範は japanese-tech-writing に委譲する。コード引用の多い調査レポート・解説を HTML で作る/改修するときに使う。
---

# 技術 HTML 文書のビルド

`tech-doc-authoring`（文書の作り方）と `html-authoring`（HTML 固有の作法）を満たす HTML を、**手で書かずに生成する**ための手順。
コード引用が多い文書ほど効く。行番号のずれ・引用の改変・permalink の張り忘れを、レビューではなくビルドで防ぐのが狙い。

雛形は `template/`（`gen_doc.py` + `template.html`）にある。作業ディレクトリへコピーして上部の設定を埋めれば動く。

このディレクトリに `local/` があれば、その中の md も読み、本文の規範に加えて従う。
`local/` は環境ごとの補足（所属組織の規約や実例）で、本文と食い違うときは `local/` を優先する。

## いつ使うか

- コードベースの調査結果を、実ソース抜粋つきの HTML 文書にして公開する
- 既存の公開 HTML に章分割・ハイライト・レスポンシブ改修を入れる
- 章数が多い（節が 10 を超える）長文で、1 枚スクロールが辛くなってきた

## いつ使わないか

- 抜粋が数個で節も少ない短い文書（テンプレを起こす手間が上回る。素の HTML を直書きする）
- モデル定義から図を生成する用途（専用の生成器を使う）

## 原則: テンプレートは線形、構造化は生成側

`template.html` は **h2 が並ぶだけの 1 枚の文書**として書く。
章分割・ナビ・ハイライト・スタイル定義は `gen_doc.py` が組み立てる。

こうすると、節の追加は本文へ h2 を足して章マップに 1 行入れるだけで済む。
逆に `<article>` を手で埋め込むと、節の移動のたびに開始/終了タグの対応を人が管理することになる。

## 手順

### 1. コピーして設定を埋める

```bash
cp ~/.claude/skills/html-doc-build/template/{gen_doc.py,template.html} <scratchpad>/
```

`gen_doc.py` の上部の設定だけを触る。

| 設定 | 中身 |
|---|---|
| `PERMALINK` | permalink の URL の形。既定は GitLab 形式で、`https://gitlab.example.com` をホストに差し替える。GitHub 形式はコメントにある |
| `REPOS` | 短縮キー → (`namespace/repo`, ローカルパス, **long commit**)。permalink の基準になる |
| `SNIPPETS` | key → (repo, path, **開始行アンカー**, **終了行アンカー**, キャプション) |
| `CHAPTERS` | 章 → 含める h2 id 列。`__head__` は最初の h2 より前 |

`git rev-parse HEAD` の long hash を使う。短縮 hash のリンクは将来壊れる。

### 2. 抜粋は行番号ではなく内容アンカーで指定する

`SNIPPETS` に書くのは行番号ではなく、**開始行と終了行に含まれる文字列**である。

```python
"promote": ("P", f"{SRC}/promotion.py", "    async def promote(", 'return f"s3://{bucket}/{final_key}"', "staging から確定置場への昇格"),
```

- 開始アンカーが 0 件または 2 件以上ならビルドが落ちる（一意でない指定を許さない）
- 終了アンカーは開始行より**後**を探す。`"2:pattern"` と書けば N 個目の一致を選べる（`"""` や `return "dlq"` のように同じ行が複数回出るとき）
- 行番号は生成時に解決され、permalink（`#L20-71`）と gutter の両方に反映される

行番号を直書きすると、リポジトリが 1 コミット進んだだけで範囲が静かにずれ、**別のコードを引用したまま気づかない**。
実際にこの方式へ切り替えた回に、基準コミットが動いていて writer の抜粋が別物になる寸前だった。

抜粋は**意味のある単位**で切る（関数まるごと、SQL 定数まるごと、docstring を含む）。
docstring に設計意図が書いてあるコードベースでは、docstring ごと引用すると本文の説明が短くて済む。

### 3. 本文を書く

`tech-doc-authoring` と `html-authoring` の作法に従う。本文中では `{{SNIP:key}}` を置くだけでよい。
とくに**表のセルに未定義語を残さない**（`tech-doc-authoring`「表・箇条書きも本文と同じ水準で書く」）。テンプレートの表は圧縮表現になりやすく、生成後の HTML を読み返しても図表として視野の外に落ちる。
図表は `.tbl-wrap` / `.flow` / `.cards` / `.callout`（`warn` / `bad` / `ok`）を使う。

**節番号と目次は手で書かない。**

| 書くもの | 生成されるもの |
|---|---|
| `<h2 id="wire">入口の契約<a class="anchor" href="#wire">#</a></h2>` | 出現順に `2. 入口の契約` と採番される |
| `<a href="#wire">§</a>` | `§2` に埋まる。参照先が存在しなければビルドが落ちる |
| `{{TOC}}` | 採番済みの目次 `<ol>` |

節を足す・順番を変える・章をまたいで動かす、のいずれでも番号と目次と相互参照が自動で揃う。
採番しない節（サマリなど）は `UNNUMBERED_SECTIONS` に入れる。

### 4. ビルドして検証する

```bash
uv run --quiet --with pygments python gen_doc.py
```

出力は 2 つ。

- `<name>.html` — 単体で配信する完全な HTML
- `<name>.artifact.html` — Artifact 用（`<!DOCTYPE>` / `<html>` / `<head>` / `<body>` を外し `<title>` と `<style>` は残す）

公開前に必ず機械検証する（後述の「検証スニペット」）。

### 5. 公開する

公開先へ投入する。Artifact には `<name>.artifact.html` を使う。投入の手順は公開先ごとに持つ。

## 章分割 SPA の作り

`gen_doc.py` の `build_spa()` が、`<h2 id="...">` 単位で本文を割って章 `<article>` に詰め、章ナビと切替 JS を付ける。

- **既存のアンカーを壊さない**。`#section-id` のハッシュから所属章を引いて、章を開いてからスクロールする。本文中の相互リンクも目次もそのまま動く
- 章 id 自体（`#ops` など）でも開ける
- 章ナビは広い画面で左サイド（sticky）、900px 以下で画面下のピル型バー
- 章末に前後ボタンを置く。最初と最後は `disabled`
- 全 h2 をどれかの章に入れないとビルドが落ちる（節の入れ忘れ防止）

章の粒度は **1 章 = 2〜4 節**が目安。1 節 1 章にすると切替が多すぎ、5 節を超えると 1 枚スクロールと変わらなくなる。

## 章分割 SPA に図を載せるとき

**非表示の章を `display: none` で隠すと、mermaid が図の座標を NaN で描く。**
`<g transform="translate(undefined, NaN)">` がコンソールに並び、エッジのラベルが飛ぶ。
テキストの採寸ができない要素の中では、描画エンジンが座標を決められないためである。

採寸だけは通し、描画だけを止める。

```css
main { position: relative; }
.page { position: absolute; top: 0; left: 0; width: 100%;
        height: 0; overflow: hidden; visibility: hidden; }
.page.on { position: static; height: auto; overflow: visible; visibility: visible; }
```

読み上げと Tab 移動を止めるため、非表示の章には `aria-hidden` と `inert` を付け外しする。

## mermaid は実際にパースして検証する

図の構文エラーは、目視でも HTMLParser 検証でも見つからない。
**ブラウザに mermaid を読ませて `mermaid.parse()` を全図に回す**のが唯一確実な検証である。

```bash
curl -sS -o mermaid.min.js https://cdnjs.cloudflare.com/ajax/libs/mermaid/<version>/mermaid.min.js
# 生成 HTML から <pre class="mermaid"> を抜き、textContent 相当（unescape 1 回）にして parse させる
```

版番号は憶測で書かない。`https://api.cdnjs.com/libraries/mermaid?fields=version` で実在を確かめる（存在しない版は 404 になり、フォールバックが黙って効かなくなる）。

この検証で実際に見つかった不具合が 2 つある。

| 症状 | 原因 |
|---|---|
| `classDiagram` が `Parse error on line 30` | 生成器が escape する前提の文字列に、実体参照（`&lt;\|--`）を手で書いていた。**二重 escape** で `<\|--` が文字列として出ていた |
| 図の本文に `<span class="s">` が混ざる | 一文一行の正規表現 `<p([^>]*)>` が **`<pre>` にも当たっていた**。`<p(?![a-zA-Z])` で塞ぐ |

図の定義は素の mermaid として保持し、HTML へ入れる直前に 1 回だけ escape する。
既に実体参照で書かれている可能性があるなら、`unescape` してから `escape` すると取り違えない。

## シンタックスハイライト

Pygments を `nowrap=True` で使い、行番号 gutter は自前で前置する。

- **複数行トークン（docstring 等）でも Pygments は行ごとに span を割る**ので、出力を改行で split して gutter を差し込んでも span が壊れない。これは実測で確認済み
- 空白トークン `<span class="w"> </span>` は色を持たないので中身へ畳む（実測で約 4KB 減）
- スタイルは light=`default` / dark=`github-dark`

### スタイルシートは CSS 変数へ逃がす

2 テーマぶんの `get_style_defs()` を丸ごと貼ると **21KB** 増える。
出現したトークンクラスだけに絞り、色を `--t-<class>` 変数にしてテーマごとに変数だけ差し替えると **3.7KB** に収まる（実測）。
太字・斜体は light 側の指定を両テーマ共通で使う（テーマ間で強調の付け方はほぼ同じで、分ける価値がない）。
そのテーマに色の指定が無いクラスは `inherit` にし、もう一方のテーマの色を借りない。
`default` は `p`（括弧）や `n`（名前）に色を持たないので、dark の色を借りると明るい色が light の地に乗って読めなくなる（2026-11-09 に `html-authoring` の生成器で確認）。

## テーマ 2 系統への対応

閲覧側のテーマ指定は 2 経路ある。**両方に効かせないと、媒体のトグルが無視されるか、OS 設定が勝ってしまう**。

```css
:root { /* light を既定に */ }
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) { /* OS が dark。ただし明示 light トグルには負ける */ }
}
:root[data-theme="dark"] { /* 媒体のトグル。media query より後に置いて勝たせる */ }
:root[data-theme="light"] { }
```

Claude Artifact は root に `data-theme` を打つので、`prefers-color-scheme` だけだとトグルが効かない。
`:not([data-theme="light"])` を挟むのが要点で、これが無いと「OS dark + 手動 light」で読めなくなる。

## 本文を章ごとのモジュールに分ける

1 つの巨大な f-string に全章を入れると、複数人（または複数エージェント）で同時に書き直せない。
**共通ヘルパーと章を分け、章は `body()` を返す関数にする。**

```
common.py          ヘルパー（p / pre / fig / src / req / t / fold）、CSS、目次、用語集の機構
glossary.py        用語集の単一ソース
chapters/ch_*.py   1 章 1 ファイル。def body() -> str: return f"..."
build.py           ORDER の順に body() を呼んで連結し、後処理して書き出す
```

- **図番号は呼出順で決まる**ので、章の評価順を `ORDER` で固定する。import 時に評価すると順序が import 文に依存して壊れる
- 章ファイルの担当を分ければ、同じ作業ツリーを共有しても衝突しない（`opus-delegation`）
- ただし**ビルドは共有される**。誰かの編集途中は `python3 build.py` が落ちるので、章単体で評価する手順（`python3 -c "import chapters.ch_x as m; m.body()"`）を用意しておく

**f-string の中の表に `{変数}` を直接書かない。** `p("...{x}...".format(x=...))` の形に慣れると、HTML の表のセルでも同じ書き方をして `NameError` になる。表の中では `{t("Sensor")}` のように式をそのまま書く。

## 用語集を単一ソースにして、本文からは関数で呼ぶ

用語集を本文と別に手で書くと、片方だけ直って食い違う。
**辞書を 1 つ持ち、本文からは `t("<語>")` で引く。辞書に無い語を渡したらビルドを落とす。**

```python
GLOSSARY = {"kafka": {"offset": ("Kafka", "<短い説明>", "<長い説明>"), ...}, ...}

def t(term, label=None):
    if term not in FLAT:
        raise KeyError(f"用語集に無い語: {term}")
    ...
```

用語集の表そのものもこの辞書から生成する。表の形（語 / 出自 / 意味の 3 列）は `tech-doc-authoring`、本文側のリンクとツールチップの作り方は `html-authoring` にある。

分担して書くときは、**書き手に辞書を触らせない。** 足したい語は `need-terms-<担当>.md` へ書かせ、まとめる側が 1 回で辞書へ入れる。同じファイルへの同時追記は消える。

## 規範違反を機械で拾う

文体の規範は、書いた本人には見えない。生成した HTML に対して当てる検査を用意する。

- **禁じた定型の正規表現**（`japanese-tech-writing` の「LLM っぽい表現の禁止」から拾う）。`code` と `pre` とツールチップの中は外してから当てる
- **段落の 1 文目の否定**。`<p>` ごとにタグを外し、最初の句点までが「でもない」「ではない」で終わるものを拾う（`japanese-tech-writing`「否定文で段落を始める型」）。行単位の正規表現では段落の先頭か途中かを区別できない
- **引用した節名は検査から外す**。他文書の節名「変えないもの」を引くと「変えない」の検査に当たるので、引用の文字列を除いてから当てる
- **用語のリンク漏れ**。用語集の語が地の文に出ているのに 1 度もリンクになっていないものを数える
- **未解決のプレースホルダ**（`__IMG_*` など）が残っていないか
- **permalink のコミットが 1 つに揃っているか**（`grep -o 'blob/[0-9a-f]*' | sort -u` が 1 行）

検査は本文の検査であって、`p()` に渡す前の Python 文字列ではなく**出力 HTML に当てる**。
生成の途中で語がリンクに変わるので、ソース側を見ても実際の出力と一致しない。

## サイズと公開先の制約

公開先によっては、一定のバイト数（たとえば 200,000 バイト）を超えると読み戻せなくなる。
生成器側で効く削減は 2 つで、**Pygments CSS の変数化**と**空白トークン `.w` の畳み込み**（前節）。
それでも超えるなら抜粋の行範囲を絞る。

**説明を厚くする改訂では、本文そのものより仕掛けが先に膨らむ。**
用語のツールチップを全出現に付ける、一文一行を span で包む、といった 1 箇所あたり数十バイトの仕掛けは、箇所数が数百になると本文の削減では取り返せない。
ツールチップを全出現に持たせない形は `html-authoring`「中身を各出現に持たせない」にある。

## 1 つの生成器で 2 本作る

文書を分割するかどうかの判断は `tech-doc-authoring`「文書を分割する / 統合する」に従う（基準は読者の役割）。
ここでは組み立て側の手順だけを示す。

- **`DOCS = {"a": {...}, "b": {...}}`** に body ファイル名・出力 stem・title・`CHAPTERS`・side-foot を持たせ、`SNIPPETS` と `REPOS` は共有する。抜粋の重複定義を避けられ、基準コミットの載せ替えが 1 か所で済む
- `build()` の冒頭で `USED_TOKEN_CLASSES` をリセットする。文書ごとに出現するトークンが違うので、共有したままだと使わない CSS が混ざる

## 既存の生成物からビルド入力を復元する

`gen_doc.py` を失った状態で公開済み HTML だけが残っている場合、生成の逆変換で入力を作り直せる。手で書き戻すより速く、確実である。

1. `<article class="page">` を剥がして h2 セクション列に戻し、`page-nav` を落とす
2. `<figure class="code">` を `{{SNIP:key}}` へ置換し、`figcaption` の `path:start-end` と permalink のコミットを控える
3. 控えた範囲で**旧コミットの実ファイル**を `git show <old>:<path>` で開き、先頭行と末尾行の文字列を取り出す。これが内容アンカーになる
4. h2 の採番（`<h2 id="x">3. `）を落とし、`§3` を `§` へ、目次 `<nav class="toc">` を `{{TOC}}` へ戻す
5. アンカーを**現行ファイル**に対して解決し直す。開始が一意に当たらない/長さが大きく変わるものだけ手で直す

終了アンカーが複数回現れる場合は、旧範囲の行数に最も近い出現を選ぶと当たる（`return "dlq"` や `"""` のように何度も出る行で必要になる）。
この方式なら、`vN/` 廃止のようにパスが変わった引用もアンカーだけで追随できる。

## 検証スニペット

公開前に構造を機械で確かめる。目視より速く、確実。

```python
from html.parser import HTMLParser
# 未閉じタグ / ID 重複 / '#' リンクの到達先 / 章と節の対応 / footer の位置を検査する
```

見るのは 5 点。

1. 未閉じ・不一致タグがないか
2. `id` の重複がないか（章 id `page-x` と節 id `x` は別物にする）
3. `href="#..."` の全リンクに対応する `id` があるか
4. 章 → 節の対応が意図どおりか
5. `<footer>` が最終章に入っているか


公開前の構造検証はここまで。公開の手順と公開後の read-back は公開先の手順に従う。

**ブラウザでの表示確認は別**。JS の挙動やレイアウト崩れはこの検証では分からないので、必要なら headless ブラウザで撮る（`html-authoring` の `render_check.mjs`）か、ユーザーに開いてもらう。報告時に「表示確認はしていない」と明示する。

## チェックリスト

- [ ] permalink の基準は long commit（`git rev-parse HEAD`）。**着手時ではなくビルド直前の HEAD** を使う
- [ ] 抜粋は実ファイルから読んだ（手写ししていない）／範囲は行番号でなく内容アンカーで指定した
- [ ] 節番号・目次・相互参照を手書きしていない（生成に任せた）
- [ ] 全 h2 が章マップに入っている／章あたり 2〜4 節
- [ ] 既存アンカーが章をまたいで解決する
- [ ] `prefers-color-scheme` と `:root[data-theme]` の両方でテーマが効く
- [ ] 表のレイアウト（`min-width` と `nowrap` を置かない）が `html-authoring` に沿っている
- [ ] mermaid を含むなら、全図を `mermaid.parse()` に通した／非表示の章を `display:none` で隠していない
- [ ] 外部 CDN の版番号が実在することを確かめた
- [ ] HTMLParser 検証 5 点が通った
- [ ] 公開先の手順にチェックリスト（サイズ・投入経路・read-back）があれば、それも通した
- [ ] 改訂なら、過去の「YYYY-MM-DD 追記」を地の文へ統合した（`tech-doc-authoring`）
- [ ] `tech-doc-authoring` のチェックリスト（想定読者・語の開き方・表のセル・出典・素性ヘッダ・用語集）も通した
- [ ] `html-authoring` のチェックリスト（abbr / ツールチップ・自己完結・テーマ・レスポンシブ）も通した

## 関連

- `tech-doc-authoring` — 文書の作り方（想定読者・語の開き方・出典・素性ヘッダ・用語集・改訂・分割）。本スキルはその**組み立て方**を担う
- `html-authoring` — HTML 形式に固有の作法（abbr / ツールチップ・自己完結・テーマ・レスポンシブ・雛形）
- `japanese-tech-writing` — 文章規範
