# 共通 fish 設定 (Linux / macOS 両対応)
# fishをログインシェルにすることは想定していない。PATH等は ~/.bashrc 側で設定する

# 時刻は fish_prompt 1行目の右端に自前描画する (fish_right_prompt は `»` 行に出て邪魔なので無効)
functions --erase fish_right_prompt

# デフォルトの起動挨拶 ("Welcome to fish...") を消す。
# 変数はデフォルトの fish_greeting 関数にしか効かないので、
# 個人レイヤで独自の fish_greeting 関数を定義していればそちらが優先される
set -g fish_greeting ''

# fish 4.0 未満の警告 ----------------------------------------
# サブコマンド位置でだけ展開する abbr (abbr --command) は fish 4.0 で入った。
# 3.x (Ubuntu 24.04 の apt 版は 3.7) で読むと abbr の行数ぶん unknown option が出て
# 原因が埋もれるため、起動時に 1 行だけ警告し、--command 付きの abbr は登録せずに捨てる。
# 捨てる仕組みは builtin abbr を包む関数で、overlay.d の読込後 (このファイル末尾) に消す。
if string match -qr '^[0-3]\.' -- $version
    status is-interactive
    and echo "config.common.fish: fish $version は 4.0 未満のため git/docker/gh/glab のサブコマンド abbr を登録しません (Ubuntu は ppa:fish-shell/release-4 で更新)" >&2
    function abbr --wraps abbr
        string match -qr -- '^--command' $argv; and return
        builtin abbr $argv
    end
end

# 基本
# 標準エディタは vi-imitation (piplupflipper/vi-imitation) にする (#33)。
# vi-imitation の make install が ~/.local/bin/vi-imitation に、配布物の current を指す symlink を置く。
# hc run で起動したターミナルは herdr-core の環境を継ぎ、PATH に ~/.local/bin があるとは限らない (herdr-app-copy-mode の冒頭) ので、絶対パスで指す。
# symlink の先は make install が張り替えるので、vi-imitation の版が変わってもこのパスは変わらない。
# vi-imitation を入れていないホストでは nvim にする。nvim は絶対パスを書くと mise の neovim パス変動
# (バージョン更新) で壊れるので、`nvim` だけ指定して PATH 解決 (mise shim / apt 版 / その他) に任せる。
if test -x $HOME/.local/bin/vi-imitation
    set -gx EDITOR $HOME/.local/bin/vi-imitation
else
    set -gx EDITOR nvim
end
set -gx VISUAL $EDITOR

# nvim のメモリ上限 -------------------------------------------
# systemd の user インスタンスがある Linux では、nvim を cgroup の scope の下で起動し、
# MemoryMax を超えたらその scope の中のプロセスだけをカーネルに kill させる。
# 開発サーバでは hit-enter プロンプトで止まった nvim 3 本が RSS と swap で計 11.2 GiB まで膨らみ、
# 2026-11-14 にホストが応答しなくなった。earlyoom も systemd-oomd も止めなかった。
# 上限は NVIM_MEMORY_MAX で変えられ、既定は 2G。0 か空文字列なら上限を付けない。
# swap へ逃がすと上限に届く前にホスト全体が重くなるので、MemorySwapMax=0 にする。
# vi-imitation の無いホストで EDITOR=nvim のとき、git などから直接起動される nvim は、この関数を通らない。
function nvim --description 'nvim をメモリ上限付きの scope で起動する'
    set -l limit 2G
    set -q NVIM_MEMORY_MAX; and set limit $NVIM_MEMORY_MAX
    if test -n "$limit" -a "$limit" != 0
        and command -q systemd-run
        and set -q XDG_RUNTIME_DIR
        and test -S $XDG_RUNTIME_DIR/systemd/private
        systemd-run --user --scope --quiet -p MemoryMax=$limit -p MemorySwapMax=0 -- (command -s nvim) $argv
        return
    end
    command nvim $argv
end

# truecolor有効化
# https://fishshell.com/docs/current/cmds/set_color.html
set -g fish_term24bit 1
set -gx COLORTERM truecolor

# ディレクトリ名を省略しない
set -g fish_prompt_pwd_dir_length 0

# history を多端末で共有
# fish の履歴ファイルはデフォで上限実質無し。複数 ssh 接続から同じユーザで
# ログインした際、コマンド実行毎に他セッションの履歴も取込んで横断検索できるよう
# fish_postexec イベントで history merge する
function fish_postexec_history_sync --on-event fish_postexec
    history merge
end

# tmuxウィンドウ名の動的更新 (機械リネーム) は無効化中
# 手動で `tmux rename-window <name>` (or prefix ,) で管理する方針。再有効化する場合は
# 下の function ブロックのコメントを外す
# function __update_tmux_window_name --on-variable PWD
#     set -q TMUX; or return
#     tmux rename-window (~/.local/bin/tmux-window-name.sh) 2>/dev/null
# end

# mise (言語バージョン管理): shims モードで activate
# 既存シェルでも `mise use -g ...` の install が即時 PATH 解決できるようにするため、
# デフォルトの hook ベース (shimless) ではなく shim PATH 方式を使う。
# 代わりに cd 時の eager 再評価は無くなるが、shim 経由で実行時に解決される。
if command -v mise >/dev/null 2>&1
    mise activate fish --shims | source
end

# プロンプト ----------------------------------------
# 2 行構成:
#   1行目:  host  cwd (branch*)  venv ......... YYYY-MM-DD HH:MM:SS
#   2行目: ❯
#
# ホスト名の札: 背景色はホスト名のハッシュから決まり、ホストごとに違う色になる。
#   先頭に OS アイコン (Linux はペンギン、macOS はリンゴ)、右端に矢羽根。
#   記号は Nerd Font (HackGen Console NF 等) の Private Use Area にある。
#   色相は 175〜325 を 30 度刻みにした 6 候補から、cksum (Linux / macOS の両方にある) の値で選ぶ。
#   連続値に写すと 3 度差のような見分けられない色が出るので、候補を離して固定している。
#   赤 (0)、オレンジ (30)、黄 (60)、緑 (120) は git の状態色に使うので、その帯を避けている。
#   `set -g dotfiles_prompt_host <name>` で、ホスト名の代わりに使う名前を差し替えられる (表示と色の両方)。
#   `set -g dotfiles_prompt_hue <0-360>` で、色相を直接指定できる (候補が衝突したホストの手当て用)。
# branch 色: 変更なし=緑 / 未ステージまたは未追跡あり=赤 / ステージ済みだけ=オレンジ
#   ブランチ名の後ろに * (未ステージ、未追跡) か + (ステージ済み)、↑n (push 待ち) ↓n (pull 待ち) を付ける
# venv: Python の venv が有効なときだけ、git 情報の後ろに Python アイコンと名前を出す
#   色は CPython の activate.fish が前置きに使う Python の青 (4B8BBE)。
#   activate.fish 自身の前置きは止めている。1行目は日付を右端に寄せて $COLUMNS 桁ちょうどにしてあり、
#   前置きの分だけ幅を超えると、fish 3.2 以降は行を左から … に切り詰めて札ごと消すため。
# ❯ の色: ホスト色。直前のコマンドが失敗したら赤

# HSL (h: 0-360, s/l: 0-100) を RRGGBB にする
function __dotfiles_hsl2hex -a h s l
    set -l S (math "$s / 100")
    set -l L (math "$l / 100")
    set -l C (math "(1 - abs(2 * $L - 1)) * $S")
    set -l Hp (math "$h / 60")
    set -l X (math "$C * (1 - abs($Hp % 2 - 1))")
    set -l m (math "$L - $C / 2")
    set -l r 0
    set -l g 0
    set -l b 0
    switch (math "floor($Hp)")
        case 0
            set r $C; set g $X
        case 1
            set r $X; set g $C
        case 2
            set g $C; set b $X
        case 3
            set g $X; set b $C
        case 4
            set r $X; set b $C
        case '*'
            set r $C; set b $X
    end
    printf '%02X%02X%02X' (math "round(($r + $m) * 255)") (math "round(($g + $m) * 255)") (math "round(($b + $m) * 255)")
end

function __dotfiles_prompt_host
    set -q dotfiles_prompt_host; and echo $dotfiles_prompt_host; or echo $hostname
end

# ホスト名から 3 色 (札の背景 / 札の文字 / 強調) を決め、グローバルに置く。
# ホスト名と dotfiles_prompt_hue が変わらない限り計算し直さない (プロンプトは Enter のたびに描くため)
function __dotfiles_host_palette
    set -l host (__dotfiles_prompt_host)
    set -l key "$host/$dotfiles_prompt_hue"
    test "$__dotfiles_host_palette_for" = "$key"; and return
    set -g __dotfiles_host_palette_for $key
    set -l hue $dotfiles_prompt_hue
    if test -z "$hue"
        set -l n (printf %s $host | cksum | string split -f1 ' ')
        set -l hues 175 205 235 265 295 325
        set hue $hues[(math "$n % "(count $hues)" + 1")]
    end
    set -g __dotfiles_host_bg (__dotfiles_hsl2hex $hue 40 32)
    set -g __dotfiles_host_fg (__dotfiles_hsl2hex $hue 60 88)
    set -g __dotfiles_host_accent (__dotfiles_hsl2hex $hue 55 65)
end

# OS アイコン (Nerd Font): macOS はリンゴ、それ以外はペンギン
test (uname -s) = Darwin; and set -g __dotfiles_os_icon \uf179; or set -g __dotfiles_os_icon \uf17c

# ホスト名の札:  host  (背景=ホスト色、右端は矢羽根 U+E0B0 を背景色で地に描く)
function __dotfiles_host_badge
    __dotfiles_host_palette
    set -l reset (set_color normal)
    echo -n (set_color -b $__dotfiles_host_bg $__dotfiles_host_fg)' '$__dotfiles_os_icon' '(__dotfiles_prompt_host)' '$reset(set_color $__dotfiles_host_bg)\ue0b0$reset
end

# git の状態を "<branch> <state> <ahead> <behind>" で出す。git の外では何も出さない。
# state: clean | dirty (未ステージの変更か未追跡ファイルあり) | staged (ステージ済みの変更だけ)
function __dotfiles_git_info
    git rev-parse --is-inside-work-tree >/dev/null 2>&1; or return
    set -l branch (git symbolic-ref --short HEAD 2>/dev/null; or git rev-parse --short HEAD 2>/dev/null)
    set -l state clean
    if not git diff --quiet -- 2>/dev/null; or test (count (git ls-files --others --exclude-standard 2>/dev/null)) -gt 0
        set state dirty
    else if not git diff --cached --quiet 2>/dev/null
        set state staged
    end
    # HEAD...@{u} の --left-right は、左が upstream に無いコミット (push 待ち)、右が HEAD に無いコミット (pull 待ち)
    set -l ab 0 0
    set -l c (git rev-list --left-right --count HEAD...@{u} 2>/dev/null | string split \t)
    test (count $c) -eq 2; and set ab $c
    echo $branch $state $ab[1] $ab[2]
end

function __dotfiles_git_state_color -a state
    switch $state
        case clean
            set_color -o green
        case dirty
            set_color -o red
        case staged
            set_color -o FFA500
    end
end

# 必ず 1 要素を返す (何も出さないと空リストになり、連結した文字列全体が消える)
function __dotfiles_git_state_mark -a state
    switch $state
        case dirty
            echo '*'
        case staged
            echo '+'
        case '*'
            echo
    end
end

# venv の activate.fish に fish_prompt を包み直させない
#   -gx にしない (子の bash で activate したときの前置きは残す)。fish 同梱の nim / pythonista プロンプトと同じ
set -q VIRTUAL_ENV_DISABLE_PROMPT; or set -g VIRTUAL_ENV_DISABLE_PROMPT true

# activate 済みのシェルで設定を読み直したとき、deactivate が退避済みの古い fish_prompt を戻さないようにする
if set -q _OLD_FISH_PROMPT_OVERRIDE; and functions -q _old_fish_prompt
    functions -e _old_fish_prompt
    set -e _OLD_FISH_PROMPT_OVERRIDE
end

# 有効な venv の表示名。無効なら何も出さない
#   VIRTUAL_ENV_PROMPT: uv と CPython 3.13 以降は名前だけ、CPython 3.12 は "(名前) " (DISABLE を立てると設定しない)
#   名前が .venv / venv のように置き場所を表すだけなら、venv を置いたディレクトリ (= プロジェクト) の名前にする
function __dotfiles_venv_name
    set -q VIRTUAL_ENV; and test -n "$VIRTUAL_ENV"; or return
    set -l name (string trim -c '() ' -- "$VIRTUAL_ENV_PROMPT")
    test -n "$name"; or set name (path basename -- $VIRTUAL_ENV)
    if contains -- $name .venv venv
        set name (path basename -- (path dirname -- $VIRTUAL_ENV))
    end
    echo $name
end

function fish_prompt
    set -l last_status $status
    set -l reset (set_color normal)

    # 1行目左: 札 + cwd (+ branch) (+ venv)
    set -l line1 (__dotfiles_host_badge)' '(set_color -o cyan)(prompt_pwd)$reset
    __dotfiles_git_info | read -l branch state ahead behind
    if test -n "$branch"
        set -l mark (__dotfiles_git_state_mark $state)
        test $ahead -gt 0; and set mark $mark"↑$ahead"
        test $behind -gt 0; and set mark $mark"↓$behind"
        set line1 $line1' '(__dotfiles_git_state_color $state)'('$branch$mark')'$reset
    end
    set -l venv (__dotfiles_venv_name)
    if test -n "$venv"
        set line1 $line1' '(set_color 4B8BBE)' '$venv$reset
    end

    # 1行目右: 日付+時刻 (プロンプト描画時点のスナップショット、Enter ごとに更新)
    set -l right (set_color brblack)(date '+%Y-%m-%d %H:%M:%S')$reset

    # 端末幅から padding 計算 (--visible で ANSI 除いた可視長)
    set -l pad (math max 1, $COLUMNS - (string length --visible -- $line1) - (string length --visible -- $right))

    # 1行目 + 改行 + 2行目
    printf '%s%*s%s\n' $line1 $pad '' $right
    set -l prompt_color (set_color $__dotfiles_host_accent)
    test $last_status -ne 0; and set prompt_color (set_color red)
    echo -n $prompt_color'❯ '$reset
end

# abbr ----------------------------------------
# 基本
# vi は EDITOR と同じエディタ (vi-imitation か nvim) を開く。nvim は nvim と打てば開ける
if test "$EDITOR" = nvim
    abbr -a vi nvim
    abbr -a ゔぃ nvim
    abbr -a view nvim -R
else
    abbr -a vi vi-imitation
    abbr -a ゔぃ vi-imitation
    abbr -a view vi-imitation -R
end
abbr -a :q exit
abbr -a cd pushd
abbr -a po popd
abbr -a cdrr 'pushd (git rev-parse --show-toplevel)'
abbr -a ll ls -lah
abbr -a l1 ls -1
abbr -a lx "ls -1 | xargs -n1 "
# eza でツリー表示 (隠しファイルも表示、.gitignore は尊重)
abbr -a tree 'eza --tree --git-ignore -a'
abbr -a cp cp -rp
abbr -a scp scp -rp
abbr -a x xargs
abbr -a f 'fzf --exit-0 | xargs -r'

# known_hostsを見ないssh (明示名なので事故は起きにくい)
alias ssh-unsafe='ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null'
alias scp-unsafe='scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null'

# Ubuntu (apt) では fd-find / bat のバイナリ名が fdfind / batcat になるため、
# 素の名前に揃える (macOS 等で本来の名前が既にある場合は何もしない)
command -q fdfind; and not command -q fd; and alias fd=fdfind
command -q batcat; and not command -q bat; and alias bat=batcat

# git
# 事故防止: push --force (psf) と reset --hard (rsh) は引き続き未登録
# push は ps、強制 push は --force-with-lease の pf を採用
abbr -a g git
abbr --add --command git co checkout
abbr --add --command git a add
abbr --add --command git aa add -A
abbr --add --command git cm commit
abbr --add --command git cma commit --amend
abbr --add --command git s status
abbr --add --command git ss status -s
abbr --add --command git lg log
abbr --add --command git df diff
abbr --add --command git br branch
abbr --add --command git pl pull
abbr --add --command git fe fetch
abbr --add --command git mg merge
abbr --add --command git cp cherry-pick
abbr --add --command git rb rebase
abbr --add --command git rbi rebase -i
abbr --add --command git rba rebase --abort
abbr --add --command git rbc rebase --continue
abbr --add --command git cl clone
abbr --add --command git sw switch
abbr --add --command git swc switch -c
abbr --add --command git sh show
abbr --add --command git bl blame
abbr --add --command git rl reflog
abbr --add --command git rh reset HEAD
abbr --add --command git rst restore --staged
abbr --add --command git lo log --oneline
abbr --add --command git lol log --oneline --graph --all
abbr --add --command git sta stash
abbr --add --command git stp stash pop
abbr --add --command git stl stash list
abbr --add --command git wt worktree
abbr --add --command git wta worktree add
abbr --add --command git wtl worktree list
abbr --add --command git wtr worktree remove
abbr --add --command git ps push
abbr --add --command git pf push --force-with-lease
abbr --add --command git dc diff --cached
abbr --add --set-cursor=% --command git cmm 'commit -m "%"'
abbr --add --command git cane commit --amend --no-edit
abbr --add --command git rs reset
abbr --add --command git rss reset --soft

# glab (top-level)
abbr -a gl glab

# docker
abbr -a d docker
abbr --add --command docker i image
abbr --add --command docker il 'image ls'
abbr --add --command docker ir 'image rm'
abbr --add --command docker c container
abbr --add --command docker cl 'container ls -a'
abbr --add --command docker cr 'container rm'
abbr --add --command docker n network
abbr --add --command docker s system
abbr --add --command docker sp 'system prune'
abbr --add --command docker r 'run -it'
abbr --add --command docker b build
abbr --add --command docker l logs
abbr --add --command docker lf 'logs -f'
abbr --add --set-cursor=% --command docker eb 'exec -it % /bin/bash'
abbr --add --set-cursor=% --command docker esh 'exec -it % /bin/sh'
abbr --add --command 'docker compose' u up
abbr --add --command 'docker compose' ud 'up -d'
abbr --add --command 'docker compose' d down
abbr --add --command 'docker compose' r restart
abbr --add --command 'docker compose' b build
abbr --add --command 'docker compose' ps ps
abbr --add --command 'docker compose' l logs
abbr --add --command 'docker compose' lf 'logs -f'
abbr --add --command docker st start
abbr --add --command docker sto stop
abbr --add --command docker rs restart
abbr --add --command docker in inspect
abbr --add --command docker v volume

# gh (GitHub CLI)
abbr --add --command gh prc 'pr create'
abbr --add --command gh prv 'pr view'
abbr --add --command gh prl 'pr list'
abbr --add --command gh prm 'pr merge'
abbr --add --command gh prch 'pr checkout'
abbr --add --command gh prd 'pr diff'
abbr --add --command gh isc 'issue create'
abbr --add --command gh isv 'issue view'
abbr --add --command gh isl 'issue list'
abbr --add --command gh rv 'repo view'

# glab (GitLab CLI)
abbr --add --command glab mrc 'mr create'
abbr --add --command glab mrv 'mr view'
abbr --add --command glab mrl 'mr list'
abbr --add --command glab mrm 'mr merge'
abbr --add --command glab mrch 'mr checkout'
abbr --add --command glab isc 'issue create'
abbr --add --command glab isv 'issue view'
abbr --add --command glab isl 'issue list'

# tmux
abbr -a ta tmux new-session -A -s main
abbr -a tlh tmux select-layout even-horizontal
abbr -a tlv tmux select-layout even-vertical

# ghq / gwq / fzf
abbr -a gg ghq get -p
# fzf の選択結果は `| read -l d; and pushd $d` で受ける。
# `pushd (… | fzf)` だとキャンセル時 (ESC/C-c) に空展開で「引数なし pushd」になり、
# ディレクトリスタック先頭2つの入替 = 意図しないディレクトリ移動が起きるため。
# read は出力が無ければ失敗するので、キャンセル時は何もしない。
#
# ~/ghq の外 (/data/app など) も候補に出したいホストでは、
# そのホストの ~/.gitconfig に ghq.root を足す (ホスト固有なので手作業、dotfiles では持たない)。
#   git config --global --add ghq.root /data/app
#   git config --global --add ghq.root '~/ghq'
# gitconfig では「最後の」ghq.root が主ルート (ghq root の値 = ghq get / ggf の clone 先) になるので、
# ~/ghq を必ず後に書く。GHQ_ROOT 環境変数では逆に先頭が主になる (ghq 1.10.1 で実測)。
# 確認: ghq root が ~/ghq を返し、ghq root --all に両方出ること。
# ghq list -p は足したルートの下を深さを問わず列挙し、worktree (.git がファイル) も拾い、
# リポジトリの下の入れ子のリポジトリは拾わない。
# ghq に除外の設定は無いので、一部 (/data/app/old/ など) を外したいなら、
# そのホストの ~/.config/fish/config.fish (管理外、この共通設定を source した後) で fr を上書きする。
#   abbr -a fr 'ghq list -p | string match -v "/data/app/old/*" | fzf --reverse --exit-0 | read -l d; and pushd $d'
# 上書きした fr は下の定義を写したものなので、下を変えたら上書き側も合わせる。
abbr -a fr 'ghq list -p | fzf --reverse --exit-0 | read -l d; and pushd $d'
# fw: ~/worktrees の worktree を fzf で選んで pushd する。引数は fzf の初期クエリ。
# 引数は "$argv" で渡す。(string join ...) は引数なしだと 0 個に展開され、fzf が値のない --query で落ちる。
# gwq list -g --json は worktree 数に比例して遅くなる (44件で~3sec)。
# ~/worktrees 配下に .git を持つディレクトリを find する方式に置換 (150倍高速)。
# 配置は ~/worktrees/<host>/<owner>/<repo>/<branch>/.git 固定なので maxdepth 5 で
# 十分かつ submodule の .git (depth 6 以降) を巻き込まない。
# gwq はディレクトリ名でブランチ名の / を - に置き換える (~/.config/gwq/config.toml の
# naming.sanitize_chars) ので、パスだけではブランチ名を貼っても当たらない。
# ディレクトリ名から元のブランチ名は戻せないため、各行に HEAD から読んだ本物のブランチ名を並べる。
# git を起動せず awk でファイルを読むだけなので速い (142件で 0.006sec、2026-11-25)。
#   通常の clone: .git はディレクトリで、.git/HEAD を直接読める
#   worktree    : .git は "gitdir: <本体>/.git/worktrees/<名前>" というファイルで、その下の HEAD を読む
# HEAD が detached ならコミットハッシュの先頭 8 桁を出す。
function fw --description 'worktree を fzf で選んで pushd (ブランチ名でも検索可)'
    find ~/worktrees -maxdepth 5 -name .git 2>/dev/null | awk '
        {
            d = $0; sub(/\/\.git$/, "", d)
            head = $0 "/HEAD"
            if ((getline r < head) <= 0) {
                close(head)
                if ((getline l < $0) > 0 && l ~ /^gitdir: /) {
                    head = substr(l, 9) "/HEAD"
                    if ((getline r < head) <= 0) r = ""
                } else r = ""
                close($0)
            }
            close(head)
            b = (r ~ /^ref: refs\/heads\//) ? substr(r, 17) : substr(r, 1, 8)
            print d "\t" b
        }' | fzf --reverse --exit-0 --delimiter '\t' --query "$argv" | read -l line; or return
    pushd (string split -f1 \t -- $line)
end
# ファイル列挙は FZF_DEFAULT_COMMAND (fd ベース、.bashrc.common で export) に任せる。
# fd が .gitignore を尊重するので node_modules 等の手動 exclude は不要
abbr -a fn 'fzf --reverse --exit-0 | xargs -r nvim'
# keifu-wt (piplupflipper/keifu の keifu-wt ブランチ。keifu の個人 fork) で今のリポジトリを開く。
# 読み取りと worktree 移動の専用ツールなので、どの worktree から開いても安全 (docs/keifu-wt.md)
abbr -a kf keifu-wt

# clipboard / functions ----------------------------------------
# OSC52でホスト側のターミナルクリップボードへ送る (Windows Terminal / iTerm2 / Terminal.app など)
# 引数で受け取る (fish 4.x ではパイプ経由 stdin が関数内の `(cat)` に届かないため argv で渡す)
# base64 -w0 は GNU 拡張なので、`tr -d '\n'` で BSD base64 (macOS) と両対応する
function __clip
    set -l input (string join \n -- $argv)
    printf '\e]52;c;%s\a' (printf '%s' $input | base64 | tr -d '\n')
end

# git 情報をクリップボードへコピー
#   gcp b/branch  カレントブランチ名
#   gcp h/sha     短縮 SHA (HEAD)
#   gcp r/remote  origin URL
function gcp --description 'copy git info to clipboard (branch/sha/remote)'
    set -l target ""
    switch "$argv[1]"
        case b branch
            set target (git rev-parse --abbrev-ref HEAD 2>/dev/null)
        case h sha hash short
            set target (git rev-parse --short HEAD 2>/dev/null)
        case r remote url
            set target (git remote get-url origin 2>/dev/null)
        case '*'
            echo "usage: gcp {b|h|r}" >&2
            echo "  b  current branch name" >&2
            echo "  h  short SHA (HEAD)" >&2
            echo "  r  origin URL" >&2
            return 1
    end
    test -z "$target"; and return 1
    __clip $target
    echo "Copied: $target"
end

# カレントディレクトリのコピーは git 非依存なので独立関数のまま
function cpd
    __clip (pwd)
    echo "Copied: "(pwd)
end

# grep で検索して内容 (sed) とファイル名 (mv) を置換する。
# BEFORE は grep / sed の正規表現、AFTER は sed の置換文字列 (& や \1 が使える)。
# ファイル名置換は basename のリテラル置換 (ディレクトリ部は変えない)。
function greprep
    argparse 'e/exclude-dir=+' -- $argv
    or return

    if test (count $argv) -ne 2
        echo 引数が2つじゃないよ
        echo "Usage: greprep [-e/--exclude-dir DIR]... BEFORE AFTER"
        return
    end
    set -l before $argv[1]
    set -l after $argv[2]

    set -l exclude_dirs node_modules .next .venv __pycache__ .pytest .pytest_cache htmlcov .ruff_cache .git debug dist
    if set -q _flag_exclude_dir
        set -a exclude_dirs $_flag_exclude_dir
    end

    set -l grep_excludes
    for d in $exclude_dirs
        set -a grep_excludes "--exclude-dir=$d"
    end

    set -l find_excludes
    for d in $exclude_dirs
        set -a find_excludes -not -path "*/$d/*"
    end

    # BSD sed (macOS) は -i に必ず拡張子引数を要求する (空文字でバックアップなし)。
    # GNU sed は -i 単独で OK。両対応のため uname で分岐する
    set -l sed_inplace sed -i
    if test (uname) = Darwin
        set sed_inplace sed -i ''
    end

    # sed の区切りを / にすると BEFORE/AFTER に / が含まれた時に衝突する。
    # ソースに現れない制御文字 SOH (\001) を区切りに使い、/ を含む置換も通す
    set -l d (printf '\001')

    # --- 内容置換 --------------------------------------------------
    # grep 結果は fish list で受ける (空白入りファイル名も 1 要素として保持)。
    # 空なら xargs/sed を走らせない (空入力での誤実行を防ぐ)
    echo ファイル中身置換 --------------
    set -l content_files (grep -rl -e $before $grep_excludes --exclude="*.log" . 2>/dev/null)
    if test (count $content_files) -eq 0
        echo "  ($before を含むファイルなし)"
    else
        printf '  %s\n' $content_files
        echo 上記の $before を $after へ置換します
        read -l -P "実行しますか?(y/N): " ans
        if test "$ans" = y
            $sed_inplace "s"$d"$before"$d"$after"$d"g" $content_files
            echo 実行しました
        else
            echo スキップしました
        end
    end
    echo

    # --- ファイル名置換 --------------------------------------------
    # basename のみをリテラル置換し、深い階層から mv する
    # (親ディレクトリを先に rename して子パスを失うのを防ぐ)
    echo ファイル名置換 ------------------
    set -l name_matches (find . $find_excludes -name "*$before*" 2>/dev/null)
    if test (count $name_matches) -eq 0
        echo "  (名前に $before を含むエントリなし)"
        echo
        return
    end
    for f in $name_matches
        set -l base (path basename $f)
        set -l dir (path dirname $f)
        echo "  $f -> $dir/"(string replace -a -- $before $after $base)
    end
    echo 上記を置換します
    read -l -P "実行しますか?(y/N): " ans
    if test "$ans" = y
        # find は親→子の順なので逆順 (深い方から) に処理する
        for f in $name_matches[-1..1]
            set -l base (path basename $f)
            set -l dir (path dirname $f)
            set -l newbase (string replace -a -- $before $after $base)
            mv -- $f "$dir/$newbase"
        end
        echo 実行しました
    else
        echo スキップしました
    end
    echo
end

# 個人 overlay ----------------------------------------
# ~/.config/fish/overlay.d/*.fish (このリポジトリか overlay が置く) があれば読み込む。
# conf.d は config.fish より前に自動読込されるため、プロンプト等の上書きには使えない。
# 共通設定の「後」に適用する独自の overlay ディレクトリをここで source する
# (fish は for 内の未マッチ glob を空展開するので、ディレクトリ未作成でもエラーにならない)。
# test -r: ブランチ切替で overlay の実体が消えた壊れ symlink を黙ってスキップする
# (dotfiles.sh link の壊れたリンク掃除が走る前でも fish 起動エラーにしない)。
for __overlay in ~/.config/fish/overlay.d/*.fish
    test -r $__overlay; and source $__overlay
end

# 冒頭の fish 4.0 未満向けの abbr の包みを消し、対話中の abbr は builtin に戻す
string match -qr '^[0-3]\.' -- $version; and functions --erase abbr
