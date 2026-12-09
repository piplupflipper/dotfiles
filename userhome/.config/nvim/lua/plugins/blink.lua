-- 補完: blink.cmp ------------------------------------------
-- v1.x pin (v2.0 で breaking change 予定)。prebuilt binary を使う設定。
-- LSP の capabilities を vim.lsp.config('*', ...) でグローバル登録するため、
-- nvim-lspconfig より先にロードしておく (lspconfig 側の dependencies で順序保証)
return {
    "saghen/blink.cmp",
    cond = not vim.g.vscode, -- 補完は vscode 内蔵
    version = "1.*",
    dependencies = { "rafamadriz/friendly-snippets" },
    opts = {
        -- enter preset: <CR> 確定 / <C-n>/<C-p> 移動 / <C-space> 開く / <C-e> 閉じる。
        -- preselect = false (下の completion.list.selection) なので、ポップアップが出ていても
        -- 候補を選ぶまでは何も選択されておらず、<CR> は accept が空振りして fallback = 素の改行。
        -- 「途中まで打った文字列で確定したい」ときに先頭候補が入ってしまう事故を防ぐ。
        -- 候補を入れたいときは Tab / <C-n> で明示的に選んでから <CR>。
        -- Tab / S-Tab は候補移動を最優先し、メニューが無いときはスニペットジャンプ →
        -- 素の Tab の順に fallback する
        keymap = {
            preset = "enter",
            ["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
            ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
        },
        appearance = { nerd_font_variant = "mono" },
        completion = {
            documentation = { auto_show = true, auto_show_delay_ms = 200 },
            ghost_text     = { enabled = false }, -- リッチ UI 控えめ方針
            -- preselect を切って「未選択」状態を作る。auto_insert も切り、
            -- 選択中の候補がバッファへ先行挿入されない (確定するまで入力文字のまま) ようにする
            list           = { selection = { preselect = false, auto_insert = false } },
        },
        sources = {
            -- lazydev: nvim Lua 設定編集時の require / vim API 補完 (plugins/lazydev.lua)
            default = { "lazydev", "lsp", "path", "snippets", "buffer" },
            -- DAP REPL はデバッグセッション由来の補完に切り替える (core/blink_dap.lua)。
            -- buffer 等の標準ソースだと見えている単語しか出ず、属性名などが補完できない。
            -- buffer は dap の fallbacks 先としてリストに置く (リスト外だと fallback 不可)
            per_filetype = {
                ["dap-repl"] = { "dap", "buffer" },
            },
            providers = {
                lazydev = {
                    name = "LazyDev",
                    module = "lazydev.integrations.blink",
                    -- lua_ls より lazydev の候補を優先する (公式推奨値)
                    score_offset = 100,
                },
                dap = {
                    name = "DAP",
                    module = "core.blink_dap",
                    -- セッション無し/アダプタ非対応時は enabled()=false → buffer へ
                    fallbacks = { "buffer" },
                },
            },
        },
        snippets  = { preset = "default" },
        fuzzy     = { implementation = "prefer_rust_with_warning" }, -- prebuilt 優先、fallback Lua
        signature = { enabled = true },
        -- cmdline は noice.nvim の中央 popupmenu (command_palette preset) に任せる。
        -- blink.cmp は v1.x のデフォルトで cmdline にも介入するため、明示的に無効化する
        cmdline   = { enabled = false },
    },
    config = function(_, opts)
        require("blink.cmp").setup(opts)
        -- 全 LSP server のデフォルト capabilities として登録 (specs ループで上書きされない)
        vim.lsp.config("*", {
            capabilities = require("blink.cmp").get_lsp_capabilities(),
        })
    end,
}
