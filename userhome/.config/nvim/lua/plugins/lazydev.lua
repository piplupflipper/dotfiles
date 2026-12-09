-- nvim 設定 (Lua) 編集向けの lua_ls 強化: lazydev.nvim (neodev 後継)
-- lua_ls の workspace library は specs.lua で VIMRUNTIME しか渡していないため、
-- プラグインのモジュール (require("fzf-lua") 等) や vim.uv の型が補完・診断に
-- 載らない。lazydev が「実際に require したプラグイン」の型を動的に追加する。
-- lua ファイルを開いたときだけロード (ft)。blink への source 追加は blink.lua 側。
return {
    "folke/lazydev.nvim",
    ft = "lua",
    opts = {
        library = {
            -- vim.uv (luv) の型定義。"vim%.uv" を含むファイルでのみ有効化
            { path = "${3rd}/luv/library", words = { "vim%.uv" } },
        },
    },
}
