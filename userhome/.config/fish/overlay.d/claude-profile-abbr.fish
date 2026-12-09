# claude をアカウント選択付きの起動に展開する
# 展開後に続けてプロファイル名 (~/.claude-<名前> の <名前>) を打つ: claude work → claude-profile --dangerously-skip-permissions run work
# 素の claude (~/.claude) を起動したいときは command claude と打つ
abbr -a claude 'claude-profile --dangerously-skip-permissions run'
