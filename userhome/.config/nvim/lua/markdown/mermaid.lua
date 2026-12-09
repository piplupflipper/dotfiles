-- Markdown の mermaid ブロックを Unicode 罫線のテキストで描画する。
--
-- 端末へ画像を出す経路 (kitty graphics / Sixel) は Windows Terminal → WSL → SSH → tmux の
-- 経路で安定しないため採らず、mermaid ソースを外部コマンド ma (Sixeight/ma、mise の cargo
-- backend で導入) に渡してテキストへ変換し、render-markdown の custom handler として
-- 仮想行 (virt_lines) で描く。
--
-- * ソース行 (開始フェンス〜終了フェンス) は conceal_lines で隠し、図を仮想行として置く。
--   隠した行に付けた仮想行は描かれない (2026-10-05 に実測) ので、終了フェンスの次の行の上
--   (virt_lines_above) に付ける。ブロックがバッファ末尾なら開始フェンスの前の行の下に付ける。
--   insert mode では render-markdown の既定どおり素のソースに戻る。
-- * 変換結果はソース文字列と描画幅をキーにキャッシュする。ma 自体は数 ms だが、描画の
--   たび (スクロール・モード変更) に handler が呼ばれるため、同期呼び出しのままで済ませる。
-- * ma が無い・非対応の図種・変換失敗のときはソースをそのまま見せ、終了フェンス行の下に
--   1 行の警告を添える。
-- * 幅に収まらない (ma が "too wide" を返す) ときは段階的に退避する。
--   1. erDiagram なら属性の説明 ("...") を落として組み直す (末尾に省略した旨の注記を 1 行足す)
--   2. それでも収まらなければソース表示 + 警告行。全体は <leader>mp (M.preview) で、幅制限なしで
--      組んだ図を横スクロールできるフロートに出す
-- * 図全体の表示は <leader>mm (M.toggle) で ON/OFF する。状態は vim.g.dotfiles_mermaid_render。
-- * コマンドは vim.g.dotfiles_mermaid_cmd で差し替えられる (既定 "ma")。
--
-- 幅: ウィンドウのテキスト幅を ma の -w に渡す。ma は幅に収まらない flowchart を縦方向の
-- レイアウトに切り替える。それでも収まらない行は nvim 側で右端が切れる (仮想行は折り返さない)。

local M = {}

local CMD_DEFAULT = "ma"
local TIMEOUT_MS = 3000
local HL_DIAGRAM = "RenderMarkdownCode"
local HL_WARN = "DiagnosticWarn"
local HL_NOTE = "Comment"
local PREVIEW_KEY = "<leader>mp"

---@class dotfiles.mermaid.Result
---@field lines? string[]
---@field err? string

---@type table<string, dotfiles.mermaid.Result>
local cache = {}

local function cmd()
    return vim.g.dotfiles_mermaid_cmd or CMD_DEFAULT
end

---@return boolean
function M.enabled()
    return vim.g.dotfiles_mermaid_render ~= false
end

---図の表示を ON/OFF し、現在バッファを描き直す
function M.toggle()
    vim.g.dotfiles_mermaid_render = not M.enabled()
    local ok, api = pcall(require, "render-markdown.api")
    if ok then
        api.render({ buf = vim.api.nvim_get_current_buf(), event = "MermaidToggle" })
    end
    vim.notify(("mermaid 図の描画: %s"):format(M.enabled() and "ON" or "OFF"), vim.log.levels.INFO)
end

---@param buf integer
---@return integer
local function text_width(buf)
    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        return vim.o.columns
    end
    local info = vim.fn.getwininfo(win)[1]
    local textoff = info and info.textoff or 0
    return math.max(20, vim.api.nvim_win_get_width(win) - textoff - 1)
end

---@param src string
---@param width integer 0 なら幅制限なし
---@return dotfiles.mermaid.Result
local function render(src, width)
    local key = width .. "\0" .. src
    local hit = cache[key]
    if hit then
        return hit
    end
    local exe = cmd()
    local result ---@type dotfiles.mermaid.Result
    if vim.fn.executable(exe) ~= 1 then
        result = { err = ("%s が見つからない (mise install で導入)"):format(exe) }
    else
        local argv = { exe }
        if width > 0 then
            vim.list_extend(argv, { "-w", tostring(width) })
        end
        local ok, proc = pcall(function()
            return vim.system(argv, { stdin = src, text = true, timeout = TIMEOUT_MS }):wait()
        end)
        if not ok then
            result = { err = tostring(proc) }
        elseif proc.code ~= 0 then
            local msg = (vim.split(proc.stderr or "", "\n")[1] or ""):gsub("^ERROR:%s*", "")
            result = { err = msg ~= "" and msg or ("exit %d"):format(proc.code) }
        else
            local lines = vim.split(proc.stdout or "", "\n")
            while #lines > 0 and lines[#lines] == "" do
                table.remove(lines)
            end
            result = #lines > 0 and { lines = lines } or { err = "出力が空" }
        end
    end
    cache[key] = result
    return result
end

---@param err string?
---@return boolean
local function too_wide(err)
    return err ~= nil and err:find("too wide", 1, true) ~= nil
end

---erDiagram の属性行から説明 ("...") を落とす。エンティティの { } の中だけを対象にし、
---関係行のラベル (`A ||--o{ B : "..."`) は触らない。変更が無ければ nil
---@param src string
---@return string?
local function strip_er_comments(src)
    if not src:find("^%s*erDiagram") then
        return nil
    end
    local out, in_block, changed = {}, false, false
    for _, line in ipairs(vim.split(src, "\n", { plain = true })) do
        if in_block then
            if line:find("^%s*}") then
                in_block = false
            else
                local stripped, n = line:gsub('%s+"[^"]*"%s*$', "")
                if n > 0 then
                    changed = true
                    line = stripped
                end
            end
        elseif line:find("{%s*$") then
            in_block = true
        end
        out[#out + 1] = line
    end
    return changed and table.concat(out, "\n") or nil
end

---幅に合わせて組む。収まらなければ情報を落として組み直し、落とした旨を note に返す
---@param src string
---@param width integer
---@return dotfiles.mermaid.Result result, string? note
local function render_fit(src, width)
    local result = render(src, width)
    if not too_wide(result.err) then
        return result, nil
    end
    local slim = strip_er_comments(src)
    if slim then
        local retry = render(slim, width)
        if retry.lines then
            return retry, ("属性の説明を省略 (全体は %s)"):format(PREVIEW_KEY)
        end
    end
    return { err = ("%s (全体は %s で横スクロール表示)"):format(result.err, PREVIEW_KEY) }, nil
end

---図の行を仮想行へ。行末を最長行まで空白で埋め、背景色が長方形に見えるようにする
---@param lines string[]
---@param note string? 図の下に添える注記 (省略した情報など)
---@return render.md.mark.Line[]
local function to_virt_lines(lines, note)
    local width = 0
    for _, l in ipairs(lines) do
        width = math.max(width, vim.fn.strdisplaywidth(l))
    end
    local out = {}
    for _, l in ipairs(lines) do
        local pad = width - vim.fn.strdisplaywidth(l)
        out[#out + 1] = { { l .. (" "):rep(pad), HL_DIAGRAM } }
    end
    if note then
        out[#out + 1] = { { "  " .. note, HL_NOTE } }
    end
    return out
end

---fenced_code_block の構成要素を取り出す
---@param node TSNode
---@param buf integer
---@return TSNode? open, TSNode? close, string? lang, TSNode? content
local function block_parts(node, buf)
    local open, close, lang, content
    for child in node:iter_children() do
        local t = child:type()
        if t == "fenced_code_block_delimiter" then
            if open then
                close = child
            else
                open = child
            end
        elseif t == "info_string" then
            for c in child:iter_children() do
                if c:type() == "language" then
                    lang = vim.treesitter.get_node_text(c, buf)
                end
            end
        elseif t == "code_fence_content" then
            content = child
        end
    end
    return open, close, lang, content
end

---仮想行を付ける行。隠す行 (open_row..close_row) の外側で、ブロックに隣接する行を選ぶ。
---バッファ全体が 1 つの mermaid ブロックなら付ける先が無く nil (ソース表示のまま)。
---@param buf integer
---@param open_row integer
---@param close_row integer
---@return { row: integer, above: boolean }?
local function anchor_row(buf, open_row, close_row)
    if close_row + 1 < vim.api.nvim_buf_line_count(buf) then
        return { row = close_row + 1, above = true }
    elseif open_row > 0 then
        return { row = open_row - 1, above = false }
    end
    return nil
end

local query ---@type vim.treesitter.Query?

---render-markdown の custom handler 本体 (markdown 言語)
---@param ctx render.md.handler.Context
---@return render.md.Mark[]
function M.parse(ctx)
    local marks = {} ---@type render.md.Mark[]
    if not M.enabled() then
        return marks
    end
    query = query or vim.treesitter.query.parse("markdown", "(fenced_code_block) @block")
    local buf = ctx.buf
    local width = text_width(buf)
    for _, node in query:iter_captures(ctx.root, buf) do
        local open, close, lang, content = block_parts(node, buf)
        if open and close and lang == "mermaid" and content then
            local src = vim.treesitter.get_node_text(content, buf)
            local open_row = open:range()
            local _, _, close_row, close_col = close:range()
            local result, note = render_fit(src, width)
            local anchor = anchor_row(buf, open_row, close_row)
            if result.lines and anchor then
                marks[#marks + 1] = {
                    conceal = true,
                    start_row = open_row,
                    start_col = 0,
                    opts = { end_row = close_row, end_col = close_col, conceal_lines = "" },
                }
                marks[#marks + 1] = {
                    conceal = true,
                    start_row = anchor.row,
                    start_col = 0,
                    opts = { virt_lines = to_virt_lines(result.lines, note), virt_lines_above = anchor.above },
                }
            elseif result.err and anchor then
                -- 終了フェンス行は組み込み handler が conceal_lines で隠すので、警告も anchor に付ける
                marks[#marks + 1] = {
                    conceal = true,
                    start_row = anchor.row,
                    start_col = 0,
                    opts = {
                        virt_lines = { { { ("  mermaid: %s"):format(result.err), HL_WARN } } },
                        virt_lines_above = anchor.above,
                    },
                }
            end
        end
    end
    return marks
end

---カーソルに最も近い mermaid ブロックのソースを返す。カーソルを含む / 上にあるブロックを
---優先し (図の上ではソース行が隠れていてカーソルが見えないため)、無ければ下で最も近いもの
---@param buf integer
---@param row integer 0-indexed
---@return string? src
local function nearest_block(buf, row)
    query = query or vim.treesitter.query.parse("markdown", "(fenced_code_block) @block")
    local parser = vim.treesitter.get_parser(buf, "markdown")
    if not parser then
        return nil
    end
    local tree = parser:parse()[1]
    local above, above_row, below, below_row ---@type TSNode?, integer?, TSNode?, integer?
    for _, node in query:iter_captures(tree:root(), buf) do
        local open, close, lang, content = block_parts(node, buf)
        if open and close and lang == "mermaid" and content then
            local open_row = open:range()
            if open_row <= row then
                if above_row == nil or open_row > above_row then
                    above, above_row = content, open_row
                end
            elseif below_row == nil or open_row < below_row then
                below, below_row = content, open_row
            end
        end
    end
    local best = above or below
    return best and vim.treesitter.get_node_text(best, buf) or nil
end

---カーソルに最も近い mermaid ブロックを、幅制限なしで組んで横スクロールできるフロートに出す。
---q / <Esc> で閉じる
function M.preview()
    local buf = vim.api.nvim_get_current_buf()
    local row = vim.api.nvim_win_get_cursor(0)[1] - 1
    local src = nearest_block(buf, row)
    if not src then
        vim.notify("このバッファに mermaid ブロックがない", vim.log.levels.WARN)
        return
    end
    local result = render(src, 0)
    if not result.lines then
        vim.notify("mermaid: " .. (result.err or "変換失敗"), vim.log.levels.WARN)
        return
    end
    local width = 0
    for _, l in ipairs(result.lines) do
        width = math.max(width, vim.fn.strdisplaywidth(l))
    end
    local pbuf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(pbuf, 0, -1, false, result.lines)
    vim.bo[pbuf].modifiable = false
    vim.bo[pbuf].bufhidden = "wipe"
    vim.b[pbuf].dotfiles_plain_text = true
    local max_w, max_h = vim.o.columns - 4, vim.o.lines - 4
    local win = vim.api.nvim_open_win(pbuf, true, {
        relative = "editor",
        width = math.min(width, max_w),
        height = math.min(#result.lines, max_h),
        row = 1,
        col = math.max(0, math.floor((vim.o.columns - math.min(width, max_w)) / 2)),
        style = "minimal",
        border = "rounded",
        title = (" mermaid %d×%d  zl/zh で横スクロール "):format(width, #result.lines),
        title_pos = "center",
    })
    -- sidescroll はグローバルオプションなので触らない (nvim の既定 1 で 1 桁ずつスクロールする)
    vim.wo[win].wrap = false
    vim.wo[win].sidescrolloff = 0
    vim.wo[win].winhighlight = "NormalFloat:Normal"
    for _, lhs in ipairs({ "q", "<Esc>" }) do
        vim.keymap.set("n", lhs, "<cmd>close<cr>", { buffer = pbuf, nowait = true })
    end
end

---@type render.md.Handler
M.handler = { extends = true, parse = M.parse }

return M
