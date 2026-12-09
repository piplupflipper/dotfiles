-- GitLab MR レビュー: gitlab.nvim --------------------------
-- MR ブランチを checkout した状態で glS (または glc で MR 選択) すると、
-- diffview ベースのレビュー画面 (diff + discussion ツリー) が開く。
-- コメント作成・返信・resolve・approve・merge まで nvim 内で完結する
-- (同梱の Go 製サーバが GitLab API を仲介)。キーマップは :DotfilesHelp 参照。
--
-- 認証: 環境変数 GITLAB_TOKEN (api scope の PAT)。self-hosted は GITLAB_URL も
--       設定する。token は dotfiles 管理外で供給すること (例: 管理外ファイル
--       ~/.config/fish/conf.d/secrets.fish に set -gx GITLAB_TOKEN ... を書く)。
--       プロジェクトルートの .gitlab.nvim ファイルでも代用可 (要 gitignore)。
-- ビルド: build フックで Go バイナリをコンパイルする (go は dotfiles.sh setup が導入)。
return {
    "harrisoncramer/gitlab.nvim",
    cond = not vim.g.vscode, -- vscode-neovim では使わない (Go サーバ + 全画面レビュー UI)
    dependencies = {
        "MunifTanjim/nui.nvim",
        "nvim-lua/plenary.nvim",
        "dlyongemallo/diffview.nvim",
        "nvim-tree/nvim-web-devicons",
    },
    build = function() require("gitlab.server").build(true) end,
    -- 起動時からグローバルキーマップ (gl* 系) を有効にする。
    -- setup() はキーマップ登録のみで、Go サーバは review 開始時に起動する。
    event = "VeryLazy",
    config = function()
        require("gitlab").setup({
            reviewer_settings = {
                diffview = {
                    -- diffview を --imply-local 付きで開く。glS は MR ブランチを
                    -- checkout した状態で使うため HEAD = MR head となり、head 側
                    -- (変更後) がディスク上の実ファイルに切り替わる。これにより
                    -- その側で LSP (hover/定義ジャンプ/診断/参照) が使える。
                    -- 注意: base 側 (変更前) は git 由来の仮想バッファのままで LSP は
                    -- 効かない。また head 側は実ファイルなので編集はワーキングツリー
                    -- への本物の変更になる。
                    imply_local = true,
                },
            },
        })
    end,
}
