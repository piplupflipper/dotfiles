-- 強化版インクリメント/デクリメント: dial.nvim
-- <C-a>/<C-x> で整数(10/16/8/2進)・日付・時刻・真偽値・日本語曜日などを増減。
return {
    "monaqa/dial.nvim",
    event = "VeryLazy",
    config = function()
        local map = require("dial.map")
        vim.keymap.set("n", "<C-a>", map.inc_normal(), { noremap = true, desc = "dial: increment" })
        vim.keymap.set("n", "<C-x>", map.dec_normal(), { noremap = true, desc = "dial: decrement" })
        vim.keymap.set("v", "<C-a>", map.inc_visual(), { noremap = true, desc = "dial: increment" })
        vim.keymap.set("v", "<C-x>", map.dec_visual(), { noremap = true, desc = "dial: decrement" })

        local augend = require("dial.augend")
        require("dial.config").augends:register_group({
            default = {
                augend.integer.alias.decimal,
                augend.integer.alias.decimal_int,
                augend.integer.alias.hex,
                augend.integer.alias.octal,
                augend.integer.alias.binary,
                augend.date.alias["%Y/%m/%d"],
                augend.date.alias["%m/%d"],
                augend.date.alias["%-m/%-d"],
                augend.date.alias["%Y-%m-%d"],
                augend.date.alias["%Y年%-m月%-d日"],
                augend.date.alias["%Y年%-m月%-d日(%ja)"],
                augend.date.alias["%H:%M:%S"],
                augend.date.alias["%H:%M"],
                augend.constant.alias.ja_weekday,
                augend.constant.alias.ja_weekday_full,
                augend.constant.alias.bool,
            },
        })
    end,
}
