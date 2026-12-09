-- MR diff レビューワ。実体は独立リポジトリ piplupflipper/mrreview.nvim にあり、
-- ここにはこの環境向けの読み込み設定だけを置く。
--
-- :MrReview [base] [--dir <dir>] で開始 (dir は repo root/cwd 相対)。
-- :MrReviewScope ではレビュー単位を選んで開始する。候補は diff から自動導出した
-- コンポーネント/tests と、下の scopes に書いたパススコープの両方。
-- この diff に該当が無い候補は並ばない。
-- ]r/[r でファイル単位、]c/[c で hunk 単位 (ファイル境界を越えて) 移動。
return {
    "piplupflipper/mrreview.nvim",
    name = "mrreview",
    cond = not vim.g.vscode, -- 自作レビュー UI は vscode 配下では使わない
    -- :MrReviewFiles の一覧は fzf-lua を直に叩く (vim.ui.select では <CR> と <C-o> を
    -- 撃ち分けられない)。fzf-lua も同じ cond なので、読み込み条件はこれで変わらない。
    dependencies = { "ibhagwan/fzf-lua" },
    -- setup() が登録する user command を全て並べる。セッション中しか意味を持たない
    -- ものも、未ロード時に :Mr<Tab> で候補として出す (E492 ではなく「セッションが
    -- ありません」に落とす) ため対象に含める。
    cmd = {
        "MrReview", "MrReviewScope", "MrReviewFiles", "MrReviewNext", "MrReviewPrev", "MrReviewDiff", "MrReviewFold",
        "MrReviewClose", "MrReviewed", "MrReviewedClear", "MrReviewOff",
        "MrComment", "MrPeek", "MrThread", "MrNotes",
        "MrDraftToggle", "MrDraftPublish", "MrDraftDiscard",
    },
    -- キーヘルプはセッション外 (レビューバッファ以外) でも開けるようグローバルに張る。
    -- セッション中のレビューバッファでは buf_maps 側の同キー (buffer-local) が優先される
    keys = {
        { "<leader>m?", function() require("mrreview").show_help() end, desc = "MrReview: キーヘルプ (float)" },
        { "<leader>mf", function() require("mrreview").files() end,     desc = "MrReview: 変更ファイル一覧 (fzf)" },
    },
    -- 変更ファイルの並び順 (order) とレビュー単位 (scopes) は、レビューするリポジトリの構成に
    -- 合わせて overlay (lua/overlay/plugins/) の spec が opts として足す。lazy.nvim は同じ
    -- name の spec の opts を深くマージする
    opts = {},
    config = function(_, opts)
        require("mrreview").setup(opts)
    end,
}
