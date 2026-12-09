-- LLM のインライン補完: minuet-ai.nvim の virtualtext ------------------------
-- 打っている途中に、カーソルの後ろへ LLM の候補を灰色で出す (Copilot の inline completion と同じ使い方)。
-- OpenAI 互換の /v1/completions を FIM (fill-in-the-middle) で呼ぶ。問い合わせ先は環境変数で渡す:
--   MINUET_FIM_END_POINT  /v1/completions までの URL
--   MINUET_FIM_MODEL      送るモデル名
-- 2 つが揃ったマシンだけで読み込む。問い合わせ先は fish の overlay.d (overlay のリポジトリ) などで設定する。
-- vLLM は suffix 引数を受け付けないので、FIM のトークンを入れたプロンプトをこちらで組む (suffix = false)。
-- トークンは Qwen の <|fim_prefix|> / <|fim_suffix|> / <|fim_middle|>。別系統のモデルに向けたら書き換える。
local end_point = vim.env.MINUET_FIM_END_POINT
local model = vim.env.MINUET_FIM_MODEL

-- 秘密を含みうるファイルの中身は送らない
local function not_secret_file()
    local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t")
    return not (name == ".env" or name:match("^%.env%.") or name:match("%.pem$") or name:match("%.key$"))
end

return {
    "milanglacier/minuet-ai.nvim",
    cond = not vim.g.vscode and end_point ~= nil and end_point ~= "" and model ~= nil and model ~= "",
    -- 自動で出す印は FileType の autocmd がバッファに付けるので、最初のファイルの FileType より前に読み込む
    event = { "BufReadPre", "BufNewFile" },
    opts = {
        provider = "openai_fim_compatible",
        -- 候補は 1 つ。打鍵ごとに要求が飛ぶので、共有の GPU を占有しないよう控えめにする
        n_completions = 1,
        -- カーソルの前後から送る文字数の合計 (約 1,000 トークン)
        context_window = 4000,
        request_timeout = 3,
        notify = "warn",
        enable_predicates = { not_secret_file },
        virtualtext = {
            -- 文章を書くファイルでは自動で出さない (<A-n> で手動なら出せる)
            auto_trigger_ft = { "*" },
            auto_trigger_ignore_ft = { "markdown", "text", "gitcommit", "gitrebase" },
            -- blink.cmp のメニューは打鍵のたびに開くので、メニューが出ていても候補を出す
            show_on_completion_menu = true,
            -- <A-h/j/k/l> はペイン移動 (tmux-navigator.lua) が使うので避ける。<Tab> は blink.cmp が使う
            keymap = {
                accept         = "<A-A>", -- 候補を全部確定
                accept_line    = "<A-a>", -- 1 行だけ確定
                accept_n_lines = "<A-z>", -- n 行確定 (続けて数字と <CR>)
                next           = "<A-n>", -- 次の候補 / 候補が無ければ手動で要求
                prev           = "<A-p>", -- 前の候補 / 候補が無ければ手動で要求
                dismiss        = "<A-e>", -- 候補を消す
            },
        },
        provider_options = {
            openai_fim_compatible = {
                name = "FIM",
                end_point = end_point,
                model = model,
                -- 問い合わせ先が API キーを求めない前提。minuet は空でない値を要求するのでダミーを返す
                api_key = function() return "unused" end,
                stream = true,
                template = {
                    prompt = function(context_before_cursor, context_after_cursor, _)
                        return "<|fim_prefix|>" .. context_before_cursor
                            .. "<|fim_suffix|>" .. context_after_cursor
                            .. "<|fim_middle|>"
                    end,
                    suffix = false,
                },
                optional = {
                    max_tokens = 64,
                    stop = { "\n\n" },
                },
            },
        },
    },
}
