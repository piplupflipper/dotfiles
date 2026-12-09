-- 表示
vim.opt.termguicolors = true
vim.opt.number = true
vim.opt.cursorline = true
vim.opt.signcolumn = "yes"
vim.opt.showtabline = 2
vim.opt.splitright = true
vim.opt.splitbelow = true
-- ユーザー向け floating window の枠は角丸へ統一する。
-- nvim 0.11+ と winborder 対応プラグインはこの値を既定として使う。
vim.opt.winborder = "rounded"
vim.opt.updatetime = 100
vim.opt.list = true
vim.opt.listchars = { tab = "→ ", lead = "·", trail = "·", eol = "↲" }
-- カーソルの上下/左右に常に文脈を残す (画面端張り付き防止)
vim.opt.scrolloff = 5
vim.opt.sidescrolloff = 8

-- メッセージ
-- 画面に収まらないメッセージ (複数行の警告など) の後に出る hit-enter プロンプト
-- (Press ENTER or type command to continue) を出さず、1 秒表示して消す。読み返しは :messages。
-- hit-enter プロンプトのまま放置した nvim は RSS が増え続けることがあり、開発サーバでは
-- 2026-08-07 と 2026-11-14 の 2 回、これでホストのメモリが枯渇した。
-- 2026-11-14 の入口は、ブランチの rebase で lua/plugins/ の mtime が変わったときに
-- lazy.nvim の change_detection が出す 3 行の警告だった。
-- messagesopt は nvim 0.11 で入ったオプションなので、無いバージョンでは設定しない。
-- 既定値の hit-enter だけを wait:1000 に置き換え、history と progress (0.12 の既定は
-- progress:c で、進捗メッセージをコマンドライン欄に出す) はそのバージョンの既定値のまま残す。
if vim.fn.exists("+messagesopt") == 1 then
    vim.opt.messagesopt = (vim.o.messagesopt:gsub("hit%-enter", "wait:1000"))
end

-- 操作
vim.opt.mouse = "a"

-- 読み込み時の文字コード候補 (encoding=utf-8 は Neovim の固定値)
vim.opt.fileencodings = "utf-8,sjis"

-- ファイル
vim.opt.swapfile = false
vim.opt.undofile = true

-- 保存先の親ディレクトリが無ければ作ってから書く (E212 "Can't open file for writing" を防ぐ)。
-- `:w ++p` は nvim 標準にあるが :wq / :x / ZZ やプラグイン内部の write には効かないため
-- BufWritePre で揃える。確認は挟まず通知だけ出す (空ディレクトリ 1 つは rmdir で戻せる)。
-- 除外: buftype が空でないバッファ (terminal / nofile 等) と、名前に "://" を含む
-- プロトコル付きバッファ (suda:// など)。後者は fnamemodify が偽の親パスを返すため。
vim.api.nvim_create_autocmd("BufWritePre", {
    group = vim.api.nvim_create_augroup("dotfiles-mkdir-on-write", { clear = true }),
    callback = function(ev)
        if vim.bo[ev.buf].buftype ~= "" or ev.match:find("://", 1, true) then return end
        local dir = vim.fn.fnamemodify(ev.match, ":p:h")
        if vim.fn.isdirectory(dir) == 1 then return end
        vim.fn.mkdir(dir, "p")
        vim.notify("ディレクトリを作成しました: " .. dir, vim.log.levels.INFO)
    end,
})

-- インデント
vim.opt.expandtab = true
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.smarttab = true

-- スペルチェックは文章系 filetype だけ (コードには掛けない)。
-- spelllang の cjk は日本語 (CJK 文字) を誤検知対象から外す
vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("dotfiles-spell", { clear = true }),
    pattern = { "gitcommit", "markdown" },
    callback = function()
        vim.opt_local.spell = true
        vim.opt_local.spelllang = "en,cjk"
    end,
})

-- 検索
vim.opt.ignorecase = true
vim.opt.smartcase = true
-- :%s の置換結果を入力中に live preview する (split で対象外の行も別窓に一覧)
vim.opt.inccommand = "split"

-- cmdline 補完 (noice の popupmenu に表示される候補にも影響)
vim.opt.wildmode = "longest:full,full" -- 1Tabで共通部分補完、続けて順送り
vim.opt.wildignorecase = true -- 大文字小文字無視
vim.opt.pumheight = 12

-- ホスト側(Windows Terminal)のクリップボードへ送る
-- Linux サーバでは常に tmux 内で nvim を使う前提。tmux popup内では nvim→OSC52 の経路が
-- 不安定だったため、tmux自身に load-buffer -w させる方式を採用
-- (tmux load-buffer -w が outer terminal へ OSC52 を emit する)
vim.opt.clipboard = "unnamedplus"
if vim.env.TMUX then
    vim.g.clipboard = {
        name = "tmux",
        copy = {
            ["+"] = { "tmux", "load-buffer", "-w", "-" },
            ["*"] = { "tmux", "load-buffer", "-w", "-" },
        },
        paste = {
            ["+"] = { "tmux", "save-buffer", "-" },
            ["*"] = { "tmux", "save-buffer", "-" },
        },
        cache_enabled = true,
    }
else
    -- tmux 外の端末 (herdr / 素の端末): コピーは OSC52 で outer terminal
    -- (Windows Terminal) へ書き込む。
    -- paste 側で osc52.paste を使うと、OSC52 の read クエリ (ESC]52;c;? BEL) を端末へ
    -- 投げて応答を待つ。herdr はコピー (write) にしか応答しないため、この read は
    -- 返らず「Waiting for OSC 52 response from the terminal. Press Ctrl-C to
    -- interrupt...」と数秒ブロックする。clipboard=unnamedplus では yank/delete の
    -- たびに + レジスタ同期でこの read が走るので毎回発生する。
    -- paste をローカルレジスタ (unnamed) から返すことで read クエリ自体を発生させない。
    -- リモート端末からの貼り付けは端末の bracketed paste (Ctrl+Shift+V 等) に任せる。
    -- unnamed ("") を読むこと: getreg("+") だと + の paste provider を再帰呼び出しする。
    -- unnamedplus では unnamed と + が同期しているため内容は一致する。
    local osc52 = require("vim.ui.clipboard.osc52")
    local function paste() return { vim.fn.split(vim.fn.getreg(""), "\n"), vim.fn.getregtype("") } end
    vim.g.clipboard = {
        name = "OSC 52",
        copy = {
            ["+"] = osc52.copy("+"),
            ["*"] = osc52.copy("*"),
        },
        paste = {
            ["+"] = paste,
            ["*"] = paste,
        },
    }
end
