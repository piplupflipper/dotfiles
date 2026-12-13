# shellcheck shell=bash
#
# ローカルの追加処理: `dotfiles.sh link` の最後に
# source 実行される。$DRY_RUN / step/info/skip/warn ヘルパーは lib/ 由来を使う。

# fisher プラグイン更新 (fish_plugins の symlink を反映)。
# fisher 本体は setup.local.sh の install_fisher で配置される前提。
# link 単体で再実行されるユースケースも想定して、fisher 未導入なら skip する。
step "fisher プラグイン更新"
if command -v fish >/dev/null 2>&1 && [ -f "$HOME/.config/fish/functions/fisher.fish" ]; then
    if [ "$DRY_RUN" = "1" ]; then
        info "[dry-run] fish -c 'fisher update'"
    else
        fish -c 'fisher update' || warn "fisher update に失敗 (network/設定要確認)"
    fi
else
    skip "fish or fisher が未導入のため fisher update を skip (dotfiles.sh setup を先に実行)"
fi

# Omarchy の個人設定 (omarchy/ 以下、$HOME と同じ構造) を symlink する。
# omarchy/system/ は / 以下に置くファイルなので、ここでは張らない (後段で差分を案内する)。
# Omarchy が置いた実ファイルは <元のファイル名>.omarchy へ退避してから張る。
# 退避先が既にあれば実ファイルは動かさない (前回退避分や手作業の設定を壊さない)。
step "Omarchy の個人設定 (omarchy/)"
if is_omarchy; then
    omarchy_overlay_dir="$REPO_ROOT/omarchy"
    (cd "$omarchy_overlay_dir" && find . -mindepth 1 -path ./system -prune -o -not -type d -not -name README.md -print | sed 's|^./||') | while read -r file; do
        target="$HOME/$file"
        src="$omarchy_overlay_dir/$file"
        if [ -L "$target" ] && [ "$(readlink "$target")" = "$src" ]; then
            skip "~/$file (既に同じリンク)"
            continue
        fi
        if [ -e "$target" ] && [ ! -L "$target" ]; then
            if [ -e "$target.omarchy" ]; then
                err "~/$file.omarchy が既にあるため ~/$file の退避と symlink 作成を skip します"
                continue
            fi
            run mv "$target" "$target.omarchy"
            info "moved: ~/$file -> ~/$file.omarchy"
        fi
        run mkdir -p "$(dirname "$target")"
        run ln -sfn "$src" "$target"
        info "symlink: ~/$file -> omarchy/$file"
    done
else
    skip "Omarchy ではないため skip"
fi

# herdr-app の settings.json (windows/herdr-app/ を Windows と共有) は HackGen Console NF を指定している。
# Omarchy には入っていないので、無ければ AUR から入れるよう案内する。
step "herdr-app のフォント (HackGen Console NF)"
if is_omarchy; then
    if fc-list : family 2>/dev/null | grep -q 'HackGen Console NF'; then
        skip "HackGen Console NF (導入済み)"
    else
        warn "HackGen Console NF がありません。herdr-app の settings.json が指定しているので、次で入れてください:"
        info "  yay -S ttf-hackgen"
    fi
else
    skip "Omarchy ではないため skip"
fi

# Alt+Tab の切り替え (omarchy/.config/hypr/windows_like.lua) が使うプラグイン。
# シェルの中で動く第三者のコードなので自動では入れず、導入コマンドを案内する。
step "OmaSwitch (Alt+Tab)"
if is_omarchy; then
    if [ -f "$HOME/.config/omarchy/plugins/piyush.omaswitch/manifest.json" ]; then
        skip "OmaSwitch (導入済み)"
    else
        warn "OmaSwitch がありません。Alt+Tab は Omarchy の既定の動作になります。導入するには:"
        info "  omarchy plugin add https://github.com/piyush97/omaswitch.git --enable"
    fi
else
    skip "Omarchy ではないため skip"
fi

# 全画面の上にも出る dock (scripts/omarchy-dock.sh)。シェルを再起動するので、ここでは作らず案内だけする。
step "全画面でも出る dock"
if is_omarchy; then
    if "$REPO_ROOT/scripts/omarchy-dock.sh" --check; then
        skip "dock (最新)"
    else
        warn "dock が無いか、Omarchy の更新で古くなっています。作り直すには:"
        info "  $REPO_ROOT/scripts/omarchy-dock.sh"
    fi
else
    skip "Omarchy ではないため skip"
fi

# omarchy/system/ 以下 (/ と同じ構造) は sudo が要るので link では書き込まない。
# / 側と内容が違うものだけ、導入コマンドを案内する。
step "Omarchy のシステム設定 (omarchy/system/)"
if is_omarchy; then
    omarchy_system_dir="$REPO_ROOT/omarchy/system"
    (cd "$omarchy_system_dir" && find . -mindepth 1 -not -type d | sed 's|^./||') | while read -r file; do
        if cmp -s "$omarchy_system_dir/$file" "/$file"; then
            skip "/$file (同じ内容)"
            continue
        fi
        warn "/$file が omarchy/system/$file と異なります。導入するには:"
        info "  sudo install -Dm644 '$omarchy_system_dir/$file' '/$file'"
        case "$file" in
            etc/systemd/logind.conf.d/*) info "  sudo systemctl reload systemd-logind" ;;
            etc/udev/rules.d/*) info "  sudo udevadm control --reload-rules && sudo udevadm trigger --sysname-match=uinput" ;;
        esac
    done
else
    skip "Omarchy ではないため skip"
fi

# xremap (キーリマップ) を常駐させる。本体は mise (omarchy/.config/mise/conf.d/xremap.toml)、
# 設定は userhome/.config/xremap/config.yml、unit は userhome/.config/systemd/user/xremap.service。
# 入力デバイスの読み取りに input グループ、仮想デバイスの作成に udev ルール (omarchy/system/) が要る。
step "xremap"
if is_omarchy; then
    xremap_user=$(id -un)
    if ! id -nG | tr ' ' '\n' | grep -qx input; then
        warn "$xremap_user が input グループに入っていません。xremap はキーボードを読めないので、次を実行して再ログインしてください:"
        info "  sudo gpasswd -a $xremap_user input"
    fi
    # systemd のユーザーマネージャが読むのは本来の $HOME の unit だけ。
    # $HOME を差し替えている (tests/scripts の一時 HOME など) ときは触らない。
    if [ "$HOME" != "$(getent passwd "$xremap_user" | cut -d: -f6)" ]; then
        skip "xremap.service ($HOME は $xremap_user の本来の HOME ではないため enable しない)"
    elif systemctl --user is-enabled -q xremap.service 2>/dev/null; then
        skip "xremap.service (enable 済み)"
    else
        run systemctl --user daemon-reload
        run systemctl --user enable xremap.service
        info "enabled: xremap.service (次回ログインから起動。すぐ起動するなら systemctl --user start xremap.service)"
    fi
else
    skip "Omarchy ではないため skip"
fi
