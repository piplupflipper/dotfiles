# shellcheck shell=bash
#
# dotfiles.sh の共通部品 (log.sh の次に source される)。
#
# link.sh と unlink.sh の両方が参照する定義は、ずれると逆操作が成立しなくなるので、
# 必ずここ 1 箇所に置き、両者から呼ぶこと。
# $HOME に何を配置するかは userhome/.config/mise/conf.d/dotfiles.toml が持つ。
#

# ========== パス ==========
# 自身は scripts/lib/ 配下。macOS の readlink には -f が無いので cd + pwd で解決する。
DOTFILES_LIB_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPTS_DIR=$(cd "$DOTFILES_LIB_DIR/.." && pwd)
REPO_ROOT=$(cd "$SCRIPTS_DIR/.." && pwd)
USERHOME="$REPO_ROOT/userhome"

# ========== ディストリビューション ==========
# テストでは偽の os-release を差し込むため、パスを上書きできるようにしておく。
OS_RELEASE_FILE="${OS_RELEASE_FILE:-/etc/os-release}"

# os-release の ID (ubuntu / omarchy 等) を出力する。読めなければ空文字。
# source すると NAME 等を呼び出し元に撒くので、subshell で ID だけ取り出す。
os_release_id() {
    [ -r "$OS_RELEASE_FILE" ] || return 0
    (
        # shellcheck source=/dev/null
        . "$OS_RELEASE_FILE"
        printf '%s' "${ID:-}"
    )
}

is_omarchy() {
    [ "$(uname -s)" = Linux ] && [ "$(os_release_id)" = omarchy ]
}

# ========== Omarchy の nvim プロファイル ==========
# Omarchy は ~/.config/nvim に LazyVim の設定を実ファイルで置く。link は実ファイルを
# 上書きしないため、そのままでは dotfiles の nvim 設定が配置されない。
# link.sh はこれらを NVIM_APPNAME=nvim-omarchy 用の場所へ退避し (~/.local/bin/nvim-omarchy
# で起動できる)、unlink.sh は同じ定義を使って戻し方を案内する。
OMARCHY_NVIM_APPNAME=nvim-omarchy

# for_each_nvim_dir <fn>  -> nvim が使う XDG ディレクトリごとに fn <nvim側> <退避先> を呼ぶ
# config だけでなく data/state/cache も分けないと、lazy.nvim のプラグインや lockfile が
# 2 つの設定で混ざる。
for_each_nvim_dir() {
    local fn="$1" base
    for base in \
        "${XDG_CONFIG_HOME:-$HOME/.config}" \
        "${XDG_DATA_HOME:-$HOME/.local/share}" \
        "${XDG_STATE_HOME:-$HOME/.local/state}" \
        "${XDG_CACHE_HOME:-$HOME/.cache}"; do
        "$fn" "$base/nvim" "$base/$OMARCHY_NVIM_APPNAME"
    done
}

# ========== Omarchy が初期配置する設定ファイル ==========
# Omarchy は dotfiles と同じパスに設定ファイルを実ファイルで置く。link は実ファイルを
# 上書きしないので、link.sh が先に退避先へ移し、unlink.sh は戻し方を案内する。
#
# for_each_omarchy_file <fn>  -> fn <Omarchy の置き場所> <退避先> を呼ぶ
#   mise : Omarchy が mise で入れた claude / codex 等を残すため、conf.d へ移して
#          dotfiles の config.toml と併用する (重複したツールは config.toml 側が勝つ)。
#   herdr: Omarchy の tmux 設定に合わせた初期設定。dotfiles 側を優先して脇へ退ける。
for_each_omarchy_file() {
    local fn="$1" config="${XDG_CONFIG_HOME:-$HOME/.config}"
    "$fn" "$config/mise/config.toml" "$config/mise/conf.d/omarchy.toml"
    "$fn" "$config/herdr/config.toml" "$config/herdr/config.toml.omarchy"
}

# ========== dry-run ==========

DRY_RUN=0

# parse_opts <command-name> "$@"
# --dry-run / -n だけを解釈する。未知のオプションは落とす。
parse_opts() {
    local cmd="$1"
    shift
    local arg
    for arg in "$@"; do
        case "$arg" in
            --dry-run | -n) DRY_RUN=1 ;;
            *)
                err "unknown option for '$cmd': $arg"
                return 1
                ;;
        esac
    done
}

# 副作用のあるコマンドを wrap (dry-run 時は何もせず予告だけ表示)
run() {
    if [ "$DRY_RUN" = "1" ]; then
        info "[dry-run] $*"
    else
        "$@"
    fi
}

# ========== mise dot ==========

# userhome/ の中で実行すると、$HOME にまだ何も無い初回でも
# userhome/.config/mise/conf.d/dotfiles.toml が読まれる。
mise_dot() {
    if ! command -v mise >/dev/null 2>&1; then
        err "mise が見つかりません (readme.md のインストール手順を参照)"
        return 1
    fi
    mise -C "$USERHOME" dot "$@"
}

# 無いときだけ作る個人エントリポイント。ホスト固有の設定が追記されていることがある。
# shellcheck disable=SC2034
ENTRYPOINTS=("$HOME/.config/fish/config.fish" "$HOME/.config/nvim/init.lua" "$HOME/.gitconfig")

# overlay の group を宣言するファイル。overlay のリポジトリの userhome/ にも同じ相対パスで置く。
# shellcheck disable=SC2034
OVERLAY_CONFIG=.config/mise/conf.d/overlay.toml

# ========== rc の旧ブロック ==========
# mise に移す前の link が .bashrc / .zshrc に追記していたブロック。今は mise が
# `# >>> mise:endotfiles >>>` のブロックを書くので、二重に読まれないよう取り除く。
strip_legacy_rc_blocks() {
    local rc tmp
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
        [ -f "$rc" ] || continue
        grep -qE '^# >>> endotfiles( fish)? >>>$' "$rc" || continue
        if [ "$DRY_RUN" = "1" ]; then
            info "[dry-run] would strip legacy endotfiles blocks from $rc"
            continue
        fi
        tmp=$(mktemp)
        awk '
            $0 == "# >>> endotfiles >>>"      { stop = "# <<< endotfiles <<<"; next }
            $0 == "# >>> endotfiles fish >>>" { stop = "# <<< endotfiles fish <<<"; next }
            stop && $0 == stop                { stop = ""; next }
            stop                              { next }
                                              { print }
        ' "$rc" >"$tmp"
        # mv だと権限が mktemp の 600 に変わり、rc が symlink のときに実ファイルへ置き換わる
        cat "$tmp" >"$rc"
        rm "$tmp"
        info "旧 endotfiles ブロックを削除: $rc"
    done
}

# ========== 壊れたリンクの掃除 ==========
# mise は自分が張ったリンクしか外さない。mise に移す前の link が張り、その後に元のファイルが
# 消えたリンクはここで外す。

# 削除対象は「USERHOME (と overlay の userhome/) 配下を指していた壊れたリンク」のみ。
# ユーザー独自の壊れたリンク (NFS マウントを外したもの等) は保持する。
# find -xtype は GNU 拡張なので、-type l で列挙して -e で存在チェックする。
clean_broken_links() {
    # clean_broken_links <dir> [find オプション...]
    local dir="$1"
    shift
    [ -d "$dir" ] || return 0
    find "$dir" "$@" -type l | while read -r link; do
        [ -e "$link" ] && continue
        if is_managed_link_dest "$(readlink "$link")"; then
            run rm "$link"
            info "removed: $link"
        else
            skip "$link (USERHOME 外を指す壊れたリンク、保持)"
        fi
    done
}

# symlink を張りうる場所をまとめて掃除する。link.sh / unlink.sh 共用。
clean_broken_links_all() {
    local dir
    for dir in "$HOME/.config/fish" "$HOME/.config/nvim" "$HOME/.claude/skills" "$HOME/.claude/rules" "$HOME/.local/bin"; do
        clean_broken_links "$dir"
    done
    # $HOME 直下 (~/.tmux.local.conf 等、userhome 直下ファイルの symlink) も対象。
    # 再帰させると全ホームを走査してしまうため -maxdepth 1 で直下のみ
    clean_broken_links "$HOME" -maxdepth 1
}

# ========== mise の config 信頼 ==========

# userhome/.config/mise/config.toml は $HOME 側では global config (常に信頼される) だが、
# リポジトリ側では「userhome/ ディレクトリの project config」として mise に発見される。
# project config は明示的な信頼が要るため、mise を activate したシェルで userhome/ へ
# cd するだけで "Config files ... are not trusted" が出る (mise_dot も userhome/ で実行する)。
# 信頼はマシンごとの状態なので、clone 先パスを持たない `mise trust` で与える。
trust_mise_config() {
    local config
    command -v mise >/dev/null 2>&1 || return 0
    for config in "$USERHOME/.config/mise/config.toml" "$USERHOME/.config/mise/conf.d/dotfiles.toml"; do
        run mise trust --quiet "$config" || warn "mise trust に失敗 (userhome/ へ cd した際に not trusted 警告が出ます)"
    done
}

# ========== overlay の旧登録 ==========
# mise に移す前は、overlay のリポジトリを ~/.config/endotfiles/overlays に 1 行 1 つ書いていた。
# link がこの一覧から OVERLAY_CONFIG への symlink を張り、mise の group へ移す。
# 空行と # で始まる行は読み飛ばし、先頭の ~/ は $HOME に読み替える。
OVERLAYS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/endotfiles/overlays"

# overlay_roots -> 一覧に書かれた overlay のリポジトリのパスを 1 行ずつ出力する
overlay_roots() {
    [ -r "$OVERLAYS_FILE" ] || return 0
    local line
    while IFS= read -r line || [ -n "$line" ]; do
        # 前後の空白を落とす
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        case "$line" in
            "" | "#"*) continue ;;
            "~/"*) line="$HOME/${line#"~/"}" ;;
        esac
        printf '%s\n' "$line"
    done <"$OVERLAYS_FILE"
}

# is_managed_link_dest <リンク先>  -> link が張ったリンクの先 (いずれかの userhome/ 配下) なら真
is_managed_link_dest() {
    local dest="$1" root
    case "$dest" in "$USERHOME"/*) return 0 ;; esac
    while IFS= read -r root; do
        case "$dest" in "$root/userhome"/*) return 0 ;; esac
    done < <(overlay_roots)
    return 1
}

# ========== 個人 overlay ==========

# scripts/<name>.local.sh があれば source 実行する。
# overlay からは log.sh のヘルパーと $DRY_RUN / run() がそのまま使える。
source_overlay() {
    # source_overlay <name>
    local overlay="$SCRIPTS_DIR/$1.local.sh"
    [ -f "$overlay" ] || return 0
    step "ローカル overlay ($1.local.sh)"
    # shellcheck source=/dev/null
    . "$overlay"
}
