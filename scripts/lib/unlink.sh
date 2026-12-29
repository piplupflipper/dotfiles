# shellcheck shell=bash
#
# `dotfiles.sh unlink` の実体。link.sh の逆操作。
#
#   1. rc の追記と、雛形のままの個人エントリポイントを外す
#   2. dotfile group (common と overlay) の symlink を外す
#   3. mise に移す前の link が残したもの (rc の旧ブロック、壊れた symlink) を掃除する
#   4. (Omarchy) link が退避した Omarchy の設定 (nvim-omarchy 等) があれば、戻し方を案内する
#

cmd_unlink() {
    parse_opts unlink "$@"
    # 撤去は「途中で失敗しても残りは進める」方が望ましいので errexit を切る
    set +e

    if [ "$DRY_RUN" = "1" ]; then
        step "unlink 開始 (DRY-RUN モード)"
    else
        step "unlink 開始"
    fi

    trust_mise_config
    unlink_mise_dot

    step "以前の link が残したものの掃除"
    strip_legacy_rc_blocks
    clean_broken_links_all

    if is_omarchy; then
        hint_restore_omarchy_nvim
        hint_restore_omarchy_files
    fi

    step "完了"
}

# 対象をまとめて unapply すると、追記のあるエントリポイントが 1 つあるだけで全体が止まる。
# そのため 1 つずつ外し、追記のあるものは残す。
# overlay は、宣言のファイル自身も group に含まれるので、common より先に外す。
unlink_mise_dot() {
    local flag=--yes file
    [ "$DRY_RUN" = "1" ] && flag=--dry-run

    step "rc の追記と個人エントリポイントの削除"
    mise_dot unapply "$flag" "$HOME/.bashrc" "$HOME/.zshrc"
    for file in "${ENTRYPOINTS[@]}"; do
        [ -e "$file" ] || continue
        mise_dot unapply "$flag" "$file" 2>/dev/null || skip "$file (雛形から変更されているため保持)"
    done

    step "symlink の削除"
    if [ -e "$HOME/$OVERLAY_CONFIG" ]; then
        mise_dot unapply "$flag" --group overlay
    fi
    mise_dot unapply "$flag" --group common
}

# link の stash_omarchy_nvim が退避した設定は自動では戻さない。
# ~/.local/share/nvim 等には dotfiles 側の nvim が入れたプラグインが残っており、
# 戻すにはそれを消す必要がある (どちらを残すかは利用者が決める)。
# ここでは退避先が残っていることと、戻すコマンドを表示するだけにする。
hint_restore_omarchy_nvim() {
    [ -d "${XDG_CONFIG_HOME:-$HOME/.config}/$OMARCHY_NVIM_APPNAME" ] || return 0
    step "Omarchy の nvim 設定 ($OMARCHY_NVIM_APPNAME) は退避したまま"
    info "元に戻す場合は、dotfiles 側の nvim のディレクトリを消してから以下を実行してください:"
    for_each_nvim_dir print_restore_command
}

print_restore_command() {
    # print_restore_command <nvim側> <退避先>
    [ -e "$2" ] || return 0
    info "  rm -rf $1 && mv $2 $1"
}

# link の stash_omarchy_files が退避したファイルも自動では戻さない (nvim と揃える)。
# 退避先が残っているものだけ、戻すコマンドを表示する。
hint_restore_omarchy_files() {
    step "Omarchy の設定ファイルの退避状況"
    for_each_omarchy_file print_restore_file_command
}

print_restore_file_command() {
    # print_restore_file_command <元の場所> <退避先>
    [ -e "$2" ] || return 0
    info "退避したまま: $2 (戻す場合: mv $2 $1)"
}
