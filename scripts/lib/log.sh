# shellcheck shell=bash
#
# 共通ロガー (dotfiles.sh が最初に source する)
#
# step "見出し"    -> ==> 見出し
# info "メッセージ" -> "  メッセージ"
# ok   "メッセージ" -> 緑
# warn "メッセージ" -> 黄
# skip "メッセージ" -> グレー
# err  "メッセージ" -> 赤 (stderr)
#
# NO_COLOR 環境変数 / 非tty 時は色を無効化する。
#

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    C_RESET=$'\e[0m'
    C_BOLD=$'\e[1m'
    C_CYAN=$'\e[36m'
    C_GREEN=$'\e[32m'
    C_YELLOW=$'\e[33m'
    C_GRAY=$'\e[90m'
    C_RED=$'\e[31m'
else
    C_RESET=
    C_BOLD=
    C_CYAN=
    C_GREEN=
    C_YELLOW=
    C_GRAY=
    C_RED=
fi

step() { printf '%s==>%s %s%s%s\n' "$C_CYAN$C_BOLD" "$C_RESET" "$C_BOLD" "$*" "$C_RESET"; }
info() { printf '  %s\n' "$*"; }
ok()   { printf '  %s%s%s\n' "$C_GREEN" "$*" "$C_RESET"; }
warn() { printf '  %s⚠ warn:%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
skip() { printf '  %sskip:%s %s\n' "$C_GRAY" "$C_RESET" "$*"; }
err()  { printf '  %s★ error:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
