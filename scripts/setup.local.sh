# shellcheck shell=bash
#
# ローカルの追加処理: `dotfiles.sh setup` の link の前に
# source 実行される。info/ok/skip 等のヘルパーは lib/log.sh 由来を使う。

install_fisher() {
    # fish plugin manager。`~/.config/fish/functions/fisher.fish` に curl で配置する。
    # plugin リスト (fish_plugins) は dotfiles 側で symlink され、link 側の
    # overlay (link.local.sh) が `fisher update` を実行する。
    local fisher_path="$HOME/.config/fish/functions/fisher.fish"
    if [ -f "$fisher_path" ]; then
        skip "fisher 済み: $fisher_path"
        return
    fi
    info "installing fisher (fish plugin manager)..."
    mkdir -p "$HOME/.config/fish/functions"
    curl -fsSL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish -o "$fisher_path"
    ok "installed: fisher ($fisher_path)"
}

install_fisher
