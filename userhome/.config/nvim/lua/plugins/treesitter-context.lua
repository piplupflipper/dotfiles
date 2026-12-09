-- 現在スコープ (関数/クラス等) のシグネチャを画面上端に固定表示: treesitter-context
-- 長い関数や大きな diff を読むときに「今どこの中か」を見失わない。
-- vim.treesitter (core API) ベースなので treesitter main ブランチ構成でも動く。
-- 一時的に消したいときは :TSContext toggle。
return {
    "nvim-treesitter/nvim-treesitter-context",
    cond = not vim.g.vscode,
    event = { "BufReadPre", "BufNewFile" },
    opts = {
        -- 深いネストで画面を占領しないよう上限を絞る
        max_lines = 4,
        -- 各スコープの表示は 1 行に切り詰める (複数行シグネチャの折返しを防ぐ)
        multiline_threshold = 1,
    },
}
