#!/bin/bash
#
# scripts/lib の OS 判定と Omarchy 対応 (nvim / mise / herdr 設定の退避・rc 追記) のテスト。
# 実際の $HOME やパッケージには触れず、偽の os-release と一時 HOME の中で動かす。
#
#   bash tests/scripts/run.sh
#
# mise 2026.12.7 以降が要る。PATH のものと別の mise を使うときは MISE_BIN にパスを渡す。
#
set -eu

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

MISE_BIN=${MISE_BIN:-$(command -v mise || true)}
if [ ! -x "$MISE_BIN" ]; then
    echo "mise が見つかりません (MISE_BIN でパスを渡せます)" >&2
    exit 1
fi
mkdir -p "$WORK/bin"
ln -s "$MISE_BIN" "$WORK/bin/mise"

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
# dotfiles.toml は clone 先を固定で書いているので、一時 HOME の同じパスにこのリポジトリを置く。
# mise の状態 (trust など) も一時 HOME の中に作られる。
# bash は標準入力がソケットだと -c でも ~/.bashrc を読むので、--norc で一時 HOME の rc を避ける。
in_sandbox() {
    # in_sandbox <os-release> <home> <script>
    local os_release="$1" home="$2" script="$3"
    local repo="$home/ghq/github.com/piplupflipper/dotfiles"
    mkdir -p "$(dirname "$repo")"
    [ -e "$repo" ] || ln -s "$ROOT" "$repo"
    env -i HOME="$home" PATH="$WORK/bin:/usr/bin:/bin" NO_COLOR=1 OS_RELEASE_FILE="$os_release" \
        bash --norc -c '
            set -eu
            . "$0/scripts/lib/log.sh"
            . "$0/scripts/lib/common.sh"
            . "$0/scripts/lib/setup.sh"
            . "$0/scripts/lib/link.sh"
            . "$0/scripts/lib/unlink.sh"
            eval "$1"
        ' "$repo" "$script"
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
    test "$(head -n1 "$h/.bashrc")" = '# omarchy bashrc' -a "$(grep -c '^# <<< mise:endotfiles <<<$' "$h/.bashrc")" = 1
check ".bashrc: 末尾に fish へ置き換えるブロックが付く" \
    test "$(tail -n1 "$h/.bashrc")" = '# <<< mise:endotfiles-fish <<<'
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
in_sandbox "$ubuntu" "$h" 'cmd_link' >"$WORK/rc.log" 2>&1
check "手書きの fish の行がある: 行番号を warn し、行は変えない" \
    test "$(sed -n 2p "$h/.bashrc")" = fish -a -n "$(grep '2 行目が fish を起動' "$WORK/rc.log")"
check ".zshrc: 末尾に fish へ置き換えるブロックが付く" \
    test "$(tail -n1 "$h/.zshrc")" = '# <<< mise:endotfiles-fish <<<'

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

# ========== link: mise に移す前の link からの移行 ==========

h="$WORK/h-legacy"
repo="$h/ghq/github.com/piplupflipper/dotfiles"
mkdir -p "$h/.local/bin"
in_sandbox "$ubuntu" "$h" ':'
ln -s "$repo/userhome/.tmux.conf" "$h/.tmux.conf"
ln -s "$repo/userhome/.local/bin/no-longer-exists" "$h/.local/bin/stale"
ln -s "$h/unmounted/file" "$h/.local/bin/mine"
{
    printf '# mine\n\n# >>> endotfiles >>>\nif [ -f ~/.bashrc.common ]; then\n    source ~/.bashrc.common\nfi\n# <<< endotfiles <<<\n'
    printf '\n# >>> endotfiles fish >>>\nif [ -f ~/.bashrc.exec-fish ]; then\n    source ~/.bashrc.exec-fish\nfi\n# <<< endotfiles fish <<<\n'
} >"$h/.bashrc"
chmod 640 "$h/.bashrc"
printf 'source ~/.config/fish/config.common.fish\nset -x HOST_ONLY 1\n' >"$WORK/config.fish"
mkdir -p "$h/.config/fish"
cp "$WORK/config.fish" "$h/.config/fish/config.fish"
in_sandbox "$ubuntu" "$h" 'cmd_link' >"$WORK/legacy.log" 2>&1 || {
    cat "$WORK/legacy.log" >&2
    fail "移行: link が成功する"
}
check "移行: rc の旧ブロックが消え、元の記述と mise のブロックだけが残る" \
    test "$(grep -c 'source ~/.bashrc.common' "$h/.bashrc")" = 1 -a "$(head -n1 "$h/.bashrc")" = '# mine'
check "移行: rc の権限を変えない" test -n "$(find "$h/.bashrc" -perm 640)"
check "移行: 追記のある config.fish を変えない" cmp -s "$WORK/config.fish" "$h/.config/fish/config.fish"
check "移行: 元のファイルが消えた古い symlink を外す" test ! -L "$h/.local/bin/stale"
check "移行: 利用者の壊れた symlink は残す" test -L "$h/.local/bin/mine"

in_sandbox "$ubuntu" "$h" 'cmd_unlink' >"$WORK/legacy-unlink.log" 2>&1
check "unlink: 追記のある config.fish は残す" cmp -s "$WORK/config.fish" "$h/.config/fish/config.fish"
check "unlink: 雛形のままの .gitconfig は消す" test ! -e "$h/.gitconfig"
check "unlink: 追記のあるファイルがあっても symlink を外す" test ! -L "$h/.tmux.conf"
check "unlink: rc の mise のブロックを外す" test "$(grep -c endotfiles "$h/.bashrc")" = 0

# ========== link: ぶつかったとき ==========

h="$WORK/h-conflict"
mkdir -p "$h"
echo mine >"$h/.tmux.conf"
name="衝突: 実ファイルがあれば link が失敗する"
if in_sandbox "$ubuntu" "$h" 'cmd_link' >"$WORK/conflict.log" 2>&1; then fail "$name"; else pass "$name"; fi
check "衝突: ぶつかったパスを表示する" grep -q '\.tmux\.conf' "$WORK/conflict.log"
check "衝突: 実ファイルを変えず、他も張らない" test "$(cat "$h/.tmux.conf")" = mine -a ! -e "$h/.gitconfig.common"

name="clone 先が違えば link が失敗する"
h="$WORK/h-path"
mkdir -p "$h/ghq/github.com/piplupflipper"
ln -s "$WORK/nowhere" "$h/ghq/github.com/piplupflipper/dotfiles"
if env -i HOME="$h" PATH="$WORK/bin:/usr/bin:/bin" NO_COLOR=1 bash --norc "$ROOT/scripts/dotfiles.sh" link >/dev/null 2>&1; then
    fail "$name"
else
    pass "$name"
fi

# ========== link: どのディレクトリから mise を使っても symlink が減らない ==========

h="$WORK/h-cwd"
in_sandbox "$ubuntu" "$h" 'cmd_link' >/dev/null 2>&1
for dir in "$h" "$h/ghq/github.com/piplupflipper/dotfiles" /; do
    (cd "$dir" && env -i HOME="$h" PATH="$WORK/bin:/usr/bin:/bin" mise dot apply --yes) >/dev/null 2>&1
done
check "mise dot apply を別のディレクトリで実行しても symlink が残る" \
    test -L "$h/.tmux.conf" -a -L "$h/.config/mise/conf.d/dotfiles.toml"

# ========== overlay: 別リポジトリの userhome/ を配置する ==========

ov="$WORK/overlay-repo"
mkdir -p "$ov/userhome/.config/overlay-test" "$ov/userhome/.config/mise/conf.d"
echo 'from overlay' >"$ov/userhome/.config/overlay-test/conf"
echo 'from overlay' >"$ov/userhome/.gitconfig.overlay"
printf '[dotfile_groups.overlay]\nroot = "%s"\n\n[bootstrap.hooks]\npost-dotfiles = "touch ~/hook-link"\n' \
    "$ov/userhome" >"$ov/userhome/.config/mise/conf.d/overlay.toml"

# 旧登録の一覧から、宣言への symlink を張る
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
check "overlay: 宣言の無い overlay は warn して飛ばす" grep -q 'no-such-overlay に .* が無い' "$WORK/link-ov.log"
check "overlay: overlay の post-dotfiles hook が実行される" test -f "$h/hook-link"

# 旧登録の一覧を消した後も配置が続き、overlay から消えたファイルの symlink は外れる
rm "$h/.config/endotfiles/overlays" "$ov/userhome/.gitconfig.overlay"
in_sandbox "$ubuntu" "$h" 'cmd_link' >/dev/null 2>&1
check "overlay: 一覧を消しても配置が残る" test -L "$h/.config/overlay-test/conf"
check "overlay: 消えたファイルの symlink を外す" test ! -L "$h/.gitconfig.overlay"

in_sandbox "$ubuntu" "$h" 'cmd_unlink' >"$WORK/unlink-ov.log" 2>&1
check "unlink: overlay の symlink を外す" test ! -L "$h/.config/overlay-test/conf" -a ! -L "$h/.config/mise/conf.d/overlay.toml"
check "unlink: このリポジトリの symlink も外す" test ! -L "$h/.gitconfig.common" -a ! -L "$h/.config/mise/conf.d/dotfiles.toml"

# このリポジトリと同じパスを overlay が持つと、何も張らずに止める
echo dup >"$ov/userhome/.gitconfig.common"
h="$WORK/h9"
mkdir -p "$h/.config/mise/conf.d"
ln -s "$ov/userhome/.config/mise/conf.d/overlay.toml" "$h/.config/mise/conf.d/overlay.toml"
name="overlay: 同じパスがあれば link が失敗する"
if in_sandbox "$ubuntu" "$h" 'cmd_link' >"$WORK/link-dup.log" 2>&1; then fail "$name"; else pass "$name"; fi
check "overlay: ぶつかったパスを表示する" grep -q '\.gitconfig\.common' "$WORK/link-dup.log"
check "overlay: ぶつかったときは何も張らない" test ! -e "$h/.gitconfig.common" -a ! -e "$h/.config/overlay-test/conf"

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
