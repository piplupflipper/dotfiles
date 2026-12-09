-- git 差分 UI: diffview.nvim ------------------------------
-- ファイルパネル付きの side-by-side diff。MR レビュー (gitlab.nvim) の
-- diff 表示基盤でもある。単体でも以下のように使える:
--   :DiffviewOpen                     作業ツリーの差分 (HEAD 比較)
--   :DiffviewOpen origin/main...HEAD  merge-base 比較 (MR 相当の差分)
--   :DiffviewFileHistory %            現在ファイルの更新履歴
-- 本家 sindrets/diffview.nvim はメンテ停止のため、事実上の後継 fork
-- (gitlab.nvim README 推奨) を使う。
return {
    "dlyongemallo/diffview.nvim",
    cond = not vim.g.vscode, -- diff 表示は vscode 内蔵
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory", "DiffviewToggleFiles" },
    keys = {
        {
            "<leader>gv",
            function()
                if require("diffview.lib").get_current_view() then
                    vim.cmd.DiffviewClose()
                else
                    vim.cmd.DiffviewOpen()
                end
            end,
            desc = "Git: diffview toggle",
        },
        { "<leader>gH", "<cmd>DiffviewFileHistory %<cr>", desc = "Git: file history (diffview)" },
    },
    opts = {
        enhanced_diff_hl = true, -- 変更行内のワードレベル差分も強調する
    },
}
