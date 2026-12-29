# shellcheck shell=bash
#
# `dotfiles.sh link` の実体。このリポジトリを $HOME に繋ぐ。
#
#   1. (Omarchy) Omarchy が置いた nvim / mise / herdr の設定を退避する (退避先は common.sh で定義)
#   2. `mise dot apply` で symlink、個人エントリポイント、rc の追記を配置する
#      (何を置くかは userhome/.config/mise/conf.d/dotfiles.toml)
#   3. mise に移す前の link が残したもの (rc の旧ブロック、壊れた symlink) を掃除する
#
# 実ファイルや overlay と同じパスでぶつかると、mise は何も張らずに止まる。
#
# 逆操作は unlink.sh。
#

cmd_link() {
    parse_opts link "$@"

    if [ "$DRY_RUN" = "1" ]; then
        step "link 開始 (DRY-RUN モード)"
    else
        step "link 開始"
    fi

    if ! check_clone_path; then
        return 1
    fi

    trust_mise_config

    if is_omarchy; then
        stash_omarchy_nvim
        stash_omarchy_files
    fi

    migrate_overlays_file

    step "mise dot apply"
    if [ "$DRY_RUN" = "1" ]; then
        # 退避や trust を実際には行っていないので、初回はぶつかって止まることがある
        mise_dot apply --dry-run || warn "mise dot apply --dry-run が失敗しました (上の退避などが済めば解消することがあります)"
    else
        mise_dot apply --yes
    fi

    step "以前の link が残したものの掃除"
    strip_legacy_rc_blocks
    warn_handwritten_fish
    clean_broken_links_all

    source_overlay link

    step "完了"
}

# dotfiles.toml の dotfiles.root は clone 先を固定で書いている。そこに無いと、mise は警告だけ出して
# symlink を張らずに成功してしまうので、先に止める。
check_clone_path() {
    local expected="$HOME/ghq/github.com/piplupflipper/dotfiles"
    [ -d "$expected/userhome" ] && return 0
    err "このリポジトリを $expected に置いてください (今の場所: $REPO_ROOT)"
    return 1
}

# 旧登録 (common.sh の OVERLAYS_FILE) の overlay を、group の宣言への symlink に置き換える。
# 一覧は消さずに残し、消してよいことを案内する。
migrate_overlays_file() {
    local root src dest="$HOME/$OVERLAY_CONFIG"
    [ -r "$OVERLAYS_FILE" ] || return 0
    step "overlay の登録を mise へ移す"
    while IFS= read -r root <&3; do
        src="$root/userhome/$OVERLAY_CONFIG"
        if [ ! -f "$src" ]; then
            warn "overlay $root に userhome/$OVERLAY_CONFIG が無いため配置しません (overlay を更新してください)"
        elif [ -e "$dest" ] || [ -L "$dest" ]; then
            skip "$dest (既存)"
        else
            run mkdir -p "$(dirname "$dest")"
            run ln -s "$src" "$dest"
            info "symlink: $dest -> $src"
        fi
    done 3< <(overlay_roots)
    info "$OVERLAYS_FILE はもう使いません。overlay が配置されていれば消してください"
}

# 手で書いた `fish` の行が残っていると、その fish を抜けた後に exec fish でもう一度 fish が
# 起動する。利用者の記述は書き換えず、消し方を案内する。
warn_handwritten_fish() {
    local rc lines
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
        lines=$(grep -nE '^[[:space:]]*(exec[[:space:]]+)?fish[[:space:]]*$' "$rc" 2>/dev/null | cut -d: -f1 | paste -sd, -) || true
        [ -n "$lines" ] || continue
        warn "$rc の $lines 行目が fish を起動しています。endotfiles-fish のブロックと重なるので消してください"
    done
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
