#!/bin/bash
#
# endotfiles の唯一のエントリポイント。
#
#   bash scripts/dotfiles.sh setup  [--system-deps] [--lite]   マシン側を整える → そのまま link
#   bash scripts/dotfiles.sh link   [--dry-run]       $HOME への配置 (symlink 等)
#   bash scripts/dotfiles.sh unlink [--dry-run]       link の逆操作
#
# 責務の分け方:
#   setup  = そのマシンに要るものを入れる (OS パッケージ確認 / mise ツール / DAP adapter)。
#            初回だけ。最後に link を呼ぶので、新規マシンはこれ 1 つで済む。
#   link   = このリポジトリを $HOME に繋ぐ。何度叩いても同じ結果になる (冪等)。
#   unlink = link が作ったものだけを撤去する。
#
# link / unlink は ~/.config/endotfiles/overlays に書いた別リポジトリ (overlay) の userhome/ も扱う。
#
# 実体は scripts/lib/ 配下。共有する定義は lib/common.sh に集約してある。
#

set -eu

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
LIB_DIR="$SCRIPT_DIR/lib"

# shellcheck source=lib/log.sh
. "$LIB_DIR/log.sh"
# shellcheck source=lib/common.sh
. "$LIB_DIR/common.sh"
# shellcheck source=lib/setup.sh
. "$LIB_DIR/setup.sh"
# shellcheck source=lib/link.sh
. "$LIB_DIR/link.sh"
# shellcheck source=lib/unlink.sh
. "$LIB_DIR/unlink.sh"

usage() {
    cat <<'EOF'
Usage: dotfiles.sh <command> [options]

Commands:
  setup [--system-deps] [--lite]
                          マシン側の準備 (OS パッケージ確認 → mise ツール → DAP adapter)
                          をしてから link を実行する。新規マシンはこれ 1 つでよい。
                          --system-deps を付けると、不足する apt/pacman/brew パッケージも
                          実インストールする (Linux は sudo が要る。docker と
                          C toolchain は対象外で warn hint のまま)。
                          --lite は Raspberry Pi 等の非力なホスト向け。mise のツールを
                          scripts/lib/mise-lite.toml の disable_tools で絞り (conf.d/lite.toml
                          へ symlink)、DAP adapter と keifu-wt は導入しない。
  link [--dry-run]        $HOME に symlink / 個人エントリポイント / rc 追記を配置する。
                          ~/.config/endotfiles/overlays に書いたリポジトリの userhome/ も
                          symlink する (同じパスがこのリポジトリと重なると何もせず止まる)。
  unlink [--dry-run]      link が配置したものを撤去する。

Options:
  --dry-run, -n           実操作をせず、何が変わるかの予告だけ出す (link / unlink のみ)
  -h, --help              このヘルプ
EOF
}

main() {
    local cmd="${1:-}"
    if [ $# -gt 0 ]; then
        shift
    fi

    case "$cmd" in
        setup) cmd_setup "$@" ;;
        link) cmd_link "$@" ;;
        unlink) cmd_unlink "$@" ;;
        -h | --help | help) usage ;;
        "")
            err "サブコマンドを指定してください"
            usage >&2
            exit 1
            ;;
        *)
            err "unknown command: $cmd"
            usage >&2
            exit 1
            ;;
    esac
}

main "$@"
