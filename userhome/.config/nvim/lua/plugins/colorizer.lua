-- カラーコードのインライン色プレビュー: nvim-colorizer
-- #rrggbb / rgb() などをその色で表示する。termguicolors 前提 (core/options.lua で有効)。
-- 本家 norcalli/nvim-colorizer.lua は 2021 年頃から未メンテのため、
-- 実質後継の catgoose fork を使う (setup API は互換)。
return {
    "catgoose/nvim-colorizer.lua",
    cond = not vim.g.vscode, -- 色プレビューは vscode 拡張側で表示
    event = { "BufReadPre", "BufNewFile" },
    opts = {
        -- デフォルト ("*") は全 filetype にアタッチし巨大ファイルでも走るため、
        -- 色コードが実際に出る filetype に絞る
        filetypes = {
            "css", "scss", "html",
            "javascript", "typescript", "javascriptreact", "typescriptreact",
            "lua", "vim", "fish", "tmux", "toml", "yaml", "conf",
        },
    },
}
