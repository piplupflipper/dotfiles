-- LSP progress 表示: fidget.nvim ---------------------------
-- 右下に控えめに LSP 進捗を出す。vim.notify も fidget に取り込まれるので、
-- resolver の不在通知 (vim.log.levels.WARN) も右下にスタックされる
-- (noice 側は notify / messages / lsp.progress をいずれも無効化してあり競合しない。
--  noice.lua のコメント参照: lsp.progress を明示しないと statusline を上書きする)
--
-- 通知ウィンドウは align=bottom で row = lines - (statusline + cmdheight) に SE
-- アンカーで置かれる。nvim の SE アンカーは exclusive なので最下行は statusline の
-- 1 つ上で終わり、statusline とは重ならない (実測)
return {
    "j-hui/fidget.nvim",
    cond = not vim.g.vscode, -- LSP 進捗 UI は vscode 側が表示 (LSP 自体も無効化)
    event = "LspAttach",
    opts = {
        progress = {
            display = {
                done_icon     = "✓",
                progress_icon = { pattern = "dots" },
            },
        },
        notification = {
            window = {
                winblend = 0, -- 端末背景色を見せる (iceberg 透過と整合)
                -- fidget の既定は none なので、全体の floating window 方針を明示的に適用する
                border = vim.o.winborder,
            },
        },
    },
}
