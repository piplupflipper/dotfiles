-- sandwich: saiw( で単語を () で囲む、sd( / sdb で囲みを削除、sr("/srb" で囲みを変更
return {
    "machakann/vim-sandwich",
    event = "VeryLazy",
    init = function()
        -- sa/sd/sr 入力中に s (=cl) が暴発しないよう無効化 (README 推奨)
        vim.keymap.set({ "n", "x" }, "s", "<Nop>")
    end,
}
