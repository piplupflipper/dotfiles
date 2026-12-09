-- blink.cmp 用の DAP 補完ソース (dap-repl 専用)。plugins/blink.lua が
-- sources.per_filetype["dap-repl"] の provider "dap" として登録する。
--
-- 背景: blink.cmp は dap-repl (buftype=prompt) を特別扱いで有効にするが、
-- 標準ソース (lsp/buffer/...) はアダプタの completions リクエストを知らないため、
-- 見えているバッファの単語しか出ない = ソース上に無い属性名や REPL 内の名前が
-- 補完できない。nvim-dap 組み込みの omnifunc (<C-x><C-o>) は vim.fn.complete()
-- による native pum で blink と二重 UI になるため、blink のソースとして
-- session:request("completions") を直接叩く (rcarriga/cmp-dap と同じ方式)。
--
-- アダプタが completions 非対応 or セッション無しのときは enabled() = false になり、
-- blink.lua 側の fallbacks で buffer ソースへ落ちる。

---@type table<string, lsp.CompletionItemKind>
local kind_of -- DAP CompletionItemType (string) → LSP kind (number)

local function build_kind_map()
    local kinds = require("blink.cmp.types").CompletionItemKind
    return {
        method = kinds.Method,
        ["function"] = kinds.Function,
        constructor = kinds.Constructor,
        field = kinds.Field,
        variable = kinds.Variable,
        class = kinds.Class,
        interface = kinds.Interface,
        module = kinds.Module,
        property = kinds.Property,
        unit = kinds.Unit,
        value = kinds.Value,
        enum = kinds.Enum,
        keyword = kinds.Keyword,
        snippet = kinds.Snippet,
        text = kinds.Text,
        color = kinds.Color,
        file = kinds.File,
        reference = kinds.Reference,
        customcolor = kinds.Color,
    }
end

local PROMPT = "dap> "

local function get_session()
    local ok, dap = pcall(require, "dap")
    return ok and dap.session() or nil
end

---@class blink.cmp.Source
local Source = {}

function Source.new()
    kind_of = kind_of or build_kind_map()
    return setmetatable({}, { __index = Source })
end

function Source:enabled()
    local session = get_session()
    return session ~= nil and (session.capabilities or {}).supportsCompletionsRequest == true
end

function Source:get_trigger_characters()
    local session = get_session()
    local triggers = vim.deepcopy((session and session.capabilities or {}).completionTriggerCharacters or {})
    -- nvim-dap の REPL コマンド (.exit 等) は "." 始まりなので必ず含める
    if not vim.tbl_contains(triggers, ".") then
        table.insert(triggers, ".")
    end
    return triggers
end

---@param ctx blink.cmp.Context
function Source:get_completions(ctx, callback)
    local session = get_session()
    local function empty()
        callback({ is_incomplete_forward = false, is_incomplete_backward = false, items = {} })
    end
    if not session then
        return empty()
    end

    -- カーソルまでの入力 (プロンプト "dap> " は除く)
    local line = ctx.line
    local offset = vim.startswith(line, PROMPT) and #PROMPT or 0
    local typed = line:sub(offset + 1, ctx.cursor[2])

    local items = {}

    -- "." 始まりは nvim-dap の REPL コマンド候補も混ぜる。insertText から先頭の
    -- "." を外すのは、blink のキーワード置換範囲に "." が含まれず、そのまま挿入
    -- すると "..exit" になるため (タイプ済みの "." は残して残りだけ入れる)
    if vim.startswith(typed, ".") then
        local repl = require("dap.repl")
        local seen = {}
        local function add_command(cmd)
            if not seen[cmd] and vim.startswith(cmd, typed) then
                seen[cmd] = true
                table.insert(items, {
                    label = cmd,
                    insertText = cmd:sub(2),
                    kind = require("blink.cmp.types").CompletionItemKind.Keyword,
                })
            end
        end
        for key, values in pairs(repl.commands) do
            if key ~= "custom_commands" then
                for _, cmd in pairs(values) do
                    if type(cmd) == "string" then
                        add_command(cmd)
                    end
                end
            end
        end
        for cmd in pairs(repl.commands.custom_commands or {}) do
            add_command(cmd)
        end
    end

    session:request("completions", {
        frameId = (session.current_frame or {}).id,
        text = typed,
        column = #typed + 1,
    }, function(err, response)
        if err or not response then
            return empty()
        end
        for _, target in ipairs(response.targets or {}) do
            table.insert(items, {
                label = target.label,
                insertText = target.text or target.label,
                kind = target.type and kind_of[target.type] or kind_of.text,
                sortText = target.sortText,
            })
        end
        callback({ is_incomplete_forward = false, is_incomplete_backward = false, items = items })
    end)
end

return Source
