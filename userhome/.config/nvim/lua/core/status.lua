-- :DotfilesStatus
-- LSP / formatter / DAP / Treesitter の導入状況と現在状態を一覧表示する。
-- 出力は中央 floating popup (共通枠)。q / <Esc> で閉じる。
--
-- 注意: セクション追加時はここに inline で書き足す方針 (registry 化はしない)。

local M = {}

-- LSP / formatter で共通の format
local function format_resolved(name, info)
    if info.found then
        local source_tag = info.source == "project" and "[proj]" or "[glbl]"
        return string.format("  ✅ %-26s %s %s", name, source_tag, info.path)
    end
    local hint = info.mise_hint or "?"
    if hint:sub(1, 1) == "(" then return string.format("  ✘ %-26s [miss] %s", name, hint) end
    return string.format("  ✘ %-26s [miss] mise use -g %s", name, hint)
end

local function section_lsp_servers(lines)
    local resolver = require("lsp.resolver")
    local specs = require("lsp.specs")
    table.insert(lines, "## LSP servers")
    local status = resolver.status(specs.servers)
    local names = vim.tbl_keys(status)
    table.sort(names)
    for _, name in ipairs(names) do
        table.insert(lines, format_resolved(name, status[name]))
    end
    table.insert(lines, "")
end

local function section_formatters(lines)
    local resolver = require("lsp.resolver")
    local specs = require("lsp.specs")
    table.insert(lines, "## Formatters")
    local status = resolver.status(specs.formatters)
    local fnames = vim.tbl_keys(status)
    table.sort(fnames)
    for _, fname in ipairs(fnames) do
        table.insert(lines, format_resolved(fname, status[fname]))
    end
    table.insert(lines, "")
end

local function section_active_lsp(lines)
    table.insert(lines, "## Active LSP clients (current buffer)")
    local clients = vim.lsp.get_clients({ bufnr = vim.api.nvim_get_current_buf() })
    if #clients == 0 then
        table.insert(lines, "  (none)")
    else
        for _, client in ipairs(clients) do
            table.insert(lines, string.format("  • %s (id=%d)", client.name, client.id))
        end
    end
    table.insert(lines, "")
end

-- DAP セクション ------------------------------------------------------------
-- adapter バイナリ (debugpy-adapter / vscode-js-debug の dapDebugServer.js) の存在確認、
-- 登録済み configurations の一覧 (filetype 別)、active session の有無を表示。

local function format_dap_adapter(label, path, hint)
    if path and vim.fn.executable(path) == 1 or path and vim.fn.filereadable(path) == 1 then return string.format("  ✅ %-26s [glbl] %s", label, path) end
    return string.format("  ✘ %-26s [miss] %s", label, hint)
end

local function section_dap(lines)
    table.insert(lines, "## DAP adapters")
    -- Python: debugpy-adapter は PATH 上 (uv tool install で ~/.local/bin)
    local debugpy_path = vim.fn.exepath("debugpy-adapter")
    table.insert(lines, format_dap_adapter("debugpy-adapter (python)", debugpy_path ~= "" and debugpy_path or nil, "uv tool install debugpy"))
    -- JS/TS: vscode-js-debug は GitHub release tarball から ~/.local/share に展開
    local js_entry = vim.fn.expand("~/.local/share/vscode-js-debug/js-debug/src/dapDebugServer.js")
    table.insert(
        lines,
        format_dap_adapter(
            "vscode-js-debug (js/ts)",
            vim.fn.filereadable(js_entry) == 1 and js_entry or nil,
            "bash scripts/dotfiles.sh setup の install_vscode_js_debug"
        )
    )
    table.insert(lines, "")

    -- require("dap") は lazy.nvim の module loader 経由でDAP一式をロードしてしまう。
    -- 既にロード済みのモジュールだけを参照し、状態表示自体はロード契機にしない。
    local dap = package.loaded.dap
    local ok = dap ~= nil
    table.insert(lines, "## DAP configurations")
    if not ok then
        table.insert(lines, "  (nvim-dap 未ロード — DAP キー操作後に再実行)")
    else
        local fts = vim.tbl_keys(dap.configurations or {})
        table.sort(fts)
        if #fts == 0 then
            table.insert(lines, "  (none)")
        else
            for _, ft in ipairs(fts) do
                table.insert(lines, string.format("  • %-12s %d 個", ft, #dap.configurations[ft]))
            end
        end
    end
    table.insert(lines, "")

    table.insert(lines, "## DAP session")
    if not ok then
        table.insert(lines, "  (nvim-dap 未ロード)")
    else
        local session = dap.session()
        if session then
            table.insert(lines, string.format("  • running (adapter: %s)", session.config and session.config.type or "?"))
        else
            table.insert(lines, "  (no active session)")
        end
    end
    table.insert(lines, "")
end

-- Treesitter セクション -----------------------------------------------------
-- tree-sitter CLI (パーサビルド用) の有無と、インストール済みパーサ一覧を表示。

local function section_treesitter(lines)
    table.insert(lines, "## Treesitter")
    local cli = vim.fn.exepath("tree-sitter")
    if cli ~= "" then
        table.insert(lines, string.format("  ✅ %-26s [glbl] %s", "tree-sitter (CLI)", cli))
    else
        table.insert(lines, string.format("  ✘ %-26s [miss] mise use -g tree-sitter", "tree-sitter (CLI)"))
    end

    local ok, nts = pcall(require, "nvim-treesitter")
    if not ok then
        table.insert(lines, "  (nvim-treesitter 未ロード)")
        table.insert(lines, "")
        return
    end
    local ok_inst, installed = pcall(nts.get_installed)
    installed = ok_inst and installed or {}
    table.sort(installed)
    table.insert(lines, string.format("  installed parsers (%d):", #installed))
    -- 4 列に整形
    local cols, col_w = 4, 14
    for i = 1, #installed, cols do
        local row = "    "
        for j = 0, cols - 1 do
            local name = installed[i + j]
            if name then row = row .. string.format("%-" .. col_w .. "s", name) end
        end
        table.insert(lines, row)
    end
    table.insert(lines, "")
end

local function build_lines()
    local lines = { "# Dotfiles Status", "" }
    section_lsp_servers(lines)
    section_formatters(lines)
    section_active_lsp(lines)
    section_dap(lines)
    section_treesitter(lines)
    table.insert(lines, "q / <Esc> で閉じる")
    return lines
end

function M.show()
    local lines = build_lines()

    local buf = vim.api.nvim_create_buf(false, true)
    -- 桁揃えした素のテキストなので render-markdown の描画対象から外す (core/help.lua と同様)
    vim.b[buf].dotfiles_plain_text = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.api.nvim_set_option_value("filetype", "markdown", { buf = buf })
    vim.api.nvim_set_option_value("modifiable", false, { buf = buf })
    vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })

    -- popup サイズ: エディタの 80% 程度、最大 100 列 × 30 行
    local ui = vim.api.nvim_list_uis()[1] or { width = 120, height = 40 }
    local width = math.min(100, math.floor(ui.width * 0.8))
    local height = math.min(math.max(#lines + 2, 10), math.floor(ui.height * 0.8))
    local row = math.floor((ui.height - height) / 2)
    local col = math.floor((ui.width - width) / 2)

    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        width = width,
        height = height,
        row = row,
        col = col,
        style = "minimal",
        border = vim.o.winborder,
        title = " Dotfiles Status ",
        title_pos = "center",
    })

    vim.api.nvim_set_option_value("winhighlight", "Normal:NormalFloat,FloatBorder:FloatBorder", { win = win })

    local function close()
        if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
    end
    vim.keymap.set("n", "q", close, { buffer = buf, silent = true, desc = "Close status" })
    vim.keymap.set("n", "<Esc>", close, { buffer = buf, silent = true, desc = "Close status" })
end

vim.api.nvim_create_user_command("DotfilesStatus", function() M.show() end, {
    desc = "Show LSP / formatter / DAP / Treesitter status",
})

return M
