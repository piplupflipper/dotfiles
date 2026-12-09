-- treesitter テキストオブジェクト: nvim-treesitter-textobjects (main ブランチ)
-- treesitter 本体を main へ移行済みのため、textobjects も main ブランチを使う
-- (master とは API が異なり、select/move を手動でキーマップする)。
-- 注: チャンク選択の "ac" は hlchunk が使用しているため、ここでは class 系を避け
-- 関数 (af/if) と引数 (aa/ia)・関数移動 (]m/[m) のみ割り当てる。
return {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main",
    event = { "BufReadPre", "BufNewFile" },
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    config = function()
        require("nvim-treesitter-textobjects").setup({
            select = { lookahead = true },
            move = { set_jumps = true },
        })
        local select = require("nvim-treesitter-textobjects.select")
        local move = require("nvim-treesitter-textobjects.move")
        local function tmap(modes, lhs, fn, desc)
            vim.keymap.set(modes, lhs, fn, { desc = desc })
        end
        -- select (visual / operator-pending)
        tmap({ "x", "o" }, "af", function() select.select_textobject("@function.outer", "textobjects") end, "TS: a function")
        tmap({ "x", "o" }, "if", function() select.select_textobject("@function.inner", "textobjects") end, "TS: inner function")
        tmap({ "x", "o" }, "aa", function() select.select_textobject("@parameter.outer", "textobjects") end, "TS: a parameter")
        tmap({ "x", "o" }, "ia", function() select.select_textobject("@parameter.inner", "textobjects") end, "TS: inner parameter")
        -- move (関数の前後へジャンプ)
        tmap({ "n", "x", "o" }, "]m", function() move.goto_next_start("@function.outer", "textobjects") end, "TS: next function")
        tmap({ "n", "x", "o" }, "[m", function() move.goto_previous_start("@function.outer", "textobjects") end, "TS: prev function")
        tmap({ "n", "x", "o" }, "]M", function() move.goto_next_end("@function.outer", "textobjects") end, "TS: next function end")
        tmap({ "n", "x", "o" }, "[M", function() move.goto_previous_end("@function.outer", "textobjects") end, "TS: prev function end")
    end,
}
