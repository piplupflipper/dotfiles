# 個人 overlay: origin/<branch> へのハードリセットを git サブコマンド化する
# (rho = Reset Hard Origin)
#
#   git rho<space>       → git reset --hard origin/    ※ / の直後にカーソル
#   git rho<space>main   → git reset --hard origin/main
#
# ブランチ名まで補わないのは、どのプロジェクトでも使えるようにするため。
# fetch も畳まない (必要なときに自分で git fetch する)。
#
# main の config.common.fish は「事故防止のため push --force と reset --hard は
# abbr 未登録」という方針なので、共有設定ではなくこの個人 overlay 側に置く。
# 事故防止の担保は abbr の展開挙動そのもの: alias や function と違って中身が
# 隠れず、Enter を押す前に破壊的コマンドの全文と対象ブランチが目に入る。
# ブランチ名を手で打たせている分、誤爆の余地も小さい。
#
# --command git: `git` の引数位置でだけ展開する (単独の rho は展開しない)。
# --set-cursor:  展開後にマーカー % の位置へカーソルを移す。末尾に置いても
#                発火に使ったスペースは挿入されないので、そのままブランチ名を続けられる。
#
# 注意:
# - コミットしていない変更は失われる。untracked ファイルは残る (git clean はしない)。
# - この dotfiles で使ったときは、ファイル増減に追従するため scripts/install.sh を
#   別途実行する (pull 後の自動実行は 07d8e5e で意図的に廃止済み)。
abbr --add --command git --set-cursor rho 'reset --hard origin/%'
