-- 表示行単位で上下移動
vim.keymap.set("n", "j", "gj")
vim.keymap.set("n", "k", "gk")

-- バッファ切替
vim.keymap.set("n", "<Tab>", ":bn<cr>", { silent = true })
vim.keymap.set("n", "<S-Tab>", ":bp<cr>", { silent = true })

-- 検索ハイライト解除
vim.keymap.set("n", "<C-l>", ":<C-u>nohlsearch<cr><C-l>", { silent = true })

-- redo
vim.keymap.set("n", "U", "<C-r>", { desc = "Redo" })

-- C/D との対称性: Y は行末までyank
vim.keymap.set("n", "Y", "y$")

-- インデント (1打鍵 + 選択維持)
vim.keymap.set("n", "<", "<<")
vim.keymap.set("n", ">", ">>")
vim.keymap.set("v", "<", "<gv")
vim.keymap.set("v", ">", ">gv")

-- x はyankレジスタを汚さない
vim.keymap.set("n", "x", '"_x', { silent = true })

-- * は次に飛ばず現在語にカーソル維持
vim.keymap.set("n", "*", "*N")

-- cmdline で readline 流の Home/End
vim.keymap.set("c", "<C-a>", "<Home>")
vim.keymap.set("c", "<C-e>", "<End>")

-- 端末から Ctrl+/ が <C-_> として届く場合と、<C-/> のまま届く場合の両方に対応。
-- Neovim 標準の gc/gcc へ remap するので、Treesitter injection の commentstring も使われる。
for _, lhs in ipairs({ "<C-_>", "<C-/>" }) do
    vim.keymap.set("n", lhs, "gcc", { remap = true, desc = "Comment toggle" })
    vim.keymap.set("x", lhs, "gc", { remap = true, desc = "Comment toggle" })
end

-- :e <dir>/ で Enter しても何もしない (cmdline を閉じず引き続きパス入力できる)
-- netrw を無効化しているため、そのまま実行すると E17 になるが、それ自体も鬱陶しいので握り潰す
local edit_cmds = {
    e = true,
    edit = true,
    ex = true,
    tabe = true,
    tabedit = true,
    tabnew = true,
    tabf = true,
    tabfind = true,
    sp = true,
    split = true,
    vs = true,
    vsp = true,
    vsplit = true,
    new = true,
    vnew = true,
    drop = true,
    view = true,
    sview = true,
    find = true,
    sf = true,
    sfind = true,
}
vim.keymap.set("c", "<CR>", function()
    if vim.fn.getcmdtype() ~= ":" then return "<CR>" end
    local cmd, arg = vim.fn.getcmdline():match("^%s*(%S+)%s+(.+)$")
    if cmd and edit_cmds[cmd] and arg:sub(-1) == "/" then return "" end
    return "<CR>"
end, { expr = true })

-- cmdline: wildmenu (noice の popupmenu 含む) 表示中だけ上下キーで候補選択
-- 通常 (補完していないとき) は履歴上下のまま
vim.keymap.set("c", "<Down>", function() return vim.fn.wildmenumode() == 1 and "<C-n>" or "<Down>" end, { expr = true })
vim.keymap.set("c", "<Up>", function() return vim.fn.wildmenumode() == 1 and "<C-p>" or "<Up>" end, { expr = true })

-- 全選択
vim.keymap.set("n", "<Leader>a", "ggVG")

-- ポップアップ (hover / 診断 float / gitsigns blame・preview / signature 等) の
-- 中身をクリップボード (+ レジスタ) にコピーする統一キー。
-- どの popup も floating window + テキスト buffer なのでソース非依存で扱える。
-- 押す時点で popup が表示されている必要がある (フォーカス中の float も対象)。
vim.keymap.set("n", "<Leader>yp", function()
    local cur = vim.api.nvim_get_current_win()
    local target
    if vim.api.nvim_win_get_config(cur).relative ~= "" then
        target = cur -- 既に float にフォーカスしている
    else
        for _, w in ipairs(vim.api.nvim_list_wins()) do
            if vim.api.nvim_win_get_config(w).relative ~= "" then
                target = w
                break
            end
        end
    end
    if not target then
        vim.notify("開いているポップアップがありません", vim.log.levels.WARN)
        return
    end
    local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(target), 0, -1, false)
    local text = vim.trim(table.concat(lines, "\n"))
    if text == "" then
        vim.notify("ポップアップが空です", vim.log.levels.WARN)
        return
    end
    vim.fn.setreg("+", text)
    vim.notify(("ポップアップをコピーしました (%d 行)"):format(#lines), vim.log.levels.INFO)
end, { desc = "Copy popup (float) contents to clipboard" })

-- バッファ閉じる (1つしか開いてなければ enew してから閉じる)
local function smart_bdelete(force)
    local buf = vim.api.nvim_get_current_buf()
    local listed = vim.tbl_filter(function(b) return vim.api.nvim_buf_is_loaded(b) and vim.bo[b].buflisted end, vim.api.nvim_list_bufs())
    if #listed > 1 then
        vim.cmd("bp")
    else
        vim.cmd("enew")
    end
    vim.api.nvim_buf_delete(buf, { force = force })
end

vim.api.nvim_create_user_command("BDel", function(opts) smart_bdelete(opts.bang) end, { bang = true, desc = "Smart buffer delete" })

vim.keymap.set("n", "<Leader>x", function() smart_bdelete(false) end, { desc = "Close buffer" })

-- 開いているファイルの絶対パスをクリップボードへ (:CopyPath)
-- Claude Code や Slack へパスを貼るときに使う。<leader>yp と同じく + レジスタ経由で
-- OSC52 / tmux へ流す (core/options.lua の clipboard 設定に従う)。
vim.api.nvim_create_user_command("CopyPath", function()
    local path = vim.api.nvim_buf_get_name(0)
    if path == "" then
        vim.notify("名前のないバッファです", vim.log.levels.WARN)
        return
    end
    path = vim.fn.fnamemodify(path, ":p")
    vim.fn.setreg("+", path)
    vim.notify("パスをコピーしました: " .. path, vim.log.levels.INFO)
end, { desc = "Copy absolute path of current file to clipboard" })

-- yank highlight (augroup で囲み、設定リロード時に重複登録されないようにする)
vim.api.nvim_create_autocmd("TextYankPost", {
    group = vim.api.nvim_create_augroup("dotfiles-yank-highlight", { clear = true }),
    callback = function() vim.hl.on_yank({ timeout = 300 }) end,
})

-- 設定の再読み込み (:ReloadConfig)
-- Lua モジュールは package.loaded にキャッシュされ単純な :source では反映されない。
-- core.* / lsp.* のキャッシュを消して init.common.lua と同じ順で再 require する。
-- プラグイン設定 (plugins/*.lua) は対象外: 変更時は :Lazy reload <name> か nvim 再起動。
local function reload_config()
    for name in pairs(package.loaded) do
        if name:match("^core%.") or name:match("^lsp%.") then package.loaded[name] = nil end
    end
    for _, mod in ipairs({ "core.options", "core.keymaps", "core.lsp", "core.help", "core.status" }) do
        local ok, err = pcall(require, mod)
        if not ok then
            vim.notify("reload 失敗: " .. mod .. "\n" .. tostring(err), vim.log.levels.ERROR)
            return
        end
    end
    vim.notify("nvim config 再読み込み (core/*, lsp/*)", vim.log.levels.INFO)
end
vim.api.nvim_create_user_command("ReloadConfig", reload_config, { desc = "Reload core nvim config (lua/core, lua/lsp)" })

-- dap-scratch: カーソル下の Python 関数から使い捨て pytest 雛形を生成 (core/dap_scratch.lua)。
-- 生成自体は nvim-dap 不要なので eager に定義し、モジュールは初回使用時に require する。
local function dap_scratch_open() require("core.dap_scratch").open() end
vim.keymap.set("n", "<leader>ds", dap_scratch_open, { silent = true, desc = "DAP: scratch 生成 (カーソル下の関数)" })
vim.api.nvim_create_user_command("DapScratch", dap_scratch_open, { desc = "カーソル下の Python 関数から dap-scratch を生成" })

-- Alt+hjkl のtmux透過移動は plugins/tmux-navigator.lua 側で設定
