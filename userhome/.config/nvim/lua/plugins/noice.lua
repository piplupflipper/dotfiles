-- cmdline / popupmenu を VS Code command palette 風のポップアップ表示にする
-- パス補完が popupmenu に出て上下キーで候補選択できる
-- messages/notify/LSP progress の置換は無効化し、cmdline UI のみに影響を絞っている
return {
    "folke/noice.nvim",
    cond = not vim.g.vscode, -- vscode-neovim は自前 GUI で ext_cmdline 等を使うため非互換
    event = "VeryLazy",
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = {
        cmdline = { view = "cmdline_popup" },
        messages = { enabled = false },
        notify   = { enabled = false },
        -- LSP progress は fidget に任せる (fidget.lua 参照)。
        -- noice の lsp 配下に enabled は無く (progress/override/hover/signature/
        -- message/documentation のみ)、lsp = { enabled = false } と書いても既定の
        -- lsp.progress.enabled = true が生き残る。progress の view は mini で
        -- position.row = -1 = 画面最下行、つまり statusline の行に重ねて描かれ、
        -- lualine のフルパス表示を上書きしていた。必ず progress を明示する。
        -- hover は noice に任せない。noice は vim.lsp.buf.hover を自前の view に差し替えるが、
        -- core/lsp.lua の hover / peek は nvim 標準の open_floating_preview で描き、開いた
        -- 時点でフォーカスを入れる (noice の view にはその手段が無い)。二重の経路を残さない。
        lsp      = { progress = { enabled = false }, hover = { enabled = false } },
        popupmenu = { enabled = true, backend = "nui" },
        -- cmdline と popupmenu を画面上部に一体表示 (VS Code command palette 風)
        -- 縦中央配置は補完件数が多い時に枠を突き抜けて表示が崩れるため不採用
        presets = {
            command_palette = true,
            -- noice の LSP signature view は既定で border=none。
            -- insert 中の signature help も共通の角丸枠で表示する (hover は上で noice から外した)。
            lsp_doc_border = true,
        },
    },
}
