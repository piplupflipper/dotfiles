# 実装ワーカー共通手順（<リポジトリ名>、<YYYY-MM-DD>）

## 前提
- リポジトリは <リポジトリのパス>（main）。まず root の CLAUDE.md と AGENTS.md を読み、規約に従う。
- 変更は必ず worktree で行う。<リポジトリのパス> で `git fetch origin` の後、`gwq add -b <ブランチ名>` を実行し、`gwq get <ブランチ名>` で worktree のパスを得て、そこで作業する。main の作業ツリーと tmp/ は触らない。
- ブランチ名は `[verb]/[issue番号]-slug`（例 `fix/123-example-fixes`）。
- 日本語ドキュメントは一文一行。<リポジトリ固有の書式の規約と、それを検査するコマンド>。<コメント、docstring、ログ、例外の言語の規約>。
- 事実に基づかない記述を書かない。分からないことは MR 説明に「未確認」と書く。

## ワーカーの規則
- この作業では Agent ツールで他のエージェントに委譲しない。Read、Bash、Write、Edit を自分で使う。長いファイルは offset と limit で分けて読む。
- 最初に worktree へ `cd` する。稼働中の checkout を cwd にしない。`glab` も worktree の中で打つ。
- MR と issue の本文はファイルに書き、`-d "$(cat ファイル)"` で渡す。heredoc で書くなら必ず `<<'EOF'` にする（引用なしだとバッククォートがコマンド置換として実行される）。
- scratchpad に作るファイル名は `<issue番号>-` を接頭辞にする。並列のワーカーと同じディレクトリを使う。
- `npm install` やビルドなどの長いコマンドはフォアグラウンドで実行し、終わるまで待つ。
- `git checkout -- .`、`git restore .`、引数なしの `git stash`、`git reset --hard` を打たない。

## 検査
- worktree には依存が無い。検査の前に <依存を入れるコマンド（例: `uv sync`、`pnpm install --frozen-lockfile --offline`）> を worktree で打つ。
- docs だけの変更: <docs の検査コマンド>。
- コードの変更: <lint と型検査のコマンド>。テストは <テストのコマンド>。
- <docs とコードの食い違いを検出するコマンドがあれば、その実行と、warning が出たときに MR 説明へ書くこと>。

## コミットと MR
- コミットメッセージは日本語、件名は `type(scope): 要約 (#issue番号)`。末尾に次の 2 行を付ける。
  Co-Authored-By: <オーケストレータのセッションが指定する attribution の行>
  Claude-Session: https://claude.ai/code/<セッション ID>
- push は `git push -u origin <ブランチ名>`。
- MR は `glab mr create -R <group>/<repo> --source-branch <ブランチ名> --target-branch main -t "<件名>" -d "$(cat 説明ファイル)" -a <GitLab ユーザー名> --remove-source-branch` で作る。説明には必ず `Closes #<issue番号>` を 1 行で含め、末尾に次の 2 行を付ける。
  🤖 Generated with [Claude Code](https://claude.com/claude-code)
  https://claude.ai/code/<セッション ID>
- 作成後に `glab mr view <MR番号> -R <group>/<repo> --output json --jq '.description'` で `Closes` が入っていることを確認する。
- MR 説明は日本語で、何を変えたか、検査結果、Docs 確認、未確認事項を書く。
- CI の結果は `glab ci status -R <group>/<repo> --branch <ブランチ名>` で見る（<MR 由来と push 由来の pipeline で job が違うなら、どちらを見るか>）。

## 最終報告
MR の URL、変更ファイル数、検査結果、未確認事項を 5 行以内で書く。
