---
name: dap-mock
description: nvim の :DapScratch が生成した pytest 雛形 (~/.cache/nvim/dap-scratch/) にモックデータを埋めるスキル。対象関数の型定義・既存 fixture・MR 差分を読んで現実的なデータを作り、venv の pytest で実行検証してから報告する。assert の期待値は埋めない (正しさの判定はユーザーがデバッガで行う)。ユーザーが /dap-mock と呼んだとき、または「scratch にモックデータを入れて」と依頼されたときに使う。
---

# dap-mock スキル

## 用途

nvim の `:DapScratch` (dotfiles の `userhome/.config/nvim/lua/core/dap_scratch.lua`) が生成した
pytest 雛形の `data = None  # TODO` を、現実的なモックデータで埋める。
ユーザーはその後 nvim 側で F9 (ブレークポイント) → F5 → 構成「pytest: dap-scratch」で
デバッガによる検証を行う。

雛形のヘッダ行 `# dap-scratch: target=<対象ファイル絶対パス>` と `# TODO:` マーカーは
nvim ⇔ このスキル間の契約。lua 側を変える場合はこのスキルも揃える (逆も同じ)。

## いつ使うか

- ユーザーが `/dap-mock` と呼んだとき
- `:DapScratch` で作った scratch にデータを入れてほしいと言われたとき

## いつ使わないか

- scratch が存在しないとき (雛形生成はこのスキルの責務外。下記エラーハンドリング参照)
- 本物のテスト (`tests/` 配下) を書く依頼 (通常のテスト作成として対応する)

## 引数パターン

```
/dap-mock                  # 最新の未処理 scratch を自動特定
/dap-mock <ファイル名>      # scratch ファイル名で指定 (例: test_service_calc_total.py)
/dap-mock <関数名>          # 対象関数名で scratch を探す
/dap-mock edge             # happy path でなく境界値データ (空リスト・0・極値など) を作る
```

`edge` はファイル名 / 関数名と併用できる (例: `/dap-mock calc_total edge`)。

## 前提

このスキルは**対象プロジェクト内 (cwd が git repo 内)** で起動される前提。
cwd が対象プロジェクトでない場合 (dotfiles 等で起動された場合) は、
scratch ディレクトリを推定せず、対象プロジェクトのパスをユーザーに確認する。

## 実行フロー

### Phase 1: scratch 特定

```bash
ls -t ~/.cache/nvim/dap-scratch/$(basename $(git rev-parse --show-toplevel))/*.py
```

- ディレクトリ名は git root の basename (nvim 側の生成規則と同じ。gwq worktree ごとに分かれる)
- 「未処理」の判定は次の 2 マーカーのいずれかが残っているかで行う (nvim 側の雛形文言と契約):
  - `data = None  # TODO: モックデータを組み立てる`
  - `# TODO: コンストラクタ引数`
  assert 行の `# TODO: 期待値に書き換える` は処理後も意図的に残るため、判定に使ってはいけない
- 引数が無ければ、未処理ファイルのうち mtime 最新を選ぶ
- 引数があればファイル名 / 関数名 (`test_*_<関数名>.py`) で絞る (処理済みの再生成依頼も可)
- 候補が複数で迷う場合は一覧を提示してユーザーに選んでもらう

### Phase 2: target 解析

1. scratch ヘッダの `# dap-scratch: target=` から対象ファイルを開く
2. 対象関数のシグネチャ・型ヒント・docstring を読む
3. 引数型が Pydantic モデル / dataclass / TypedDict なら、import を辿って定義まで読む
   (required/optional、バリデータ、Field 制約を把握する)
4. プロジェクトの `tests/` `conftest.py` に既存の fixture・factory があれば値付けの流儀を読む。
   **値の参考にするだけで import はしない** (scratch は rootdir 外にあり conftest を import できない)
5. 対象関数の本体を読み、分岐条件 (early return・例外・フラグ分岐) を把握する

### Phase 3: MR 差分の考慮

カレントブランチの MR 差分に対象関数が含まれるなら、変更された分岐を通るデータを優先する。

```bash
# MR があれば target branch を基点にする。無ければ origin/develop → origin/main の順で
# 存在する方との merge-base を基点にする
env -u GITLAB_TOKEN glab mr view --output json 2>/dev/null | jq -r .target_branch
git diff $(git merge-base origin/<base> HEAD) -- <target file>
```

- 変更行が対象関数内にあれば「その行を実行するにはどんな入力が要るか」から逆算する
- どの分岐を狙ったかは Phase 6 の報告に必ず含める
- 差分に対象関数が無ければ通常の happy path (引数 `edge` 指定時は境界値) でよい
- 差分の基点が取れない場合 (remote 無し・コミット 0 件・base ブランチ不在) は
  差分考慮をスキップし、その旨を Phase 6 で報告する

### Phase 4: scratch 書き換え

- `data = None  # TODO: モックデータを組み立てる` を実データに置換する
- 雛形の単一 `data` 変数は仮置きなので、実シグネチャに合わせて複数の変数・kwargs に
  書き直してよい (`result = func(data)` の呼び出し行も併せて直す)
- メソッド雛形の `obj = Klass()  # TODO: コンストラクタ引数` も埋める
- モデルは可能な限り実型で構築する (`User(name=..., ...)`)。dict 直書きは
  関数が dict を受ける場合のみ
- `assert result is not None  # TODO: 期待値に書き換える` は **そのまま残す**

### Phase 5: 実行検証

DAP 構成「pytest: dap-scratch」と同一のコマンドで実行する:

```bash
$VENV/bin/python -m pytest -s <scratch> -c <project root>/pyproject.toml
```

- `$VENV` は **target ファイルの dir から祖先方向に `.venv` を探して**決める
  (uv workspace はメンバーに venv が無く workspace root にある。git root 直下とは限らない)。
  見つからなければ「`uv sync` を先に」と案内して中断
- `-c` は `<project root>/pyproject.toml` が存在する場合のみ付ける。`<project root>` は
  **target から `.git` を祖先探索した git root** (DAP 構成の `lsp.resolver.project_root` と
  同一基準。venv の位置とは別に解決する)。無ければ `-c` なしで実行する
- モックデータ起因のエラー (TypeError / ValidationError / ImportError / ガードの
  ValueError 等) は**最大 3 回**まで修正して再実行
- 3 回で通らなければ、正直にその状態と原因の見立てを報告する (無理に通したことにしない)
- 対象関数は常に実行する方針 (ユーザー判断済み)。ただし DB 書き込み・外部 API・
  ファイル書き込み等の副作用に気付いた場合は、実行した旨と副作用の内容を報告に明記する

### Phase 6: 報告

以下を簡潔に報告する:

- 各値の根拠 (型定義のどの制約か、どの fixture を参考にしたか)
- MR 差分を考慮した場合: どの変更分岐を通すデータにしたか
- pytest の実行結果 (出力の要点)
- 副作用があればその内容
- 次の操作: nvim 側で scratch を `:e` で再読込 → 対象関数に F9 → F5 →「pytest: dap-scratch」

## エラーハンドリング

| 状況 | 対応 |
|------|------|
| scratch ディレクトリ自体が無い | 「nvim で対象関数にカーソルを置き `:DapScratch`」と案内して終了。スキル側で雛形は作らない (生成ロジックは lua 側 1 箇所に保つ) |
| scratch はあるが全て処理済み | 処理済み一覧を提示し、再生成したいものの明示指定 (`/dap-mock <ファイル名>`) か、新規なら `:DapScratch` を案内 |
| venv が無い | 「プロジェクトで `uv sync`」と案内して中断 |
| target ファイルが消えている (worktree 削除等) | ヘッダのパスを提示し、scratch の作り直しを案内 |
| 3 回の修正で pytest が通らない | 現状のエラーと見立てを報告。scratch は最後の試行状態のまま残す |

## 禁止事項

- **target 側 (プロジェクトのコード) を変更しない**。書き換えてよいのは scratch のみ
- **assert の期待値を実装の出力から逆算して埋めない**。実装を信じて期待値を作ると
  常に pass するテストになり、デバッガで正しさを検証する目的が壊れる
- 存在しない factory / fixture を import しない
- 実在しそうな PII (氏名・メールアドレス・電話番号) を使わない。明白なダミー値
  (`taro.test@example.com` 等) にする

## 関連

- `:DapScratch` 本体: `userhome/.config/nvim/lua/core/dap_scratch.lua` (雛形の契約元)
- DAP 構成「pytest: dap-scratch」: `userhome/.config/nvim/lua/plugins/dap.lua`
