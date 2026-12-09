-- バッファタブ (+ アイコン用 nvim-web-devicons)
return {
    { "nvim-tree/nvim-web-devicons", cond = not vim.g.vscode },
    {
        "akinsho/bufferline.nvim",
        cond = not vim.g.vscode, -- バッファタブは vscode のタブが担当
        version = "*",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        config = function()
            require("bufferline").setup({
                options = {
                    mode = "buffers",
                    separator_style = "thin",
                },
            })
        end,
    },
}
