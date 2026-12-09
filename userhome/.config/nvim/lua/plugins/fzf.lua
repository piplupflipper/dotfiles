-- ファジーファインダ: fzf-lua -----------------------------
-- ファイル検索 (<C-p>) / live grep / buffer / LSP ピッカー等を fzf の
-- 浮動ウィンドウで提供する。依存: fzf (必須) + rg (live grep に必須)。
-- fd / bat があればファイル列挙の高速化・preview の美化に使われる (任意)。
-- LSP 連携キーマップ (参照/シンボル/診断) は core/lsp.lua の LspAttach 側。

-- 現在バッファのあるディレクトリ。名前なしバッファや非ファイル (terminal / help /
-- ピッカー等、buftype が空でないもの) では cwd にフォールバックする。
local function buf_dir()
    local name = vim.api.nvim_buf_get_name(0)
    if name == "" or vim.bo.buftype ~= "" then
        return vim.uv.cwd()
    end
    return vim.fn.fnamemodify(name, ":p:h")
end

return {
    "ibhagwan/fzf-lua",
    cond = not vim.g.vscode, -- fuzzy finder は vscode quick open
    dependencies = { "nvim-tree/nvim-web-devicons" },
    cmd = "FzfLua",
    -- vim.ui.select (code action / gitlab.nvim の MR 選択等) を fzf に委譲する。
    -- 遅延ロードでも効くよう、初回の vim.ui.select 呼び出しで fzf-lua をロードして
    -- register_ui_select (config 内) に差し替えてから再呼び出しする。
    init = function()
        ---@diagnostic disable-next-line: duplicate-set-field
        vim.ui.select = function(...)
            require("lazy").load({ plugins = { "fzf-lua" } })
            return vim.ui.select(...)
        end
    end,
    config = function(_, opts)
        require("fzf-lua").setup(opts)
        require("fzf-lua").register_ui_select()
    end,
    keys = {
        { "<C-p>",      function() require("fzf-lua").files() end,      desc = "Find: files" },
        { "<leader>ff", function() require("fzf-lua").files() end,      desc = "Find: files" },
        { "<leader>fg", function() require("fzf-lua").live_grep() end,  desc = "Find: live grep" },
        { "<leader>f.", function() require("fzf-lua").live_grep({ cwd = buf_dir() }) end, desc = "Find: live grep (current file's dir)" },
        { "<leader>fb", function() require("fzf-lua").buffers() end,    desc = "Find: buffers" },
        { "<leader>fl", function() require("fzf-lua").blines() end,     desc = "Find: buffer lines" },
        { "<leader>fw", function() require("fzf-lua").grep_cword() end, desc = "Find: word under cursor" },
        { "<leader>fh", function() require("fzf-lua").help_tags() end,  desc = "Find: help tags" },
        { "<leader>fk", function() require("fzf-lua").keymaps() end,    desc = "Find: keymaps" },
        { "<leader>fp", function() require("fzf-lua").resume() end,     desc = "Find: resume" },
    },
    opts = {
        -- 端末/tmux ペイン幅に応じて preview を横/縦自動切替 (flex)
        winopts = {
            height  = 0.90,
            width   = 0.90,
            preview = { layout = "flex" },
        },
        -- fzf-lua の既定は fd / rg とも隠しファイルを列挙しない。この dotfiles の
        -- ように実体が .config/ 等ドット始まりディレクトリ配下にあるリポジトリでは
        -- ファイル検索も grep もその配下を丸ごと取りこぼす (このリポジトリでは
        -- <C-p> が 9 件しか出ず、live grep は常に 0 件だった) ため既定を ON にする。
        -- ピッカー内では alt-h で hidden、alt-i で gitignore をトグル可。
        files = { hidden = true },
        grep = {
            hidden = true,
            -- files の fd_opts と違い grep 側の既定には .git 除外が無く、hidden を
            -- 有効にすると .git/ 配下 (hooks の *.sample 等) までヒットするので落とす。
            -- 先頭部分は fzf-lua の既定値 (defaults.lua の grep.rg_opts) の写しなので、
            -- fzf-lua 更新時は乖離していないか確認すること。
            rg_opts = "--column --line-number --no-heading --color=always --smart-case "
                .. "--max-columns=4096 -g '!.git/' -e",
        },
    },
}
