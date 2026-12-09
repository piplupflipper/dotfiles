-- TODO/FIXME/HACK/NOTE コメントのハイライトとジャンプ・一覧: todo-comments.nvim
-- 一覧は fzf-lua 連携 (:TodoFzfLua)。rg 必須 (mise 管理)。
return {
    "folke/todo-comments.nvim",
    cond = not vim.g.vscode,
    dependencies = { "nvim-lua/plenary.nvim" },
    event = { "BufReadPre", "BufNewFile" },
    keys = {
        { "<leader>ft", "<cmd>TodoFzfLua<cr>", desc = "Find: TODO comments" },
        { "]t", function() require("todo-comments").jump_next() end, desc = "Next TODO comment" },
        { "[t", function() require("todo-comments").jump_prev() end, desc = "Prev TODO comment" },
    },
    opts = {},
}
