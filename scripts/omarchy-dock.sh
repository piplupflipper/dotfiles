#!/usr/bin/env bash
#
# Omarchy の dock を複製し、全画面のウィンドウの上にも出るようにするパッチを当てる。
# Omarchy の更新で元の dock が変わったら、もう一度実行して作り直す。
#
#   scripts/omarchy-dock.sh          作る (作り直す)。最後に Omarchy のシェルを再起動する
#   scripts/omarchy-dock.sh --check  最新なら 0、無いか古ければ 1 で終わる。何も変えない
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
patch_file="$here/patches/omarchy-dock-fullscreen.patch"
src="${OMARCHY_PATH:-/usr/share/omarchy}/shell/plugins/dock"
dest="$HOME/.config/omarchy/plugins/${USER:-$(id -un)}.dock"

[ -d "$src" ] || {
    echo "Omarchy の dock が見つかりません: $src" >&2
    exit 1
}

# 複製に入るべき内容を一時ディレクトリに作る。
# manifest.json は omarchy plugin clone が id を書き換えるので比べない。
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -rL "$src/." "$stage/"
rm "$stage/manifest.json"
if ! patch -s -p1 --no-backup-if-mismatch -d "$stage" <"$patch_file" >/dev/null; then
    echo "パッチが当たりません。Omarchy の dock が変わったので $patch_file を直してください" >&2
    exit 1
fi

if [ "${1:-}" = "--check" ]; then
    [ -f "$dest/manifest.json" ] && diff -rq -x manifest.json "$stage" "$dest" >/dev/null
    exit
fi

[ -d "$dest" ] || omarchy plugin clone omarchy.dock
cp -r "$stage/." "$dest/"
# 複製した QML は、シェルを起動し直すまで古い内容のまま動く。
omarchy restart shell
