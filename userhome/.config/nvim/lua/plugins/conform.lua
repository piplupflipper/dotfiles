-- フォーマッタ: conform.nvim --------------------------------
-- format on save を全 ft で有効。LSP の format 機能は LspAttach で
-- 無効化済みなので、ここでも lsp_format = "never" で明示的に fallback を切る。
-- formatter の command は lsp/resolver で解決し、プロジェクト依存
-- (node_modules/.bin, .venv/bin) を優先 → 無ければグローバル PATH
-- (LSP の resolver と同じ「プロジェクト依存優先」思想を共有する)
return {
    "stevearc/conform.nvim",
    cond = not vim.g.vscode, -- 整形は vscode 側に委譲 (二重整形を避ける)
    event = { "BufWritePre" },
    cmd = { "ConformInfo" },
    opts = {
        -- biome-check: format + lint fix + import organize を一発で適用 (JS/TS/JSON/CSS/GraphQL)
        -- yaml/markdown は biome 未対応のため format on save 対象外 (必要なら手動で別ツール)
        formatters_by_ft = {
            json            = { "biome-check" },
            jsonc           = { "biome-check" },
            typescript      = { "biome-check" },
            typescriptreact = { "biome-check" },
            javascript      = { "biome-check" },
            javascriptreact = { "biome-check" },
            css             = { "biome-check" },
            graphql         = { "biome-check" },
            toml            = { "taplo" },
            python          = { "ruff_format" },
            lua             = { "stylua" },
            sh              = { "shfmt" },
            bash            = { "shfmt" },
            fish            = { "fish_indent" },
            c               = { "clang_format" },
            cpp             = { "clang_format" },
            rust            = { "rustfmt" },
        },
        format_on_save = {
            timeout_ms = 2000,
            lsp_format = "never",
        },
        -- conform に prefer_local オプションは無いため、command を関数にして
        -- resolver でプロジェクト依存 (node_modules/.bin, .venv/bin) を解決する。
        -- 見つからなければグローバル PATH のバイナリ名にフォールバックする
        -- (conform の available 判定は解決後のパスに対して行われる)
        formatters = {
            biome = {
                command = function(_, ctx)
                    return require("lsp.resolver").node_bin("biome", ctx.filename) or "biome"
                end,
            },
            ["biome-check"] = {
                command = function(_, ctx)
                    return require("lsp.resolver").node_bin("biome", ctx.filename) or "biome"
                end,
            },
            ruff_format = {
                command = function(_, ctx)
                    return require("lsp.resolver").python_bin("ruff", ctx.filename) or "ruff"
                end,
            },
        },
    },
}
