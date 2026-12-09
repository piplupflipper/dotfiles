# shellcheck shell=bash
#
# `dotfiles.sh setup` の実体。マシン側に要るものを入れる (Ubuntu/Omarchy/macOS 対応)。
#
#   1. OS 判定
#   2. OS 固有パッケージ (apt / pacman / brew) — 既定は存在確認のみ。--system-deps で実インストール
#   3. mise 管理のツール/ランタイム一括導入
#   4. nvim-dap 用 adapter (debugpy / vscode-js-debug)
#   5. keifu-wt (piplupflipper/keifu の keifu-wt ブランチを cargo install)
#   6. 独立リポジトリの CLI (agentlog など) をタグ固定で ~/.local/bin へ導入
#   7. 最後に link (= $HOME への配置) を実行する
#
# --lite (Raspberry Pi 等の非力なホスト向け) では、mise の軽量プロファイル
# (common.sh の MISE_LITE_SRC) を ~/.config/mise/conf.d/lite.toml へ symlink して
# disable_tools でツールを絞り、4 と 5 は飛ばす。
#
# $HOME への配置そのものは link.sh の責務。ここでは「マシンに何を入れるか」だけを扱う。
#

# ========== バージョン pin ==========
# mise 管理外で導入する DAP adapter も具体バージョンに固定する
# (userhome/.config/mise/config.toml と同じサプライチェーン対策方針。
#  更新時はここを書き換えてから commit する)
DEBUGPY_VERSION="1.8.20"
VSCODE_JS_DEBUG_VERSION="v1.117.0"

# GitHub の独立リポジトリで管理する CLI (<名前>:<タグ>)。リポジトリのルートに同名の実行ファイルがある。
# 更新時はタグを書き換えて setup を再実行する (bash 3.2 の macOS でも動くよう連想配列は使わない)
STANDALONE_TOOLS=(
    agentlog:v0.1.0
    gwq-gc:v0.1.0
    claude-profile:v0.1.0
    dap-probe:v0.1.0
)
# 独立リポジトリは public なので https で取得する (認証が要らない)
STANDALONE_TOOLS_URL_BASE="https://github.com/piplupflipper"

# --lite が指定されたか (install_declared_mise_tools がコアランタイムの選択に使う)
SETUP_LITE=0

cmd_setup() {
    local system_deps=0
    local arg
    for arg in "$@"; do
        case "$arg" in
            --system-deps) system_deps=1 ;;
            --lite) SETUP_LITE=1 ;;
            *)
                err "unknown option for 'setup': $arg"
                return 1
                ;;
        esac
    done

    step "setup 開始"
    if [ "$SETUP_LITE" = 1 ]; then
        info "軽量プロファイル (--lite): mise のツールを絞り、DAP adapter と keifu-wt は導入しない"
    fi

    step "OS 確認"
    detect_os

    if [ "$SETUP_LITE" = 1 ]; then
        # link 後の通常のシェルでは、この conf.d/lite.toml の disable_tools が `mise install` や
        # `mise ls` にそのまま効く。setup 中の mise install への渡し方は mise_install_without_gitlab_token 参照
        step "mise の軽量プロファイル配置 (--lite)"
        link_mise_lite_config
    fi

    if [ "$system_deps" = 1 ]; then
        step "システム依存パッケージ導入 (--system-deps)"
        install_system_deps
    fi

    step "既存ツール確認"
    ensure_preinstalled

    step "mise ツール導入"
    # install_declared_mise_tools が mise activate する前に信頼を与える。
    # 与えないと、以降 userhome/ へ cd するたびに not trusted で落ちる (common.sh 参照)
    trust_mise_config
    install_declared_mise_tools

    if [ "$SETUP_LITE" = 1 ]; then
        step "DAP adapter / keifu-wt 導入"
        skip "--lite では導入しない (開発用で、keifu-wt は rust でのビルドが重い)"
    else
        step "DAP adapter 導入"
        install_dap_adapters

        step "keifu-wt 導入"
        install_keifu_wt
    fi

    step "独立リポジトリの CLI 導入"
    install_standalone_tools

    # 個人 overlay は link より前に置く: link 側の overlay (fisher update 等) が
    # ここで導入したツールに依存できるようにするため。
    source_overlay setup
    run_overlay_hooks setup

    step "dotfiles を $HOME に配置 (link)"
    cmd_link

    step "setup 完了"
    info "新しい fish/tmux セッションで mise activate が反映されます"
    info "\`exec fish\` または ssh 接続し直してください"
}

# ========== ヘルパー ==========

# OS 種別 (ubuntu | omarchy | mac) を $OS_KIND に設定
# Linux はパッケージマネージャ (apt / pacman) が違うのでディストリビューション単位で分ける。
# 想定しているのは Ubuntu と Omarchy だけなので、他の Debian/Arch 系も通さない。
detect_os() {
    case "$(uname -s)" in
        Linux)
            case "$(os_release_id)" in
                ubuntu)
                    OS_KIND=ubuntu
                    info "OS: Ubuntu Linux"
                    ;;
                omarchy)
                    OS_KIND=omarchy
                    info "OS: Omarchy (Arch Linux)"
                    ;;
                *)
                    err "Linux は Ubuntu と Omarchy のみサポートしています (ID=$(os_release_id))"
                    exit 1
                    ;;
            esac
            ;;
        Darwin)
            OS_KIND=mac
            info "OS: macOS"
            ;;
        *)
            err "未対応の OS: $(uname -s)"
            exit 1
            ;;
    esac
}

require_or_warn() {
    # require_or_warn <command> [install-hint]
    local cmd="$1"
    local hint="${2:-$cmd}"
    if command -v "$cmd" >/dev/null 2>&1; then
        info "$cmd: OK"
    else
        warn "$cmd が見つかりません (手動で $hint をインストールしてください)"
    fi
}

maybe_sudo() {
    # root ならそのまま、非 root なら sudo 経由で実行する。どちらも無理ならエラー。
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        err "root でも sudo でもないため実行できません: $*"
        return 1
    fi
}

# ========== OS パッケージ ==========

ensure_preinstalled() {
    case "$OS_KIND" in
        ubuntu) ensure_preinstalled_ubuntu ;;
        omarchy) ensure_preinstalled_omarchy ;;
        mac) ensure_preinstalled_mac ;;
    esac
}

ensure_preinstalled_ubuntu() {
    # apt で別途入れてあるもの。既定では touch しない (sudo 回避)
    require_or_warn mise mise
    require_or_warn gcc build-essential
    require_or_warn make build-essential
    require_or_warn batcat bat
    require_or_warn fdfind fd-find
    require_or_warn docker docker.io
    require_or_warn tmux tmux
    require_or_warn fish fish
    require_or_warn git git
    require_or_warn less less
    require_or_warn jq jq
    require_or_warn psql postgresql-client
    require_or_warn fzf fzf
    require_or_warn convert imagemagick
}

ensure_preinstalled_omarchy() {
    # pacman で別途入れてあるもの。Arch はバイナリ名がそのまま bat / fd になる。
    # Omarchy は mise と docker を標準で入れている。
    require_or_warn mise "sudo pacman -S mise"
    require_or_warn gcc "sudo pacman -S base-devel"
    require_or_warn make "sudo pacman -S base-devel"
    require_or_warn bat "sudo pacman -S bat"
    require_or_warn fd "sudo pacman -S fd"
    require_or_warn docker "sudo pacman -S docker"
    require_or_warn tmux "sudo pacman -S tmux"
    require_or_warn fish "sudo pacman -S fish"
    require_or_warn git "sudo pacman -S git"
    require_or_warn less "sudo pacman -S less"
    require_or_warn jq "sudo pacman -S jq"
    require_or_warn psql "sudo pacman -S postgresql-libs"
    require_or_warn fzf "sudo pacman -S fzf"
    require_or_warn magick "sudo pacman -S imagemagick"
}

ensure_preinstalled_mac() {
    # brew で別途入れてあるもの。既定では touch しない
    # (brew bundle で一括管理したい場合は Brewfile を別途用意して `brew bundle` を実行)
    require_or_warn brew "Homebrew (https://brew.sh/)"
    require_or_warn mise "brew install mise"
    require_or_warn gcc "xcode-select --install"
    require_or_warn make "xcode-select --install"
    require_or_warn bat "brew install bat"
    require_or_warn fd "brew install fd"
    require_or_warn docker "brew install --cask docker (or colima)"
    require_or_warn tmux "brew install tmux"
    require_or_warn fish "brew install fish"
    require_or_warn git "brew install git"
    require_or_warn less less
    require_or_warn jq "brew install jq"
    require_or_warn psql "brew install libpq && brew link --force libpq"
    require_or_warn fzf "brew install fzf"
    require_or_warn magick "brew install imagemagick"
}

# --system-deps 指定時に、不足している OS パッケージを実インストールする。
# 対象は ensure_preinstalled_* とほぼ同じだが、docker.io (daemon/グループ設定が
# 環境依存) と C toolchain の実体 (ubuntu=build-essential / omarchy=base-devel は入れるが、
# mac=Xcode CLT は GUI が要るため入れない) の扱いだけ OS 側で分ける。mise は setup の前提なので対象外。
install_system_deps() {
    case "$OS_KIND" in
        ubuntu) install_system_deps_ubuntu ;;
        omarchy) install_system_deps_omarchy ;;
        mac) install_system_deps_mac ;;
    esac
}

install_system_deps_ubuntu() {
    # apt で導入。docker.io は対象外 (ensure_preinstalled_ubuntu の warn hint のまま)。
    # gcc/make は build-essential にまとめ、それ以外は「コマンド名:パッケージ名」で判定する。
    local missing=() pair cmd pkg
    if ! command -v gcc >/dev/null 2>&1 || ! command -v make >/dev/null 2>&1; then
        missing+=(build-essential)
    fi
    for pair in batcat:bat fdfind:fd-find tmux:tmux fish:fish git:git less:less jq:jq psql:postgresql-client fzf:fzf convert:imagemagick; do
        cmd=${pair%%:*}
        pkg=${pair##*:}
        command -v "$cmd" >/dev/null 2>&1 || missing+=("$pkg")
    done

    if [ ${#missing[@]} -eq 0 ]; then
        ok "apt: 追加インストール不要 (対象パッケージは導入済み)"
        return
    fi

    info "apt install: ${missing[*]}"
    maybe_sudo apt-get update
    maybe_sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing[@]}"
    ok "apt install 完了: ${missing[*]}"
}

install_system_deps_omarchy() {
    # pacman で導入。docker は Ubuntu と同じく対象外 (daemon/グループ設定が環境依存)。
    # gcc/make は base-devel にまとめ、psql はクライアントだけの postgresql-libs に入っている。
    # -Sy は付けない (Arch では部分更新になり非推奨。DB が古ければ pacman -Syu を先に)。
    local missing=() pair cmd pkg
    if ! command -v gcc >/dev/null 2>&1 || ! command -v make >/dev/null 2>&1; then
        missing+=(base-devel)
    fi
    for pair in bat:bat fd:fd tmux:tmux fish:fish git:git less:less jq:jq psql:postgresql-libs fzf:fzf magick:imagemagick; do
        cmd=${pair%%:*}
        pkg=${pair##*:}
        command -v "$cmd" >/dev/null 2>&1 || missing+=("$pkg")
    done

    if [ ${#missing[@]} -eq 0 ]; then
        ok "pacman: 追加インストール不要 (対象パッケージは導入済み)"
        return
    fi

    info "pacman -S: ${missing[*]}"
    maybe_sudo pacman -S --needed --noconfirm "${missing[@]}"
    ok "pacman install 完了: ${missing[*]}"
}

install_system_deps_mac() {
    # brew で導入 (sudo 不要)。docker (cask/daemon) と gcc/make (xcode-select) は対象外。
    if ! command -v brew >/dev/null 2>&1; then
        err "brew が無いため --system-deps を実行できません (https://brew.sh/)"
        return 1
    fi
    local missing=() pair cmd formula want_libpq=0
    for pair in bat:bat fd:fd tmux:tmux fish:fish git:git jq:jq fzf:fzf psql:libpq magick:imagemagick; do
        cmd=${pair%%:*}
        formula=${pair##*:}
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$formula")
            if [ "$formula" = libpq ]; then want_libpq=1; fi
        fi
    done

    if [ ${#missing[@]} -eq 0 ]; then
        ok "brew: 追加インストール不要 (対象 formula は導入済み)"
        return
    fi

    info "brew install: ${missing[*]}"
    brew install "${missing[@]}"
    # libpq は keg-only で psql が PATH に出ないため force-link する (ensure_preinstalled_mac の hint と同じ)
    if [ "$want_libpq" = 1 ]; then
        brew link --force libpq || warn "brew link --force libpq に失敗 (psql が出ない場合は手動で)"
    fi
    ok "brew install 完了: ${missing[*]}"
}

# ========== mise ツール ==========

install_declared_mise_tools() {
    # ツール一覧・バージョンは dotfiles 側の config.toml (SoT) に一元化してあるので、
    # ここでは個別のツール名/バージョンを持たず `mise install` するだけ。
    # link (symlink 作成) より前に走るため、MISE_GLOBAL_CONFIG_FILE で実体パスを直読みする。
    local mise_config="$REPO_ROOT/userhome/.config/mise/config.toml"

    eval "$(mise activate bash || true)"

    # npm:/pipx: backend は node/python の実行環境が前提のため、先に確定させる
    # (rust/go は他ツールの source build 用の土台として同じタイミングで入れておく)。
    # --lite では rust/go を名指ししない: 名指しした `mise install` は disable_tools を無視して
    # 入れてしまう (しかも pin も無視して latest になる。2026-11-01 に mise 2026.8.14 で実測)。
    local core_runtimes=(node python rust go)
    if [ "$SETUP_LITE" = 1 ]; then
        core_runtimes=(node python)
    fi
    info "コアランタイム (${core_runtimes[*]}) を導入..."
    mise_install_without_gitlab_token "$mise_config" "${core_runtimes[@]}"

    info "config.toml 記載ツールを一括導入..."
    mise_install_without_gitlab_token "$mise_config"
    ok "mise ツール導入完了"
}

mise_install_without_gitlab_token() {
    # glab は mise の registry で gitlab:gitlab-org/cli backend に解決され、gitlab.com の API から取得される。
    # この backend は環境変数 GITLAB_TOKEN があると gitlab.com にもそれを付けて問い合わせる。
    # 本リポジトリは gitlab.nvim / glab 用に self-hosted GitLab の PAT を GITLAB_TOKEN へ入れる運用で、
    # その PAT は gitlab.com では無効なため 401 になり、set -e で setup 全体が止まる。
    # PAT を gitlab.com へ送らないためにも、mise install の間だけ外す (subshell なので呼び出し元には残る)。
    # mise 専用の MISE_GITLAB_TOKEN は利用者が mise のために明示したものなので外さない。
    local mise_config="$1"
    shift
    (
        unset GITLAB_TOKEN
        # --lite: MISE_GLOBAL_CONFIG_FILE があると conf.d/lite.toml が読まれないので、
        # 同じ一覧を MISE_DISABLE_TOOLS でも渡す (common.sh の mise_lite_disable_tools_csv 参照)
        if [ "$SETUP_LITE" = 1 ]; then
            MISE_DISABLE_TOOLS=$(mise_lite_disable_tools_csv)
            export MISE_DISABLE_TOOLS
        fi
        MISE_GLOBAL_CONFIG_FILE="$mise_config" mise install "$@"
    )
}

# ========== 軽量プロファイル (--lite) ==========

# scripts/lib/mise-lite.toml を ~/.config/mise/conf.d/lite.toml へ symlink する (定義は common.sh)。
# 実ファイルや別のリンク先が既にあれば、利用者のものなので触らずに失敗させる
# (--lite を頼まれたのに絞れないまま全部入れてしまうより、ここで止める)。
link_mise_lite_config() {
    local dest
    dest=$(mise_lite_dest)
    if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$MISE_LITE_SRC" ]; then
        skip "$dest (既に同じリンク)"
        return 0
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        err "$dest が既にあるため --lite の設定を置けません"
        err "  退避 (別名にリネーム or 別パスへ移動) してから再実行してください"
        return 1
    fi
    run mkdir -p "$(dirname "$dest")"
    run ln -s "$MISE_LITE_SRC" "$dest"
    info "linked: $dest -> $MISE_LITE_SRC"
}

# ========== DAP adapter ==========

install_dap_adapters() {
    # nvim-dap 用の adapter バイナリ。mason は使わず、各エコシステム標準で導入。
    # TS DAP launch 用の tsx (npm:tsx) は config.toml 側で管理 (install_declared_mise_tools)
    install_debugpy
    install_vscode_js_debug
}

install_debugpy() {
    # Python DAP: debugpy。`uv tool install` で ~/.local/bin に debugpy-adapter を配置。
    if command -v debugpy-adapter >/dev/null 2>&1 || [ -x "$HOME/.local/bin/debugpy-adapter" ]; then
        skip "uv tool 済み: debugpy"
        return
    fi
    # uv は mise 管理ツール。link (symlink 作成) より前に走るため、この時点では
    # ~/.config/mise/config.toml がまだ無く、素の `mise activate` では uv を含む config を
    # 見つけられず command not found になる。install_declared_mise_tools と同様に repo の
    # config を直読みし、`mise exec` 経由で uv を解決する。
    local mise_config="$REPO_ROOT/userhome/.config/mise/config.toml"
    info "installing debugpy via uv tool..."
    MISE_GLOBAL_CONFIG_FILE="$mise_config" mise exec -- uv tool install "debugpy==$DEBUGPY_VERSION"
    ok "installed: debugpy $DEBUGPY_VERSION (debugpy-adapter)"
}

install_vscode_js_debug() {
    # JS/TS DAP: microsoft/vscode-js-debug の release tarball を ~/.local/share に展開。
    # mason は使わず、GitHub release を直接取得 (npm 配布が無いため)。
    local dest_dir="$HOME/.local/share/vscode-js-debug"
    local entry="$dest_dir/js-debug/src/dapDebugServer.js"
    if [ -f "$entry" ]; then
        skip "vscode-js-debug 済み: $entry"
        return
    fi
    # latest API は使わず pin したバージョンの asset URL を直接組み立てる
    local asset_url="https://github.com/microsoft/vscode-js-debug/releases/download/${VSCODE_JS_DEBUG_VERSION}/js-debug-dap-${VSCODE_JS_DEBUG_VERSION}.tar.gz"
    info "downloading: $asset_url"
    mkdir -p "$dest_dir"
    if ! curl -fsSL "$asset_url" | tar -xz -C "$dest_dir"; then
        warn "vscode-js-debug のダウンロード/展開に失敗しました (network? version=$VSCODE_JS_DEBUG_VERSION)"
        return
    fi
    if [ -f "$entry" ]; then
        ok "installed: vscode-js-debug ($entry)"
    else
        warn "展開後に $entry が見つかりません (asset 構造が変わった可能性)"
    fi
}

# ========== keifu-wt ==========

install_keifu_wt() {
    # keifu-wt: commit グラフ TUI (trasta298/keifu) の個人 fork (piplupflipper/keifu の keifu-wt ブランチ)。
    # 読み取りと worktree 移動の専用ツール。リリースを作っていないので、cargo でソースから入れる。
    # upstream の keifu (mise 管理) とはバイナリ名が違うので同居できる。
    # ~/.local/bin は keifu-open 等の補助スクリプトと同じ場所で、PATH に入っている。
    local bin_path="$HOME/.local/bin/keifu-wt"
    if [ -x "$bin_path" ]; then
        skip "keifu-wt 済み: $bin_path (更新するときは消してから再実行)"
        return
    fi
    # cargo は mise 管理の rust。link (symlink 作成) より前に走るため、install_debugpy と同様に
    # repo の config を直読みし、`mise exec` 経由で cargo を解決する。
    local mise_config="$REPO_ROOT/userhome/.config/mise/config.toml"
    if ! MISE_GLOBAL_CONFIG_FILE="$mise_config" mise exec -- cargo --version >/dev/null 2>&1; then
        warn "cargo が無いため keifu-wt を skip (mise の rust 導入を確認)"
        return
    fi
    info "installing keifu-wt (cargo install、数分かかる)..."
    if MISE_GLOBAL_CONFIG_FILE="$mise_config" mise exec -- cargo install \
        --git https://github.com/piplupflipper/keifu.git --branch keifu-wt \
        --bin keifu-wt --locked --root "$HOME/.local" keifu; then
        ok "installed: keifu-wt ($bin_path)"
    else
        warn "keifu-wt の install に失敗 (network を確認)"
    fi
}

# ========== 独立リポジトリの CLI ==========

install_standalone_tools() {
    local entry
    for entry in "${STANDALONE_TOOLS[@]}"; do
        install_standalone_tool "${entry%%:*}" "${entry#*:}"
    done
}

install_standalone_tool() {
    # install_standalone_tool <名前> <タグ>
    # 入れたタグを ~/.local/share/endotfiles/tools/ に記録し、タグが変わったときだけ入れ直す。
    local name="$1" tag="$2"
    local bin_path="$HOME/.local/bin/$name"
    local stamp_dir="$HOME/.local/share/endotfiles/tools"
    if [ -x "$bin_path" ] && [ ! -L "$bin_path" ] && [ "$(cat "$stamp_dir/$name" 2>/dev/null)" = "$tag" ]; then
        skip "$name 済み: $tag"
        return
    fi
    local tmp
    tmp="$(mktemp -d)"
    # BatchMode: 鍵が無いホストで passphrase や host key の確認に止まらず失敗させる
    if GIT_SSH_COMMAND="ssh -o BatchMode=yes" GIT_TERMINAL_PROMPT=0 git clone --quiet --depth 1 --branch "$tag" \
        "$STANDALONE_TOOLS_URL_BASE/$name.git" "$tmp/$name" && [ -f "$tmp/$name/$name" ]; then
        mkdir -p "$HOME/.local/bin" "$stamp_dir"
        # 以前の symlink (dotfiles 管理だったころのもの) を辿って書き込まないよう先に消す
        rm -f "$bin_path"
        install -m 755 "$tmp/$name/$name" "$bin_path"
        printf '%s\n' "$tag" >"$stamp_dir/$name"
        ok "installed: $name $tag ($bin_path)"
    else
        warn "$name の install に失敗 (GitHub への SSH 認証と network を確認)"
    fi
    rm -rf "$tmp"
}
