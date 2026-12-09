-- git 統合: gitsigns.nvim ---------------------------------
-- gutter の差分記号 + 行単位 blame (current_line_blame で行末に仮想テキスト) +
-- hunk の preview/stage/reset。ファイル更新履歴は fzf-lua の git_bcommits に委譲。
return {
    "lewis6991/gitsigns.nvim",
    cond = not vim.g.vscode, -- git gutter/blame は vscode 側が表示
    event = { "BufReadPre", "BufNewFile" },
    -- Git キーヘルプ (<leader>l? の Git 版)。buffer-local (gitsigns on_attach) では
    -- なくグローバルに張る: gitsigns はアタッチしないバッファ (未追跡ファイル・
    -- dap-view 等の非ファイル) では on_attach が走らず、そこで押すと無反応に
    -- なるため。"Git:" desc のキーを buffer-local + グローバル (diffview) から
    -- 動的収集し、未アタッチのバッファではその旨を注記する。
    keys = {
        {
            "<leader>g?",
            function()
                local keyhelp = require("core.keyhelp")
                local lines = { "# Git キーヘルプ (このバッファ)", "", "## キーマップ (動的)" }
                local buf_rows = keyhelp.keymap_rows({ "Git:" }, { bufnr = 0 })
                vim.list_extend(lines, keyhelp.keymap_rows({ "Git:" }, { bufnr = 0, global = true }))
                if #buf_rows == 0 then
                    lines[#lines + 1] = "  (gitsigns 未アタッチ: git 未追跡か非ファイルのバッファ)"
                end
                vim.list_extend(lines, {
                    "",
                    "## 補足",
                    "  q / <Esc>      blame/preview ポップアップを閉じる (表示中のみ)",
                    "  ]c / [c        (diff mode 中) 標準の hunk 移動へ委譲",
                })
                -- 現在バッファの git 状態 (gitsigns が集計している値)
                local st = vim.b.gitsigns_status_dict
                if st then
                    lines[#lines + 1] = ""
                    lines[#lines + 1] = "## 状態"
                    lines[#lines + 1] = string.format(
                        "  %s +%d ~%d -%d",
                        st.head or "?", st.added or 0, st.changed or 0, st.removed or 0
                    )
                end
                lines[#lines + 1] = ""
                lines[#lines + 1] = "q / <Esc> で閉じる"
                keyhelp.open_float(lines, " Git help ")
            end,
            desc = "Git: キーヘルプ (float)",
        },
    },
    opts = {
        current_line_blame = true, -- 現在行の blame を行末に仮想テキスト表示 (GitLens 風)
        current_line_blame_opts = {
            delay         = 300,
            virt_text_pos = "eol",
        },
        -- blame_line / preview_hunk の float に枠を付ける (他 float と同じ全体設定)
        preview_config = {
            border   = vim.o.winborder,
            style    = "minimal",
            relative = "cursor",
            row      = 0,
            col      = 1,
        },
        on_attach = function(bufnr)
            local gs = require("gitsigns")
            local function map(lhs, rhs, desc)
                vim.keymap.set("n", lhs, rhs, { buffer = bufnr, desc = desc })
            end

            -- 開いている gitsigns ポップアップ (blame/preview) を全て閉じる
            local function close_popups()
                for _, w in ipairs(vim.api.nvim_list_wins()) do
                    if vim.w[w].gitsigns_preview ~= nil then
                        pcall(vim.api.nvim_win_close, w, true)
                    end
                end
            end
            -- gitsigns のポップアップは非フォーカスで開くため、元バッファ側に
            -- q / <Esc> を一時マップして明示的に閉じられるようにする。
            -- カーソル移動 (=ポップアップ自動クローズ) のタイミングで一時マップを解除する。
            local function dismissable(open)
                return function()
                    open()
                    local b = vim.api.nvim_get_current_buf()
                    local function teardown()
                        pcall(vim.keymap.del, "n", "q", { buffer = b })
                        pcall(vim.keymap.del, "n", "<Esc>", { buffer = b })
                    end
                    local function dismiss()
                        close_popups()
                        teardown()
                    end
                    vim.keymap.set("n", "q",     dismiss, { buffer = b, desc = "Close gitsigns popup" })
                    vim.keymap.set("n", "<Esc>", dismiss, { buffer = b, desc = "Close gitsigns popup" })
                    vim.api.nvim_create_autocmd("CursorMoved", { buffer = b, once = true, callback = teardown })
                end
            end

            -- hunk 移動 (diff mode 中は標準の ]c/[c に委譲)
            map("]h", function()
                if vim.wo.diff then vim.cmd.normal({ "]c", bang = true }) else gs.nav_hunk("next") end
            end, "Git: next hunk")
            map("[h", function()
                if vim.wo.diff then vim.cmd.normal({ "[c", bang = true }) else gs.nav_hunk("prev") end
            end, "Git: prev hunk")
            -- blame
            map("<leader>gb", dismissable(function() gs.blame_line({ full = true }) end), "Git: blame line (popup)")
            map("<leader>gB", gs.toggle_current_line_blame, "Git: toggle inline blame")
            -- hunk 操作
            map("<leader>gp", dismissable(gs.preview_hunk), "Git: preview hunk")
            map("<leader>gs", gs.stage_hunk,   "Git: stage hunk")
            map("<leader>gr", gs.reset_hunk,   "Git: reset hunk")
            map("<leader>gd", gs.diffthis,     "Git: diff this")
            -- ファイル更新履歴 (fzf-lua の buffer commits: diff preview 付きで辿る)
            map("<leader>gh", function() require("fzf-lua").git_bcommits() end, "Git: file history")
        end,
    },
}
