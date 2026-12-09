-- 縦スクロールバー: nvim-scrollview -----------------------------
-- ブラウザのような位置スライダーを右端に出し、長いソース内の現在位置を把握する。
-- MrReview の diff レビューで「今どの辺を見ているか」を掴むのが主目的だが、汎用に効く。
-- バー上に診断/検索位置のサインも重ねる。配色は vscode 側が描くので vscode では無効。
return {
    "dstein64/nvim-scrollview",
    cond = not vim.g.vscode,
    event = "VeryLazy",
    opts = {
        -- スクロール可能なときだけ、アクティブウィンドウに 1 本だけ出す
        -- (base|work の分割レビューでバーが二重に出てうるさくならないように)。
        current_only = true,
        winblend = 30, -- 少し透過させて主張を抑える
        -- ツリー/ヘルプ/quickfix 等のユーティリティ窓には出さない
        excluded_filetypes = { "neo-tree", "help", "qf", "noice", "lazy" },
        -- バー上に診断 (✘▲) と検索ヒットの位置も重ねて、移動先の当たりを付けやすくする
        signs_on_startup = { "diagnostics", "search" },
    },
    config = function(_, opts)
        require("scrollview").setup(opts)
    end,
}
