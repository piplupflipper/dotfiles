# shellcheck shell=bash
#
# `dotfiles.sh setup` の実体。マシン側に要るものを入れる (Ubuntu/Omarchy/macOS 対応)。
#
#   1. OS 判定
#   2. OS パッケージ — 既定は不足の表示のみ。--system-deps で実インストール
#      (一覧は userhome/.config/mise/conf.d/packages.toml)
#   3. link (= $HOME への配置)
#   4. mise のツール/ランタイム一括導入 (一覧は userhome/.config/mise/config.toml)
#   5. mise に移す前の setup が入れたものの掃除
#
# link を先に行うのは、mise install が $HOME の設定 (このホストだけの conf.d/ も含む) を
# そのまま読めるようにするため。
#

cmd_setup() {
    local system_deps=0
    local arg
    for arg in "$@"; do
        case "$arg" in
            --system-deps) system_deps=1 ;;
            *)
                err "unknown option for 'setup': $arg"
                return 1
                ;;
        esac
    done

    step "setup 開始"

    step "OS 確認"
    detect_os

    trust_mise_config

    step "OS パッケージ"
    if [ "$system_deps" = 1 ]; then
        install_system_deps
    else
        check_system_deps
    fi
    check_unmanaged_deps

    # 個人 overlay は link より前に置く: link 側の overlay (fisher update 等) が
    # ここで導入したツールに依存できるようにするため。
    source_overlay setup

    step "dotfiles を $HOME に配置 (link)"
    cmd_link

    step "mise ツール導入"
    install_mise_tools

    step "以前の setup が入れたものの掃除"
    clean_legacy_tools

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

# ========== OS パッケージ ==========

# userhome/ の中で実行すると、$HOME にまだ何も無い初回でも conf.d/packages.toml が読まれる。
mise_packages() {
    mise -C "$USERHOME" bootstrap packages "$@"
}

# 不足があれば表示するだけ (sudo なし)
check_system_deps() {
    local status
    if status=$(mise_packages status --missing); then
        info "不足なし"
        return
    fi
    warn "不足している OS パッケージがあります (--system-deps を付けると入れます)"
    printf '%s\n' "$status" | grep -vE '(installed|skipped \(.*\))$' || true
}

install_system_deps() {
    # apt は一覧が古いと 404 になるので先に更新する。pacman の -Sy は部分更新になり
    # Arch では非推奨なので付けない (DB が古ければ pacman -Syu を先に)。
    local flags=(--yes)
    [ "$OS_KIND" = ubuntu ] && flags+=(--update)
    mise_packages apply "${flags[@]}"
    # libpq は keg-only で psql が PATH に出ないため force-link する
    if [ "$OS_KIND" = mac ] && ! command -v psql >/dev/null 2>&1; then
        brew link --force libpq || warn "brew link --force libpq に失敗 (psql が出ない場合は手動で)"
    fi
}

# packages.toml に載せていないもの
check_unmanaged_deps() {
    case "$OS_KIND" in
        ubuntu) require_or_warn docker docker.io ;;
        omarchy) require_or_warn docker "sudo pacman -S docker" ;;
        mac)
            require_or_warn docker "brew install --cask docker (or colima)"
            require_or_warn gcc "xcode-select --install"
            ;;
    esac
}

# ========== mise ツール ==========

install_mise_tools() {
    # glab は gitlab.com の API から取得される。環境変数 GITLAB_TOKEN に self-hosted GitLab の
    # PAT が入っていると、mise はそれを gitlab.com に送り、401 で全体が失敗する
    # (2026-12-30 に mise 2026.12.21 で確認)。PAT を外へ送らないためにも外す。
    # mise 専用の MISE_GITLAB_TOKEN は利用者が mise のために明示したものなので外さない。
    env -u GITLAB_TOKEN mise -C "$HOME" install --yes
    ok "mise ツール導入完了"
}

# ========== 以前の setup が入れたもの ==========

# mise に移す前は、debugpy を uv tool で、vscode-js-debug を ~/.local/share に入れていた。
# ~/.local/bin/debugpy-adapter は mise の shim より先に見つかるので、残すと古い版が使われる。
# ~/.local/bin の keifu-wt と独立リポジトリの CLI は、mise の postinstall が symlink に置き換える。
clean_legacy_tools() {
    local share="$HOME/.local/share" name
    if [ -d "$share/uv/tools/debugpy" ]; then
        mise -C "$HOME" exec -- uv tool uninstall debugpy || warn "uv tool uninstall debugpy に失敗"
    fi
    if [ -f "$share/vscode-js-debug/js-debug/src/dapDebugServer.js" ]; then
        rm -rf "$share/vscode-js-debug/js-debug"
        rmdir "$share/vscode-js-debug" 2>/dev/null || true
        info "removed: $share/vscode-js-debug/js-debug"
    fi
    for name in agentlog gwq-gc claude-profile dap-probe; do
        rm -f "$share/endotfiles/tools/$name"
    done
    rmdir "$share/endotfiles/tools" "$share/endotfiles" 2>/dev/null || true
}
