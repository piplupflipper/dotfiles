# shellcheck shell=bash
#
# `dotfiles.sh link` の実体。このリポジトリを $HOME に繋ぐ。
#
#   1. userhome/ の構造に沿って $HOME 配下のディレクトリを作る
#   2. userhome/ の各ファイルへの symlink を張る
#   3. .bashrc / .zshrc に endotfiles ブロックと、fish に置き換えるブロックを追記する
#   4. 個人エントリポイント (config.fish / init.lua / .gitconfig) の雛形を作る
#   5. USERHOME を指していた壊れた symlink を掃除する
#
# 1 と 2 は overlay (~/.config/endotfiles/overlays に書いた別リポジトリ) の userhome/ にも
# 同じ規則で行う。overlay がこのリポジトリと同じパスを持つときは、何も張らずに止める。
#
# Omarchy では 1 の前に、Omarchy が置いた nvim / mise / herdr の設定を退避する
# (nvim は nvim-omarchy プロファイルへ。退避先は common.sh で定義)。
#
# 逆操作は unlink.sh。両者が共有する定義は common.sh にある。
#

cmd_link() {
    parse_opts link "$@"

    if [ "$DRY_RUN" = "1" ]; then
        step "link 開始 (DRY-RUN モード)"
    else
        step "link 開始"
    fi

    # link_dirs / link_files は find のため userhome/ へ cd する。mise を activate した
    # シェルではこの cd で not trusted が出るため、先に信頼を与える (common.sh 参照)
    trust_mise_config

    if ! check_overlay_conflicts; then
        return 1
    fi

    if is_omarchy; then
        stash_omarchy_nvim
        stash_omarchy_files
    fi

    link_dirs
    link_files
    link_shell_rc
    link_entrypoints

    step "壊れたリンクの掃除"
    clean_broken_links_all

    source_overlay link
    run_overlay_hooks link

    step "完了"
}

# Omarchy 標準の nvim 設定 (LazyVim) を NVIM_APPNAME=nvim-omarchy の場所へ退避する。
# 退避後は ~/.local/bin/nvim-omarchy で元の設定のまま起動できる。
# Omarchy の theme.lua は ../../../../.local/state/... を指す相対 symlink なので、
# 同じ深さの ~/.config/nvim-omarchy へ移しても切れない。
# 退避するのは Omarchy 由来と判断できるときだけ (lazyvim.json がある)。
# 退避先が既にある場合は何も動かさない (前回退避分や手作業の設定を壊さない)。
stash_omarchy_nvim() {
    step "Omarchy の nvim 設定を $OMARCHY_NVIM_APPNAME へ退避"
    local config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
    if [ ! -f "$config_dir/lazyvim.json" ]; then
        skip "$config_dir に Omarchy (LazyVim) の設定なし"
        return
    fi
    if [ -e "${XDG_CONFIG_HOME:-$HOME/.config}/$OMARCHY_NVIM_APPNAME" ]; then
        err "退避先 ${XDG_CONFIG_HOME:-$HOME/.config}/$OMARCHY_NVIM_APPNAME が既にあるため退避しません"
        err "  $config_dir を手で片付けてから再実行してください"
        return
    fi
    for_each_nvim_dir stash_nvim_dir
}

# Omarchy が置いた設定ファイルのうち、dotfiles と同じパスのものを退避先へ移す。
# 対象と退避先は common.sh の for_each_omarchy_file が持つ (unlink.sh と共有)。
stash_omarchy_files() {
    step "Omarchy の設定ファイルを退避"
    for_each_omarchy_file stash_omarchy_file
}

stash_omarchy_file() {
    # stash_omarchy_file <src> <dest>
    # symlink (link 済み) や不在なら何もしない。退避先が既にあれば上書きしない。
    local src="$1" dest="$2"
    if [ -L "$src" ] || [ ! -f "$src" ]; then
        skip "$src (退避対象の実ファイルなし)"
        return
    fi
    if [ -e "$dest" ]; then
        warn "$dest が既にあるため $src は退避しません"
        return
    fi
    run mkdir -p "$(dirname "$dest")"
    run mv "$src" "$dest"
    info "moved: $src -> $dest"
}

stash_nvim_dir() {
    # stash_nvim_dir <src> <dest>
    local src="$1" dest="$2"
    [ -e "$src" ] || return 0
    if [ -e "$dest" ]; then
        warn "$dest が既にあるため $src は退避しません"
        return
    fi
    run mv "$src" "$dest"
    info "moved: $src -> $dest"
}

# overlay と同じパスのファイルがあれば一覧を出して偽を返す (common.sh の overlay 節を参照)
check_overlay_conflicts() {
    local conflicts
    conflicts=$(overlay_conflicts)
    [ -z "$conflicts" ] && return 0
    err "overlay とこのリポジトリ (または overlay どうし) が同じパスのファイルを持っています:"
    printf '%s\n' "$conflicts" | while read -r file; do err "  ~/$file"; done
    err "  どちらか一方へ寄せてから再実行してください (link は何も張っていません)"
    return 1
}

link_dirs() {
    step "ディレクトリ作成"
    for_each_userhome link_dirs_from
}

# userhome/ の構造に基づいて $HOME 配下のディレクトリを作成する。
# find の -printf は GNU 拡張なので、sed で相対パス化して代用する。
link_dirs_from() {
    # link_dirs_from <userhome/ のパス>
    (cd "$1" && find . -mindepth 1 -type d | sed 's|^./||') | while read -r dir; do
        [ -d "$HOME/$dir" ] && continue
        run mkdir -p "$HOME/$dir"
    done
}

link_files() {
    step "シンボリックリンク作成"
    for_each_userhome link_files_from
}

link_files_from() {
    # link_files_from <userhome/ のパス>
    # 衝突方針:
    #   - 既に同じリンクが張られている → skip (冪等)
    #   - 別のリンク先を指している symlink → warn して上書き (USERHOME 内に揃える)
    #   - 実ファイルがある → err して skip (ユーザー独自設定を絶対に壊さない)
    local userhome="$1" file target src link_dest
    userhome_files "$userhome" | while read -r file; do
        target="$HOME/$file"
        src="$userhome/$file"
        if [ -L "$target" ]; then
            link_dest=$(readlink "$target")
            if [ "$link_dest" = "$src" ]; then
                skip "~/$file (既に同じリンク)"
                continue
            fi
            warn "~/$file が別リンク先 ($link_dest) を指しているため上書きします"
        elif [ -e "$target" ]; then
            err "~/$file (実ファイルが既存) — symlink 作成を skip します"
            err "  必要なら ~/$file を退避 (別名にリネーム or 別パスへ移動) してから再実行してください"
            continue
        fi
        run ln -sfn "$src" "$target"
        info "symlink: ~/$file -> $src"
    done
}

link_shell_rc() {
    step "bashrc/zshrc 設定"
    # bash 向け (なければ作る)
    append_rc_blocks "$HOME/.bashrc"
    # zsh 向け (zsh ユーザーのみ、~/.zshrc が既存の場合だけ)
    if [ -f "$HOME/.zshrc" ]; then
        append_rc_blocks "$HOME/.zshrc"
    fi
}

append_rc_blocks() {
    # append_rc_blocks <rc>  (fish のブロックは exec するので必ず後に置く)
    append_rc_block "$1" "$RC_MARKER_BEGIN" "$RC_MARKER_END" .bashrc.common
    append_fish_block "$1"
}

# 手で書いた `fish` の行が残っていると、その fish を抜けた後に exec fish でもう一度 fish が
# 起動する。利用者の記述は書き換えず、消し方を表示して追記を見送る。
append_fish_block() {
    local rc="$1" lines
    lines=$(grep -nE '^[[:space:]]*(exec[[:space:]]+)?fish[[:space:]]*$' "$rc" 2>/dev/null | cut -d: -f1 | paste -sd, -) || true
    if [ -n "$lines" ]; then
        warn "$rc の $lines 行目が fish を起動しているため、exec fish のブロックを追記しません"
        warn "  その行を消してから link を再実行してください"
        return
    fi
    append_rc_block "$rc" "$RC_FISH_MARKER_BEGIN" "$RC_FISH_MARKER_END" .bashrc.exec-fish
}

# 追記ブロックは common.sh のマーカーで囲む。
# unlink.sh はこのマーカー間だけを削除するため、ユーザー独自の記述を壊さない。
append_rc_block() {
    # append_rc_block <rc> <開始マーカー> <終了マーカー> <読み込む $HOME 直下のファイル名>
    local rc="$1" begin="$2" end="$3" file="$4"
    if grep -qF "$begin" "$rc" 2>/dev/null; then
        skip "$rc は ~/$file を設定済み"
        return
    fi
    info "~/$file を読むブロックを $rc に追記"
    if [ "$DRY_RUN" = "1" ]; then
        info "[dry-run] would append block (5 lines + leading blank) to $rc"
        return
    fi
    {
        echo ""
        echo "$begin"
        echo "if [ -f ~/$file ]; then"
        echo "    source ~/$file"
        echo "fi"
        echo "$end"
    } >>"$rc"
}

link_entrypoints() {
    step "個人エントリポイント生成 (fish / nvim / gitconfig)"
    # 対象と雛形の内容は common.sh の for_each_entrypoint が持つ (unlink.sh と共有)。
    for_each_entrypoint create_entrypoint
}

# 個人エントリポイントを、未作成のときだけ「.common を取り込む 1 行」の雛形として生成する。
# bashrc/zshrc が source 行を自動追記するのと同じ思想を fish/nvim/git にも揃えたもの。
# 既存ファイル (実ファイル/symlink いずれも) には一切触れない (ユーザー設定を壊さない / 冪等)。
create_entrypoint() {
    # create_entrypoint <target> <content>
    local target="$1"
    local content="$2"
    if [ -e "$target" ] || [ -L "$target" ]; then
        skip "~/${target#"$HOME/"} (既存のため生成しない)"
        return
    fi
    if [ "$DRY_RUN" = "1" ]; then
        info "[dry-run] would create ~/${target#"$HOME/"} (1行: $(printf '%s' "$content" | head -n1))"
        return
    fi
    mkdir -p "$(dirname "$target")"
    printf '%s\n' "$content" >"$target"
    ok "created: ~/${target#"$HOME/"}"
}
