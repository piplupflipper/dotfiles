# shellcheck shell=bash
#
# `dotfiles.sh unlink` の実体。link.sh の逆操作。
#
#   1. USERHOME (と overlay の userhome/) を指している $HOME 下の symlink を削除する
#   2. link.sh が生成した個人エントリポイントが雛形のままなら削除する
#   3. .bashrc / .zshrc から endotfiles マーカーブロックを削除する
#   4. USERHOME を指していた壊れた symlink を掃除する
#   5. setup --lite が置いた mise の軽量プロファイル (conf.d/lite.toml の symlink) を外す
#   6. (Omarchy) link が退避した Omarchy の設定 (nvim-omarchy 等) があれば、戻し方を案内する
#
# 削除する対象の定義は common.sh に置き、link.sh と共有している (ずれると消せなくなる)。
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

    unlink_files
    unlink_entrypoints
    unlink_shell_rc

    step "壊れたリンクの掃除"
    clean_broken_links_all

    unlink_mise_lite

    run_overlay_hooks unlink

    if is_omarchy; then
        hint_restore_omarchy_nvim
        hint_restore_omarchy_files
    fi

    step "完了"
}

# setup --lite が置いた mise の軽量プロファイル (common.sh の MISE_LITE_SRC を指す symlink) を外す。
# 実ファイルや別のリンク先なら利用者のものなので触らない。
unlink_mise_lite() {
    local dest link_dest
    dest=$(mise_lite_dest)
    [ -L "$dest" ] || return 0
    link_dest=$(readlink "$dest")
    if [ "$link_dest" = "$MISE_LITE_SRC" ]; then
        run rm "$dest"
        info "removed: $dest (--lite の mise 設定)"
    else
        skip "$dest (別リンク先: $link_dest)"
    fi
}

unlink_files() {
    step "シンボリックリンク削除"
    for_each_userhome unlink_files_from
}

unlink_files_from() {
    # unlink_files_from <userhome/ のパス>
    # その userhome/ を指すシンボリックリンクのみ削除する
    local userhome="$1" file target link_dest
    userhome_files "$userhome" | while read -r file; do
        target="$HOME/$file"
        if [ -L "$target" ]; then
            link_dest=$(readlink "$target")
            if [ "$link_dest" = "$userhome/$file" ]; then
                run rm "$target"
                info "removed: ~/$file"
            else
                skip "~/$file (別リンク先: $link_dest)"
            fi
        elif [ -e "$target" ]; then
            skip "~/$file (シンボリックリンクではない)"
        fi
    done
}

unlink_entrypoints() {
    step "個人エントリポイント削除 (link が生成した雛形のみ)"
    # 対象と雛形の内容は common.sh の for_each_entrypoint が持つ (link.sh と共有)。
    for_each_entrypoint remove_entrypoint
}

# link.sh の create_entrypoint が生成した「.common を取り込む 1 行だけ」のファイルは、
# symlink 削除で参照先を失い fish / nvim が起動時エラーになるため削除する。
# ユーザーが追記している場合 (雛形と内容不一致) は触れない。
# (.gitconfig の include.path は存在しないファイルを黙って無視するが、雛形のままなら
#  他と揃えて削除する)
remove_entrypoint() {
    # remove_entrypoint <target> <expected-content>
    local target="$1"
    local content="$2"
    if [ ! -f "$target" ] || [ -L "$target" ]; then
        skip "~/${target#"$HOME/"} (雛形ファイルなし)"
        return
    fi
    if [ "$(cat "$target")" = "$content" ]; then
        run rm "$target"
        info "removed: ~/${target#"$HOME/"}"
    else
        skip "~/${target#"$HOME/"} (雛形から変更されているため保持)"
    fi
}

unlink_shell_rc() {
    step "bashrc/zshrc から endotfiles ブロック削除"
    # link.sh が追記したマーカー間だけを削除する (ユーザー独自の記述には触れない)
    local rc tmp
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
        [ -f "$rc" ] || continue
        if ! grep -qF -e "$RC_MARKER_BEGIN" -e "$RC_FISH_MARKER_BEGIN" "$rc" 2>/dev/null; then
            skip "$rc (該当ブロックなし)"
            continue
        fi
        if [ "$DRY_RUN" = "1" ]; then
            info "[dry-run] would strip endotfiles marker block from $rc"
            continue
        fi
        tmp=$(mktemp)
        awk -v begin="$RC_MARKER_BEGIN" -v end="$RC_MARKER_END" \
            -v fish_begin="$RC_FISH_MARKER_BEGIN" -v fish_end="$RC_FISH_MARKER_END" '
            $0 == begin       { stop = end; next }
            $0 == fish_begin  { stop = fish_end; next }
            stop && $0 == stop { stop = ""; next }
            stop              { next }
                              { print }
        ' "$rc" >"$tmp"
        # 末尾の連続する空行を1つに圧縮
        sed -i -e :a -e '/^\s*$/{$d;N;ba' -e '}' "$tmp"
        mv "$tmp" "$rc"
        info "endotfiles ブロックを削除: $rc"
    done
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
