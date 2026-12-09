-- シンタックスハイライト: nvim-treesitter (main ブランチ)
-- master は nvim 0.12 非互換 (injection 解析で get_range(nil) エラー) のため、
-- 0.11+ 用に書き直された main ブランチに移行。ハイライトは core の
-- vim.treesitter.start で有効化し、パーサは install() で管理する。
-- indent モジュールは廃止されたので indent は runtime の filetype 設定に委ねる
-- (TS indent が欲しい場合は indentexpr = require'nvim-treesitter'.indentexpr() を設定)。
return {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false,
    build = ":TSUpdate",
    config = function()
        local nts = require("nvim-treesitter")
        nts.setup()

        -- 使う言語のパーサを未導入のものだけ install (非同期)
        local want = {
            "bash", "c", "cpp", "css", "diff", "dockerfile", "fish",
            "git_config", "git_rebase", "gitcommit", "gitignore",
            "json", "lua", "luadoc", "markdown", "markdown_inline",
            "python", "query", "rust", "toml", "tsx", "typescript",
            "vim", "vimdoc", "yaml",
        }
        local ok_inst, installed = pcall(nts.get_installed)
        local have = {}
        for _, l in ipairs(ok_inst and installed or {}) do have[l] = true end
        local missing = vim.tbl_filter(function(l) return not have[l] end, want)
        if #missing > 0 then nts.install(missing) end

        -- filetype ごとに core の treesitter ハイライトを起動 (パーサがあれば)
        vim.api.nvim_create_autocmd("FileType", {
            group = vim.api.nvim_create_augroup("dotfiles-treesitter", { clear = true }),
            callback = function(args)
                pcall(vim.treesitter.start, args.buf)
            end,
        })
    end,
}
