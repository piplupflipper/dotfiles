-- ターミナルマルチプレクサのペイン + nvim 分割の透過移動 (Alt+hjkl)
--
-- 二段構えになっている。前段 (multiplexer 側) が「pane の前面が vim か」を判定して
-- vim ならキーを pane に転送し、後段 (nvim 側) が「分割を移動 → その方向が端なら
-- multiplexer のペイン移動」を行う。
--
-- tmux:
--   前段は ~/.tmux.conf の is_vim + bind-key -n 'M-h' if-shell ...、
--   後段は vim-tmux-navigator の TmuxNavigate*。
--
-- herdr (pane に HERDR_ENV=1 / HERDR_PANE_ID=<id> が自動で入る):
--   前段は ~/.local/bin/herdr-pane-nav (~/.config/herdr/config.toml の
--   [[keys.command]] から alt+hjkl で呼ばれる)、後段は下の herdr_navigate。
--   後段を自前で書く必要があるのは、vim-tmux-navigator が tmux 決め打ちだから。
--   plugin/tmux_navigator.vim の s:TmuxCommand() が `tmux -S <socket> ...` を直に
--   組み立て、$TMUX とバイナリ名 tmux/tmate にハードコードされていて、
--   multiplexer を差し替えるフックが存在しない。
local HERDR_DIRECTION = { h = "left", j = "down", k = "up", l = "right" }

-- vim-tmux-navigator の s:TmuxAwareNavigate と同じ判定方法。
-- 先に nvim の分割移動を試し、カレントウィンドウが変わらなければ「その方向は端」と
-- みなして herdr のペインフォーカス移動に委ねる。
local function herdr_navigate(wincmd)
    return function()
        local win_before = vim.api.nvim_get_current_win()
        pcall(vim.cmd, "wincmd " .. wincmd)
        if vim.api.nvim_get_current_win() ~= win_before then
            return
        end
        local pane_id = vim.env.HERDR_PANE_ID
        if pane_id == nil or pane_id == "" then
            return
        end
        -- tmux 側の tmux_navigator_save_on_switch = 2 (ペインを離れるとき :wall) と挙動を揃える
        pcall(vim.cmd, "silent! wall")
        -- vim.system は nvim 0.10+ の非同期 API (mise で 0.12 系を導入している)。
        -- 同期待ちすると herdr 側のフォーカスが移るまで nvim が固まるので待たない。
        vim.system({ "herdr", "pane", "focus", "--direction", HERDR_DIRECTION[wincmd], "--pane", pane_id })
    end
end

-- HERDR_ENV は pane 起動時に固定されるので、spec 生成時に一度判定すれば足りる。
local function nav_keys()
    if vim.env.HERDR_ENV == "1" then
        return {
            { "<A-h>", herdr_navigate("h"), silent = true, desc = "herdr: 左の分割 / ペインへ" },
            { "<A-j>", herdr_navigate("j"), silent = true, desc = "herdr: 下の分割 / ペインへ" },
            { "<A-k>", herdr_navigate("k"), silent = true, desc = "herdr: 上の分割 / ペインへ" },
            { "<A-l>", herdr_navigate("l"), silent = true, desc = "herdr: 右の分割 / ペインへ" },
        }
    end
    return {
        { "<A-h>", "<cmd>TmuxNavigateLeft<cr>",  silent = true },
        { "<A-j>", "<cmd>TmuxNavigateDown<cr>",  silent = true },
        { "<A-k>", "<cmd>TmuxNavigateUp<cr>",    silent = true },
        { "<A-l>", "<cmd>TmuxNavigateRight<cr>", silent = true },
    }
end

return {
    "christoomey/vim-tmux-navigator",
    cond = not vim.g.vscode, -- vscode 配下では tmux ペイン移動は無意味
    init = function()
        -- tmux 用の設定 (herdr 分岐では使わないが、同じ nvim 設定で tmux にも入るため常に設定する)
        vim.g.tmux_navigator_no_mappings = 1
        vim.g.tmux_navigator_save_on_switch = 2
    end,
    keys = nav_keys(),
}
