#!/bin/bash
#
# scripts/lib の OS 判定と Omarchy 対応 (nvim / mise / herdr 設定の退避・rc 追記) のテスト。
# 実際の $HOME やパッケージには触れず、偽の os-release と一時 HOME の中で動かす。
#
#   bash tests/scripts/run.sh
#
set -eu

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

passed=0
failed=0

pass() {
    passed=$((passed + 1))
    printf 'ok   %s\n' "$1"
}

fail() {
    failed=$((failed + 1))
    printf 'FAIL %s\n' "$1" >&2
}

# check <名前> <コマンド...>  -> コマンドが成功すれば pass
check() {
    local name="$1"
    shift
    if "$@"; then pass "$name"; else fail "$name"; fi
}

write_os_release() {
    # write_os_release <ID> [ID_LIKE]
    local f="$WORK/os-release-$1"
    printf 'NAME="%s"\nID=%s\nID_LIKE=%s\n' "$1" "$1" "${2:-}" >"$f"
    printf '%s' "$f"
}

# 一時 HOME を作り、scripts/lib を読み込んだ subshell で "$@" を評価する。
# mise は PATH から外す (trust_mise_config が実環境の mise を触らないように)。
# bash は標準入力がソケットだと -c でも ~/.bashrc を読むので、--norc で一時 HOME の rc を避ける。
in_sandbox() {
    # in_sandbox <os-release> <home> <script>
    local os_release="$1" home="$2" script="$3"
    mkdir -p "$home"
    env -i HOME="$home" PATH=/usr/bin:/bin NO_COLOR=1 OS_RELEASE_FILE="$os_release" \
        bash --norc -c '
            set -eu
            . "$0/scripts/lib/log.sh"
            . "$0/scripts/lib/common.sh"
            . "$0/scripts/lib/setup.sh"
            . "$0/scripts/lib/link.sh"
            . "$0/scripts/lib/unlink.sh"
            eval "$1"
        ' "$ROOT" "$script"
}

# Omarchy が初期配置する設定 (nvim / mise / herdr) を模した一式を作る
make_omarchy_nvim() {
    local home="$1"
    mkdir -p "$home/.config/nvim/lua/plugins" "$home/.local/share/nvim/lazy" \
        "$home/.local/state/nvim" "$home/.cache/nvim" "$home/.local/state/omarchy/current/theme"
    echo '{}' >"$home/.config/nvim/lazyvim.json"
    echo 'require("config.lazy")' >"$home/.config/nvim/init.lua"
    echo 'return {}' >"$home/.local/state/omarchy/current/theme/neovim.lua"
    ln -s ../../../../.local/state/omarchy/current/theme/neovim.lua "$home/.config/nvim/lua/plugins/theme.lua"
    echo '# omarchy bashrc' >"$home/.bashrc"
    mkdir -p "$home/.config/mise" "$home/.config/herdr"
    printf '[tools]\nclaude = "latest"\n' >"$home/.config/mise/config.toml"
    echo '# omarchy herdr' >"$home/.config/herdr/config.toml"
}

# ========== detect_os ==========

ubuntu=$(write_os_release ubuntu debian)
omarchy=$(write_os_release omarchy arch)
arch=$(write_os_release arch)
debian=$(write_os_release debian)

check "detect_os: Ubuntu は ubuntu" \
    test "$(in_sandbox "$ubuntu" "$WORK/h0" 'detect_os >/dev/null; echo "$OS_KIND"')" = ubuntu
check "detect_os: Omarchy は omarchy" \
    test "$(in_sandbox "$omarchy" "$WORK/h0" 'detect_os >/dev/null; echo "$OS_KIND"')" = omarchy
# Omarchy 以外の Arch 系・Ubuntu 以外の Debian 系は想定外なので通さない
for id_file in "$arch" "$debian"; do
    name="detect_os: ${id_file##*-} は未対応で終了する"
    if in_sandbox "$id_file" "$WORK/h0" 'detect_os' >/dev/null 2>&1; then fail "$name"; else pass "$name"; fi
done

# ========== link: Omarchy の nvim 設定を退避 ==========

h="$WORK/h1"
make_omarchy_nvim "$h"
in_sandbox "$omarchy" "$h" 'cmd_link' >"$WORK/link1.log" 2>&1 || {
    cat "$WORK/link1.log" >&2
    fail "link (Omarchy) が成功する"
}
check "退避: config が nvim-omarchy へ移る" test -f "$h/.config/nvim-omarchy/lazyvim.json"
check "退避: data が nvim-omarchy へ移る" test -d "$h/.local/share/nvim-omarchy/lazy"
check "退避: state が nvim-omarchy へ移る" test -d "$h/.local/state/nvim-omarchy"
check "退避: cache が nvim-omarchy へ移る" test -d "$h/.cache/nvim-omarchy"
check "退避: theme.lua の相対 symlink が切れない" test -e "$h/.config/nvim-omarchy/lua/plugins/theme.lua"
check "退避後: dotfiles の init.lua 雛形が作られる" \
    grep -qF 'init.common.lua' "$h/.config/nvim/init.lua"
check "退避後: init.common.lua が symlink される" test -L "$h/.config/nvim/init.common.lua"
check "退避: mise の設定が conf.d/omarchy.toml へ移る" \
    grep -q claude "$h/.config/mise/conf.d/omarchy.toml"
check "退避後: mise の config.toml が symlink される" test -L "$h/.config/mise/config.toml"
check "退避: herdr の設定が config.toml.omarchy へ移る" \
    grep -q 'omarchy herdr' "$h/.config/herdr/config.toml.omarchy"
check "退避後: herdr の config.toml が symlink される" test -L "$h/.config/herdr/config.toml"
check ".bashrc: Omarchy の記述の後ろに endotfiles ブロックが付く" \
    test "$(head -n1 "$h/.bashrc")" = '# omarchy bashrc' -a "$(grep -c '^# <<< endotfiles <<<$' "$h/.bashrc")" = 1
check ".bashrc: 末尾に fish へ置き換えるブロックが付く" \
    test "$(tail -n1 "$h/.bashrc")" = '# <<< endotfiles fish <<<'
cp "$h/.bashrc" "$WORK/bashrc1"

in_sandbox "$omarchy" "$h" 'cmd_link' >"$WORK/link2.log" 2>&1
check "link 2 回目: 退避先を壊さない (冪等)" test -f "$h/.config/nvim-omarchy/lazyvim.json"
check "link 2 回目: .bashrc が変わらない" cmp -s "$WORK/bashrc1" "$h/.bashrc"
check "link 2 回目: 退避処理は skip" grep -q 'Omarchy (LazyVim) の設定なし' "$WORK/link2.log"

out=$(in_sandbox "$omarchy" "$h" 'cmd_unlink' 2>&1)
check "unlink: .bashrc から 2 つのブロックが消え、元の記述は残る" \
    test "$(grep -v '^$' "$h/.bashrc")" = '# omarchy bashrc'
check "unlink: mise の退避先を残したまま戻し方を案内する" \
    test -f "$h/.config/mise/conf.d/omarchy.toml" -a -n "$(printf '%s' "$out" | grep "mv $h/.config/mise/conf.d/omarchy.toml $h/.config/mise/config.toml")"
check "unlink: nvim の退避先を残したまま戻し方を案内する" \
    test -d "$h/.config/nvim-omarchy" -a -n "$(printf '%s' "$out" | grep "mv $h/.config/nvim-omarchy $h/.config/nvim")"

# ========== link: fish へ置き換えるブロック ==========

h="$WORK/h-rc"
mkdir -p "$h"
printf 'echo mine\nfish\n' >"$h/.bashrc"
echo '# my zshrc' >"$h/.zshrc"
in_sandbox "$ubuntu" "$h" 'link_shell_rc' >"$WORK/rc.log" 2>&1
check "手書きの fish の行がある: ブロックを足さず行番号を warn する" \
    test "$(grep -c 'endotfiles fish' "$h/.bashrc")" = 0 -a -n "$(grep '2 行目が fish を起動' "$WORK/rc.log")"
check "既存の .zshrc: 末尾に fish へ置き換えるブロックが付く" \
    test "$(tail -n1 "$h/.zshrc")" = '# <<< endotfiles fish <<<'

# ========== link: 退避しないケース ==========

h="$WORK/h2"
make_omarchy_nvim "$h"
in_sandbox "$omarchy" "$h" 'cmd_link --dry-run' >/dev/null 2>&1
check "dry-run: 何も移さない" \
    test -f "$h/.config/nvim/lazyvim.json" -a ! -e "$h/.config/nvim-omarchy" -a ! -L "$h/.config/mise/config.toml" -a ! -e "$h/.config/mise/conf.d"

h="$WORK/h3"
make_omarchy_nvim "$h"
mkdir -p "$h/.config/nvim-omarchy"
in_sandbox "$omarchy" "$h" 'stash_omarchy_nvim' >/dev/null 2>&1
check "退避先が既にある: 何も移さない" test -f "$h/.config/nvim/lazyvim.json" -a -d "$h/.local/share/nvim"

h="$WORK/h3b"
make_omarchy_nvim "$h"
mkdir -p "$h/.config/mise/conf.d"
echo 'keep' >"$h/.config/mise/conf.d/omarchy.toml"
in_sandbox "$omarchy" "$h" 'stash_omarchy_files' >/dev/null 2>&1
check "mise の退避先が既にある: 上書きしない" \
    test "$(cat "$h/.config/mise/conf.d/omarchy.toml")" = keep -a ! -L "$h/.config/mise/config.toml"

h="$WORK/h4"
mkdir -p "$h/.config/nvim"
echo '-- my config' >"$h/.config/nvim/init.lua"
in_sandbox "$omarchy" "$h" 'stash_omarchy_nvim' >/dev/null 2>&1
check "LazyVim でない nvim 設定: 退避しない" test -f "$h/.config/nvim/init.lua" -a ! -e "$h/.config/nvim-omarchy"

h="$WORK/h5"
make_omarchy_nvim "$h"
in_sandbox "$ubuntu" "$h" 'cmd_link' >/dev/null 2>&1 || true
check "Ubuntu: 退避しない" \
    test -f "$h/.config/nvim/lazyvim.json" -a ! -e "$h/.config/nvim-omarchy" -a ! -L "$h/.config/mise/config.toml"

# ========== setup --lite: mise の軽量プロファイル ==========
# cmd_setup 自体は mise が要るので sandbox では動かせない。symlink の配置と撤去だけを見る。

lite_src="$ROOT/scripts/lib/mise-lite.toml"

# disable_tools に挙げた名前が config.toml の左辺に無いと、誤記のまま何も絞れずに通ってしまう。
# 一覧は setup が MISE_DISABLE_TOOLS に渡すのと同じ関数で読む (パーサの崩れもここで分かる)
lite_names_exist() {
    local csv name missing=0
    csv=$(in_sandbox "$ubuntu" "$WORK/h0" 'mise_lite_disable_tools_csv')
    [ -n "$csv" ] || return 1
    while read -r name; do
        if ! grep -q "^\"$name\" = \|^$name = " "$ROOT/userhome/.config/mise/config.toml"; then
            printf '  config.toml に無い: %s\n' "$name" >&2
            missing=1
        fi
    done < <(printf '%s' "$csv" | tr ',' '\n')
    return $missing
}
check "lite: disable_tools の名前は全部 config.toml にある" lite_names_exist

h="$WORK/h6"
lite="$h/.config/mise/conf.d/lite.toml"
in_sandbox "$ubuntu" "$h" 'link_mise_lite_config' >/dev/null 2>&1
check "lite: conf.d/lite.toml が mise-lite.toml への symlink になる" \
    test -L "$lite" -a "$(readlink "$lite")" = "$lite_src"
in_sandbox "$ubuntu" "$h" 'link_mise_lite_config' >"$WORK/lite2.log" 2>&1
check "lite 2 回目: skip する (冪等)" grep -q '既に同じリンク' "$WORK/lite2.log"
in_sandbox "$ubuntu" "$h" 'cmd_unlink' >/dev/null 2>&1
check "unlink: lite の symlink を外す" test ! -e "$lite" -a ! -L "$lite"

h="$WORK/h7"
lite="$h/.config/mise/conf.d/lite.toml"
mkdir -p "$(dirname "$lite")"
echo 'mine' >"$lite"
name="lite: 実ファイルがあれば失敗する"
if in_sandbox "$ubuntu" "$h" 'link_mise_lite_config' >/dev/null 2>&1; then fail "$name"; else pass "$name"; fi
check "lite: 実ファイルを上書きしない" test "$(cat "$lite")" = mine
in_sandbox "$ubuntu" "$h" 'cmd_unlink' >/dev/null 2>&1
check "unlink: 実ファイルの lite.toml は消さない" test -f "$lite"

# ========== overlay: 別リポジトリの userhome/ を配置する ==========

ov="$WORK/overlay-repo"
mkdir -p "$ov/userhome/.config/overlay-test" "$ov/overlay"
echo 'from overlay' >"$ov/userhome/.config/overlay-test/conf"
echo 'from overlay' >"$ov/userhome/.gitconfig.overlay"
# overlay の link フックは $REPO_ROOT と $OVERLAY_ROOT を受け取れる
echo 'printf "%s\n%s\n" "$REPO_ROOT" "$OVERLAY_ROOT" >"$HOME/hook-link"' >"$ov/overlay/link.sh"
echo 'touch "$HOME/hook-unlink"' >"$ov/overlay/unlink.sh"

h="$WORK/h8"
mkdir -p "$h/.config/endotfiles"
printf '# comment\n\n  %s  \n%s\n' "$ov" "$WORK/no-such-overlay" >"$h/.config/endotfiles/overlays"
in_sandbox "$ubuntu" "$h" 'cmd_link' >"$WORK/link-ov.log" 2>&1 || {
    cat "$WORK/link-ov.log" >&2
    fail "link (overlay あり) が成功する"
}
check "overlay: userhome/ のファイルが symlink される" \
    test "$(readlink "$h/.config/overlay-test/conf")" = "$ov/userhome/.config/overlay-test/conf"
check "overlay: このリポジトリのファイルも symlink される" test -L "$h/.gitconfig.common"
check "overlay: 無い overlay は warn して飛ばす" grep -q 'no-such-overlay に userhome/ が無い' "$WORK/link-ov.log"
check "overlay: link フックに REPO_ROOT と OVERLAY_ROOT が渡る" \
    test "$(cat "$h/hook-link")" = "$(printf '%s\n%s' "$ROOT" "$ov")"

# overlay のファイルが消えた後の壊れたリンクは掃除の対象になる
mkdir -p "$ov/userhome/.local/bin"
echo x >"$ov/userhome/.local/bin/ov-tool"
in_sandbox "$ubuntu" "$h" 'cmd_link' >/dev/null 2>&1
rm "$ov/userhome/.local/bin/ov-tool"
in_sandbox "$ubuntu" "$h" 'clean_broken_links_all' >/dev/null 2>&1
check "overlay: overlay を指していた壊れたリンクを掃除する" test ! -L "$h/.local/bin/ov-tool"

in_sandbox "$ubuntu" "$h" 'cmd_unlink' >/dev/null 2>&1
check "unlink: overlay の symlink を外す" test ! -e "$h/.config/overlay-test/conf" -a ! -L "$h/.config/overlay-test/conf"
check "unlink: このリポジトリの symlink も外す" test ! -L "$h/.gitconfig.common"
check "unlink: overlay の unlink フックを呼ぶ" test -f "$h/hook-unlink"

# このリポジトリと同じパスを overlay が持つと、何も張らずに止める
mkdir -p "$ov/userhome"
echo dup >"$ov/userhome/.gitconfig.common"
h="$WORK/h9"
mkdir -p "$h/.config/endotfiles"
echo "$ov" >"$h/.config/endotfiles/overlays"
name="overlay: 同じパスがあれば link が失敗する"
if in_sandbox "$ubuntu" "$h" 'cmd_link' >"$WORK/link-dup.log" 2>&1; then fail "$name"; else pass "$name"; fi
check "overlay: ぶつかったパスを表示する" grep -q '~/.gitconfig.common' "$WORK/link-dup.log"
check "overlay: ぶつかったときは何も張らない" test ! -e "$h/.gitconfig.common" -a ! -e "$h/.config/overlay-test/conf"
rm "$ov/userhome/.gitconfig.common"

# ========== 独立リポジトリの CLI の導入 ==========
# GitHub の代わりに、ローカルに作ったタグ付きリポジトリから取得する。

h="$WORK/home-tools"
src="$WORK/tools-src"
mkdir -p "$src/demo.git" "$h/.local/bin"
printf '#!/bin/sh\necho v1\n' >"$src/demo.git/demo"
git -C "$src/demo.git" init -q
git -C "$src/demo.git" add demo
git -C "$src/demo.git" -c user.name=t -c user.email=t@example.com commit -q -m init
git -C "$src/demo.git" tag v1
# link 由来の symlink が残っている状態を再現する
symlink_target="$WORK/repo-demo"
printf 'repo\n' >"$symlink_target"
ln -s "$symlink_target" "$h/.local/bin/demo"
in_sandbox "$ubuntu" "$h" "STANDALONE_TOOLS_URL_BASE='$src'; install_standalone_tool demo v1" >/dev/null 2>&1
check "standalone: 導入先が実ファイルになる" test -f "$h/.local/bin/demo" -a ! -L "$h/.local/bin/demo"
check "standalone: 実行できる" test "$("$h/.local/bin/demo")" = v1
check "standalone: 古い symlink の先へ書き込まない" test "$(cat "$symlink_target")" = repo
check "standalone: タグを記録する" test "$(cat "$h/.local/share/endotfiles/tools/demo")" = v1
out="$(in_sandbox "$ubuntu" "$h" "install_standalone_tool demo v1" 2>&1)"
check "standalone: 同じタグなら入れ直さない" grep -q '済み' <<<"$out"
out="$(in_sandbox "$ubuntu" "$h" "STANDALONE_TOOLS_URL_BASE='$WORK/none'; install_standalone_tool demo v2" 2>&1 || true)"
check "standalone: 取得に失敗しても既存を残す" test -x "$h/.local/bin/demo"
check "standalone: 失敗を warn で伝える" grep -q 'install に失敗' <<<"$out"

printf '\n%d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
