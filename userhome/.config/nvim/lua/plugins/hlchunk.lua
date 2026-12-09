-- 現在のコードチャンク(スコープ)を枠線でハイライト: hlchunk.nvim
-- 移植元踏襲: chunk(枠線) + line_num ハイライトを有効、indent ガイドは無効。
-- chunk.textobject = "ac" で現在チャンクを選択できる (例: vac / dac)。
return {
    "shellRaining/hlchunk.nvim",
    cond = not vim.g.vscode, -- 枠線/インデント表示は vscode 側が担当
    event = { "BufReadPre", "BufNewFile" },
    config = function()
        require("hlchunk").setup({
            chunk = {
                enable = true,
                use_treesitter = true,
                chars = {
                    horizontal_line = "═",
                    vertical_line = "║",
                    left_top = "╔",
                    left_bottom = "╚",
                    right_arrow = "▶",
                },
                duration = 100,
                delay = 100,
                textobject = "ac",
            },
            indent = {
                enable = false,
                use_treesitter = false,
            },
            line_num = {
                enable = true,
                use_treesitter = true,
            },
        })
    end,
}
