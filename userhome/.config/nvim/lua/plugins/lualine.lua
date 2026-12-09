-- ステータスライン: lualine.nvim
-- branch / 診断数 / ファイル種別 / 位置などを下部に表示。テーマは iceberg に合わせる。

-- MrReview セッションの状態 (レビュー中の MR / 進捗 / base・HEAD のずれ)。
-- mrreview は cmd 遅延ロードなので require せず package.loaded を直接見る。
-- statusline は 1 描画ごとに評価されるため、require すると起動時にロードが走って
-- 遅延指定が無意味になる。未ロード (= レビュー未開始) なら何も出さない。
local function mrreview_status()
    local mod = package.loaded["mrreview"]
    return mod and mod.status and mod.status() or nil
end

-- レビュー中の MR と進捗。色は lualine_c の既定に任せる。
local mrreview_component = {
    function() return (mrreview_status() or {}).text or "" end,
    cond = function() return mrreview_status() ~= nil end,
}

-- MR に対してローカルが古いと差分が別物になるが、起動時の notify は hit-enter を
-- 踏むため使えない (mrreview の #11 参照)。statusline に常時出して気づけるようにする。
-- lualine の color は関数が文字列を返すとハイライトグループへの link として扱う
-- (lualine/highlight.lua の component_format_highlight)。逆に nil を返すと mode 別
-- hl の解決が非 focus 扱いに落ちて非アクティブ色になるため、色を持つ間だけ出す
-- 独立コンポーネントにして、常に文字列を返すようにする。
local mrreview_drift_component = {
    function() return (mrreview_status() or {}).label or "" end,
    cond = function() return (mrreview_status() or {}).hl ~= nil end,
    color = function() return (mrreview_status() or {}).hl end,
}

return {
    "nvim-lualine/lualine.nvim",
    cond = not vim.g.vscode, -- statusline は vscode 側が表示
    dependencies = { "nvim-tree/nvim-web-devicons" },
    event = "VeryLazy",
    opts = {
        options = {
            theme = "iceberg",
            section_separators = "",
            component_separators = "|",
            globalstatus = true, -- ウィンドウ分割時もステータスラインは画面下に1本
        },
        sections = {
            -- path=3: 絶対パス (ホームディレクトリは ~ に短縮)
            lualine_c = {
                mrreview_component,
                mrreview_drift_component,
                { "filename", path = 3 },
            },
            -- タブページ表示: diffview (MR レビュー等) は別タブページで開くが、
            -- bufferline (buffers モード) ではタブの存在/現在位置が分からない
            -- (diff バッファは未リストで bufferline 全エントリが非選択色になる)。
            -- 2 タブ以上のときだけ右下に番号+名前を出す。gt / gT で行き来。
            lualine_y = {
                -- nvim 本体と子プロセス (LSP 等) の RSS。5 秒ごとに更新 (core/memusage.lua)。
                -- 内訳は :MemUsage
                function() return require("core.memusage").status() end,
                "progress",
                {
                    "tabs",
                    mode = 2, -- 番号 + 名前
                    cond = function() return #vim.api.nvim_list_tabpages() > 1 end,
                    fmt = function(name)
                        -- diffview のタブはパネルのバッファ名でなく "diff" と表示
                        return name:match("^Diffview") and "diff" or name
                    end,
                },
            },
        },
    },
}
