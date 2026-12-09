-- Chromium で PNG 化した SVG を含め、PNG を Sixel で表示する。
-- herdr は外側にも Kitty Graphics Protocol を要求するため、この設定では無効化する。
return {
    "3rd/image.nvim",
    lazy = false,
    build = false,
    cond = not vim.g.vscode and vim.env.HERDR_ENV ~= "1",
    opts = {
        backend = "sixel",
        processor = "magick_cli",
        hijack_file_patterns = { "*.png" },
        max_width_window_percentage = 100,
        max_height_window_percentage = 90,
        integrations = {
            markdown = { enabled = false },
            asciidoc = { enabled = false },
            neorg = { enabled = false },
            rst = { enabled = false },
            typst = { enabled = false },
        },
    },
}
