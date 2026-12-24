# shellcheck shell=bash
#
# dotfiles.sh の共通部品 (log.sh の次に source される)。
#
# link.sh と unlink.sh の両方が参照する定義 — エントリポイントの雛形、rc 追記の
# マーカー、掃除対象ディレクトリ — は、生成側と削除側でずれると逆操作が成立しなく
# なる。この手の定義は必ずここ 1 箇所に置き、両者から呼ぶこと。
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

# ========== 軽量プロファイル (setup --lite) ==========
# Raspberry Pi のような非力なホスト向けに mise のツールを絞る。
# 絞り方は host 側の ~/.config/mise/conf.d/lite.toml に置く disable_tools で、
# その実体は scripts/lib/mise-lite.toml。setup.sh が symlink を張り、unlink.sh が
# 同じ定義で外す。conf.d/ は userhome/ の管理外 (link はファイル単位で symlink を
# 張る) なので、Omarchy の conf.d/omarchy.toml と同じくホストごとに置ける。
# 参照するのは setup.sh / unlink.sh なので、common.sh 単体では未使用に見える
# shellcheck disable=SC2034
MISE_LITE_SRC="$DOTFILES_LIB_DIR/mise-lite.toml"

mise_lite_dest() {
    printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d/lite.toml"
}

# mise-lite.toml の disable_tools をカンマ区切りで出力する (MISE_DISABLE_TOOLS 環境変数の形)。
# setup は link より前に MISE_GLOBAL_CONFIG_FILE で repo の config.toml を直読みするが、
# この変数があると mise は ~/.config/mise/conf.d/ を読まない (2026-11-01 に mise 2026.8.14 で実測)。
# そのため setup 中の `mise install` には、symlink した lite.toml とは別に環境変数でも同じ一覧を渡す。
# 一覧は 1 行 1 項目 (2 スペース字下げ・末尾カンマ) で書く前提。taplo fmt がその形に揃える。
mise_lite_disable_tools_csv() {
    sed -n 's/^  "\(.*\)",$/\1/p' "$MISE_LITE_SRC" | paste -sd, -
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

# ========== 個人エントリポイント ==========
# 二段構造 (個人ファイル = 実体・dotfiles 管理外 / .common = symlink・共通) の個人側。
# link.sh が「.common を取り込む 1 行」だけの雛形を生成し、unlink.sh は内容が雛形の
# ままなら削除する (ユーザーが追記していれば保持)。
#
# for_each_entrypoint <fn>  -> 各エントリポイントについて fn <target> <content> を呼ぶ
for_each_entrypoint() {
    local fn="$1"
    "$fn" "$HOME/.config/fish/config.fish" \
        'source ~/.config/fish/config.common.fish'
    "$fn" "$HOME/.config/nvim/init.lua" \
        'dofile(vim.fn.stdpath("config") .. "/init.common.lua")'
    "$fn" "$HOME/.gitconfig" \
        "$(printf '[include]\n\tpath = ~/.gitconfig.common')"
}

# ========== rc 追記ブロック ==========
# link.sh が .bashrc / .zshrc にこのマーカーで囲んだブロックを追記し、unlink.sh は
# マーカー間だけを削除する (ユーザー独自の記述は壊さない)。
# 参照するのは link.sh / unlink.sh なので、common.sh 単体では未使用に見える
# shellcheck disable=SC2034
RC_MARKER_BEGIN="# >>> endotfiles >>>"
# shellcheck disable=SC2034
RC_MARKER_END="# <<< endotfiles <<<"
# 対話シェルを fish に置き換えるブロック (~/.bashrc.exec-fish を読む)。exec の後ろの行は
# 実行されないので、上のブロックとは分けて rc の末尾に置く。
# shellcheck disable=SC2034
RC_FISH_MARKER_BEGIN="# >>> endotfiles fish >>>"
# shellcheck disable=SC2034
RC_FISH_MARKER_END="# <<< endotfiles fish <<<"

# ========== 壊れたリンクの掃除 ==========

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
# cd するだけで "Config files ... are not trusted" が出る (link_dirs / link_files が
# find のために cd するので setup の途中で 2 回出る)。
# 信頼はマシンごとの状態なので、clone 先パスを持たない `mise trust` で与える。
trust_mise_config() {
    local config="$USERHOME/.config/mise/config.toml"
    command -v mise >/dev/null 2>&1 || return 0
    [ -f "$config" ] || return 0
    run mise trust --quiet "$config" || warn "mise trust に失敗 (userhome/ へ cd した際に not trusted 警告が出ます)"
}

# ========== overlay (追加の配置元) ==========
# 公開リポジトリに置けないファイル (社内固有の設定や skill など) は別のリポジトリに置き、
# link がこのリポジトリの userhome/ と同じ規則で $HOME へ symlink する。
# 配置元はホストごとの一覧ファイル (dotfiles 管理外) に 1 行 1 リポジトリで書く。
# 空行と # で始まる行は読み飛ばし、先頭の ~/ は $HOME に読み替える。
#
# overlay のリポジトリの構成:
#   userhome/                 このリポジトリの userhome/ と同じく $HOME に symlink される
#   overlay/<command>.sh      あれば setup / link / unlink の最後に source される (任意)
#
# このリポジトリと同じパスのファイルを overlay が持つと、どちらが張られるかが link の順で
# 決まってしまうため、link は何も張らずに止める。設定を上書きしたいときは読み込み口
# (fish の overlay.d/、~/.gitconfig.overlay、nvim の lua/overlay/) に別ファイルとして置く。
OVERLAYS_FILE="${ENDOTFILES_OVERLAYS_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/endotfiles/overlays}"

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

# for_each_userhome <fn>  -> このリポジトリ、overlay の順に fn <userhome/ のパス> を呼ぶ
# userhome/ の無い overlay (clone していないホスト等) は warn して飛ばす。
# fn が標準入力を読んでも一覧を食わないよう、一覧は fd 3 から読む。
for_each_userhome() {
    local fn="$1" root
    "$fn" "$USERHOME"
    while IFS= read -r root <&3; do
        if [ ! -d "$root/userhome" ]; then
            # overlay_conflicts が標準出力を一覧として読むので、警告は標準エラーへ出す
            warn "overlay $root に userhome/ が無いため飛ばします ($OVERLAYS_FILE)" >&2
            continue
        fi
        "$fn" "$root/userhome"
    done 3< <(overlay_roots)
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

# userhome_files <userhome/ のパス>  -> 配下のファイル (ディレクトリ以外) の相対パスを出力する
userhome_files() {
    (cd "$1" && find . -mindepth 1 -not -type d | sed 's|^./||')
}

# overlay_conflicts  -> このリポジトリと overlay (または overlay どうし) が両方持つ相対パスを出力する
overlay_conflicts() {
    for_each_userhome userhome_files | sort | uniq -d
}

# run_overlay_hooks <command>  -> 各 overlay の overlay/<command>.sh を source する
# overlay からは log.sh のヘルパー、$DRY_RUN / run()、$REPO_ROOT (このリポジトリ) と
# $OVERLAY_ROOT (その overlay のリポジトリ) が使える。
run_overlay_hooks() {
    local name="$1" OVERLAY_ROOT
    while IFS= read -r OVERLAY_ROOT <&3; do
        [ -f "$OVERLAY_ROOT/overlay/$name.sh" ] || continue
        step "overlay の $name ($OVERLAY_ROOT/overlay/$name.sh)"
        # shellcheck source=/dev/null
        . "$OVERLAY_ROOT/overlay/$name.sh"
    done 3< <(overlay_roots)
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
