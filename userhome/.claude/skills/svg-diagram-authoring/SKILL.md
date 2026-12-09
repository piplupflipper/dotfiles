---
name: svg-diagram-authoring
description: 技術ドキュメント（HTML、Artifact）と GitLab の issue、MR に載せる構成図・経路図・時間軸・状態遷移・対比図を、ライブラリを使わず手書きのインライン SVG で描く作法。ページの CSS 変数を SVG のクラスから参照してライト/ダーク両対応にし、1 図 1 主張、矢印にラベル、領域の破線枠、意味を持つ色（採用/不採用/注意/未記載）、箱と文字の寸法の目安、marker id の一意化、headless Chrome での重なり確認を定める。13 種の型のテンプレート SVG と CSS 一式と、GitLab に貼る単体の .svg への変換スクリプトを同梱する。レビュー文書・解説・設計メモに図を多く入れるとき、mermaid の自動配置では配置や色を制御できないとき、CDN に依存できない公開先に出すときに使う。文書の作り方は tech-doc-authoring、HTML 一般は html-authoring、公開は公開先の手順または Artifact に委譲する。
---

# 手書きインライン SVG で図を描く

技術ドキュメントの図を、描画ライブラリも mermaid も使わず、`<svg>` の `rect`、`path`、`line`、`circle`、`text` だけで描くときの作法を定める。
図の型を集めたテンプレート（`local/templates.html`）は環境ごとに置き、このリポジトリには同梱しない。

このディレクトリに `local/` があれば、その中の md も読み、本文の規範に加えて従う。
`local/` は環境ごとの補足（所属組織の規約や実例）で、本文と食い違うときは `local/` を優先する。

## いつ使うか

- レビュー、解説、設計メモに図を多く入れたい。構成図、データの経路、時間軸（RPO/RTO、ハートビート）、状態遷移、旧案と新案の対比、手順の段階
- mermaid の自動配置では「この箱をこの領域の中に置く」「この矢印だけ太く」「無いものを点線で描く」が制御できない
- 公開先が CDN を許さない、または自己完結を求める（社内の HTML 公開サービス、Artifact、オフライン）
- ライト/ダークの両テーマで、図だけ色が沈む・白地に白文字になる事故を避けたい
- GitLab の issue と MR に、mermaid では読みにくい図を貼りたい（「GitLab の issue と MR に貼る」）

## いつ使わないか

- ER 図、クラス図のようにノード数が多く自動配置に任せたほうがよい図（mermaid か ER 図の生成器）
- 数値を長さや面積で表す図（棒グラフ、折れ線）。これはデータ可視化の規範（`dataviz` skill）に従い、SVG で描くなら必ずスケールを持たせる
- 一文で言えること。文が速いなら図を描かない

## 位置づけ

`tech-doc-authoring`（何を書くか）と `html-authoring`（HTML 一般）を満たす前提で、図の描き方だけを足す。
`artifact-diagramming` skill（Artifact 側の一般指針）の「仕組みを描く、矢印にラベル、currentColor でテーマ追従、viewBox で寸法」をこの作法の具体として実装する。

## 設計の規範

- **1 図 1 主張。** `<figure>` で包み、`<figcaption>` の先頭を `<b>図 N　主張。</b>` にして、その後に読み方を 1 から 2 文書く。`<svg>` には `role="img"` と、主張と同じ内容の `aria-label` を付ける
- **仕組みを描く。** 箱の名前を並べるだけなら表でよい。何が何へ流れるか、どこに境界があるか、何が無いかを描く
- **矢印にラベルを付ける。** 無ラベルの矢印は「関係がある」としか言わない。「短期 PUT URL で直接 PUT」「SG：ALB からのみ」のように、プロトコル、条件、頻度を書く
- **色は意味にだけ使う。** 採用・強調は `-acc`、注意は `-warn`、問題・不採用・禁止は `-bad`、良い・代替案は `-good`、補足は `-info`。装飾のために色を変えない。意味を持つ色は図の中か figcaption で必ず一度は言葉にする（「赤字は禁止された受け入れ方」）
- **無いものは点線で描く。** 文書に記述が無い要素は `bx-ghost`（点線枠、灰色文字）で「：記載なし」と書く。「書かれていない」という指摘は、こうして図に置くと 1 枚で伝わる
- **領域は破線の枠で描く。** AWS、VPC、EC2、現場のような所属は `zone`（破線枠）か `zone-fill`（破線枠と薄い地）で囲み、左上に灰色の小さなラベルを置く
- **数量を表さない箱に大小を付けない。** 費用項目の分類のような図では箱を同じ大きさにし、figcaption に「箱の大きさは量を表さない」と書く
- **図の中に文章を書かない。** 説明は figcaption か本文へ。図の中のテキストは 1 行 30 全角字までを目安にし、それより長いなら本文に出す

## 寸法と配置の目安

- `viewBox="0 0 1000 H"`。幅は 1000 で固定し、高さだけ内容に合わせる（220 から 600 の間が多い）。CSS で `max-width:100%; height:auto` にして縮小表示させ、`figure .diagram-scroll { overflow-x:auto }` を保険に置く
- 座標は 10 の倍数、箱の間隔は 20 か 40 に揃える。目分量のずれは「手書き感」ではなく雑さとして見える
- 箱の高さは 1 行 40 から 44、2 行 56 から 60、3 行 70 から 74。見出し行は `tx-b`（太字 12px）、補足行は `tx-m`（灰色 11px）か `tx-s`（10.5px）
- 文字幅の見積もりは、12px のとき **全角 1 字 ≒ 12px、半角英数 1 字 ≒ 6.5px**。箱の幅から左右 10px ずつ引いた値に収める。「authenticate-cognito は不使用」のような長い語は 2 行に割る
- 矢印のラベルは線の上 8px か下 16px に置き、線の中央より始点寄りに寄せる。線を横切らせない
- 領域のラベル（左上）と、その領域へ入る矢印のラベルが重なりやすい。矢印のラベルは領域の外側に置く
- 横に長い図は左から右へ、層を重ねる図は上から下へ。シーケンス図は参加者を横に並べ、矢印に番号を振って上下に重ねると mermaid より読みやすい（テンプレート 05）

## 実装の規範

- **色は CSS 変数から取る。** `<svg>` の中に色の値を直接書かず、`class="bx-acc"` のようにクラスで指定し、ページの `<style>` にある `svg .bx-acc { fill:var(--accent-soft); stroke:var(--accent) }` が解決する。これでライト/ダークの切替は CSS 変数の上書きだけで済む。`references/svg-style.css` に全クラスがある
- **矢印の先は `<marker>`。** 各 `<svg>` の先頭に `<defs>` を置き、線の色ごとに marker を用意する（`class="mk"`、`mk-acc`、`mk-bad`、`mk-warn`、`mk-muted`）。**id はページ内で一意にする**（`ar1`、`ar1a`、`ar2` …）。別の svg の marker は参照できないので、svg ごとに定義する
- `<svg>` の中に `<style>`、`<script>`、`<foreignObject>`、外部画像を入れない。自己完結を保つ。GitLab に貼る単体の .svg では、`scripts/to-standalone.py` が `<style>` を入れる
- 太い経路（主張の中心となる流れ）は `ln-acc`（1.5px、強調色）、通常は `ln`（1.3px）、無いものや弱い関係は `ln-dash` と `ln-thin` を重ねる
- 曲線は `path d="M x,y C …"` の 3 次ベジェで十分。複雑なパスデータが要るなら図が大きすぎる

## 作業の手順

1. 文書の主張を 1 文で書き、それが図で速くなるかを決める。速くならなければ描かない
2. `local/templates.html` があれば、近い型を 1 つコピーし、座標とラベルを差し替える。無ければ `references/svg-style.css` のクラスを使って型から描く。型は 13 種（領域と構成要素、旧案と新案、段階の箱、不採用と採用の左右対比、横並びシーケンス、AZ の対比、RPO/RTO の時間軸、状態遷移、目盛付き時間軸、ネットワーク境界、分類の箱、手順の折り返し、ドメインの対応表）
3. 文字幅を上の目安で見積もり、箱に収まらない語は行を割るか短くする
4. ページ全体を書き終えたら `scripts/render-check.sh <page.html>` を 1 回走らせ、幅 1100 と 400 の PNG を Read で開く。見るのは、ラベルと領域ラベルの重なり、箱からの文字のはみ出し、矢印とラベルの衝突、ダーク時に沈む色（ダークは OS 設定に依存するので、気になる図だけ `data-theme="dark"` を `<html>` に付けた複製で撮る）
5. 直すのは 1 往復まで。直したら公開する。2 回目の撮影はしない（`artifact-design` の「Write, check once, publish」）

## GitLab の issue と MR に貼る

GitLab の Markdown は本文に書いた `<svg>` をサニタイザで消すので、SVG はファイルとしてアップロードし、画像リンクで貼る。
画像リンクの SVG は `<img>` として表示され、ページの CSS 変数を参照できない。
そこで、ページ埋め込みと同じクラスで描いた `<svg>` を `scripts/to-standalone.py` で単体の .svg に変換する。
変換は `references/svg-style.css` のライトの配色トークンとクラス規則を `<style>` として SVG に入れ、背景を白で塗り、`xmlns` と `width`、`height` を補う。
GitLab をダークテーマで見ても、図は白い地の上に描かれる。

1. 図を `<svg viewBox="0 0 1000 H" role="img" aria-label="主張">` から書き、`fig.svg` に保存する。色はクラスで指定する（「実装の規範」）
2. `scripts/to-standalone.py fig.svg` で `fig.standalone.svg` を作る
3. 確認は、`<img src="fig.standalone.svg">` だけを置いた HTML を `scripts/render-check.sh` で撮る
4. uploads API で置く。`glab api -F file=@…` は 400（`file is invalid`）になったので、curl で `type` を付けて送る
   ```bash
   curl -s -H "PRIVATE-TOKEN: $TOKEN" -F "file=@fig.standalone.svg;type=image/svg+xml" \
     "https://<host>/api/v4/projects/<namespace%2Fproject>/uploads"
   ```
5. 応答の `markdown`（`![fig.standalone.svg](/uploads/<secret>/fig.standalone.svg)`）の alt を図の主張に書き換えて、issue か MR の本文に貼る。図の読み方は画像リンクの前後の本文に書く

2026-11-07 に、セルフホストの GitLab 17.11.7-ee で、アップロードした SVG がプレビューで描画されることを確かめた。

## よくある崩れと直し方

| 症状 | 原因 | 直し方 |
|---|---|---|
| 箱の下辺を文字が越える | 補足行を 2 行入れたのに高さが 1 行分 | 高さを 56 以上にし、`y` を 16 から 18 刻みで置く |
| 領域の左上ラベルと矢印ラベルが重なる | 領域へ入る矢印のラベルを領域の中に置いた | 矢印ラベルの `x` を領域の外側へ移す |
| 下部の注記が最後の箱に重なる | viewBox の高さを足さずに注記を追加した | 高さを 40 から 60 足し、注記の `y` を箱の下辺 +30 以降にする |
| ダークで箱の文字が読めない | `fill` に色の値を直接書いた | クラスに置き換え、`svg text { fill:var(--fg) }` に任せる |
| 矢印の先が別の色 | 線の色と marker の色が不一致 | 線の色ごとの marker（`ar1a` など）を使う |
| 矢印の先が出ない | 別の svg の marker id を参照している | その svg の `<defs>` に同じ marker を定義する |

## 同梱物

- `references/svg-style.css`：配色トークン（ライト、OS ダーク、明示ダークの 3 ブロック）と、`figure`、`svg` のクラス一式。ページの `<style>` に貼る
- `local/templates.html`（環境ごとに置く。無い環境もある）：13 種の型の `<figure>` 全文。
- `scripts/to-standalone.py`：ページ埋め込み用の `<svg>` を、GitLab に貼る単体の .svg に変換する（「GitLab の issue と MR に貼る」）
- `scripts/render-check.sh`：headless Chrome で幅 1100 と 400 を撮り、2600px ごとに分割した PNG を出す。Chrome は `~/.cache/ms-playwright/chromium-*/chrome-linux*/chrome` を優先して探す

## チェックリスト

- [ ] 各図が 1 つの主張を持ち、figcaption の先頭にその主張を太字で書いた
- [ ] すべての矢印にラベルがある（または figcaption で凡例を述べた）
- [ ] 色の意味を図の中か figcaption で一度言葉にした
- [ ] 文書に無いものを点線枠で描き、「記載なし」と書いた
- [ ] `<svg>` の中に色の値、`<style>`、`<script>`、外部参照を書いていない
- [ ] marker の id がページ内で一意
- [ ] 座標が 10 の倍数で、箱の高さが行数に合っている
- [ ] `render-check.sh` の PNG を幅 1100 と 400 で確認し、重なりを 1 往復で直した
- [ ] 数量を表さない図で箱の大きさに差を付けていない（付けたなら figcaption で否定した）
