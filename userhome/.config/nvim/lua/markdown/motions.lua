-- Markdown の描画中、カーソル移動を画面の見た目に合わせる。
--
-- 背景: render-markdown の描画中は conceallevel=3 で、リンクの `[` `](URL)` (nvim 標準の
-- markdown_inline query が conceal する) や autolink の `<` `>` (render-markdown の extmark) は
-- 画面に出ない。しかし w / e / b / ge / h / l は実体の文字を数えて動くので、
-- `[hoge](fuga/piyo.html)` の上で w は 9 回止まり、そのうち見えるのは `hoge` の 1 回だけになる
-- (2026-11-07 に実測)。隠れた文字の上にいる間、端末のカーソルは直後の見える文字の位置に
-- 留まって見える。
--
-- ここでやること:
--   1. normal / visual の w / e / b / ge / h / l を、着地点が隠れた文字なら同じ動作を繰り返す
--      形にする (markdown バッファ限定)。隠れているかは treesitter の conceal と extmark の
--      conceal の両方で判定する。operator-pending は素のまま (dw / cw の範囲を変えない)
--   2. 行の中の文字が「折り返しが無いとしたら本文の左端から何桁目に見えるか」を求める関数と
--      その逆関数を公開する (markdown/table_rows.lua が置換行の j / k に使う)。
--      inline virtual text (リンクのアイコン、テーブルの余白) の幅を足し、conceal の幅を引く。
--      screenpos() はその桁に置かれた inline virtual text を数えず、wincol() はカーソル位置
--      しか取れないので自前で数える
--
-- 有効になる条件は conceallevel >= 2 かつ concealcursor に今のモードが含まれること。
-- render-markdown は描画中だけこの組み合わせにし (anti_conceal を切った preset が
-- concealcursor を nvic にする)、insert や :RenderMarkdown toggle 後は素の値へ戻すので、
-- 描画していない間は素の動作になる。
local M = {}

local function width_of(text)
    return vim.fn.strdisplaywidth(text)
end

---extmark の conceal の範囲 (同じ行の中だけ)
---@class dotfiles.md.motions.Conceal
---@field start_col integer
---@field end_col integer 排他的
---@field text string 置換文字 ("" なら完全に隠れる)

---行の extmark を読んで、inline virtual text の位置と conceal の範囲を集める
---@param buf integer
---@param row integer 0-based
---@return { col: integer, width: integer }[] inlines
---@return dotfiles.md.motions.Conceal[] conceals
local function extmarks(buf, row)
    local inlines, conceals = {}, {}
    local marks = vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, { details = true, overlap = true })
    for _, mark in ipairs(marks) do
        local start_row, start_col, details = mark[2], mark[3], mark[4]
        if details.virt_text_pos == "inline" and start_row == row and details.virt_text then
            local width = 0
            for _, chunk in ipairs(details.virt_text) do
                width = width + width_of(chunk[1])
            end
            inlines[#inlines + 1] = { col = start_col, width = width }
        end
        local end_row = details.end_row or start_row
        if details.conceal and not details.conceal_lines and end_row == row and start_row == row then
            local end_col = details.end_col or start_col
            if end_col > start_col then
                conceals[#conceals + 1] = { start_col = start_col, end_col = end_col, text = details.conceal }
            end
        end
    end
    return inlines, conceals
end

---treesitter の highlighter が (row, col) の文字を conceal しているか。
---置換文字付き (conceal "<" 等) の conceal は、その文字が見えるものとして扱う
---@return boolean
local function ts_concealed(buf, row, col)
    local ok, captures = pcall(vim.treesitter.get_captures_at_pos, buf, row, col)
    if not ok then
        return false
    end
    for _, capture in ipairs(captures) do
        local metadata = capture.metadata or {}
        local own = capture.id and metadata[capture.id] or nil
        local text = metadata.conceal
        if type(own) == "table" and own.conceal ~= nil then
            text = own.conceal
        end
        if text == "" then
            return true
        end
    end
    return false
end

---(row, col) の文字が画面に出ないか
---@param buf integer
---@param row integer 0-based
---@param col integer 0-based byte
---@param conceals? dotfiles.md.motions.Conceal[] extmarks() の結果 (省略時はその場で読む)
---@return boolean
function M.hidden(buf, row, col, conceals)
    if not conceals then
        conceals = select(2, extmarks(buf, row))
    end
    for _, range in ipairs(conceals) do
        if col >= range.start_col and col < range.end_col then
            -- 置換文字付きなら先頭の 1 文字はその置換文字として見える
            if range.text == "" or col > range.start_col then
                return true
            end
        end
    end
    return ts_concealed(buf, row, col)
end

---行の見える文字を、本文の左端からの表示桁付きで並べる (折り返しは無いものとする)
---@param buf integer
---@param row integer 0-based
---@return { col: integer, x: integer, width: integer }[]
local function walk(buf, row)
    local text = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
    local inlines, conceals = extmarks(buf, row)
    table.sort(inlines, function(a, b)
        return a.col < b.col
    end)
    local result, x, next_inline = {}, 0, 1
    -- 基底文字 + 結合文字を 1 単位にする (table_rows.lua の overlay と同じ割り方)
    local col = 0
    for _, ch in ipairs(vim.fn.split(text, "\\zs")) do
        while next_inline <= #inlines and inlines[next_inline].col <= col do
            x = x + inlines[next_inline].width
            next_inline = next_inline + 1
        end
        if not M.hidden(buf, row, col, conceals) then
            local width = width_of(ch)
            for _, range in ipairs(conceals) do
                if col == range.start_col and range.text ~= "" then
                    width = width_of(range.text)
                end
            end
            result[#result + 1] = { col = col, x = x, width = width }
            x = x + width
        end
        col = col + #ch
    end
    return result
end

---(row, col) の文字が本文の左端から何桁目に見えるか。隠れた文字なら、その次に見える文字の桁
---@param buf integer
---@param row integer 0-based
---@param col integer 0-based byte
---@return integer
function M.display_col(buf, row, col)
    local last = 0
    for _, item in ipairs(walk(buf, row)) do
        if item.col >= col then
            return item.x
        end
        last = item.x + item.width
    end
    return last
end

---本文の左端から want 桁目に見える文字の byte col。want がどの文字にも当たらなければ、
---その手前で最後に見える文字 (行頭より前なら最初に見える文字)
---@param buf integer
---@param row integer 0-based
---@param want integer
---@return integer
function M.byte_col_at(buf, row, want)
    local found = 0
    for _, item in ipairs(walk(buf, row)) do
        if item.x > want then
            break
        end
        found = item.col
    end
    return found
end

---今のモードで conceal が効いているか (conceallevel >= 2 かつ concealcursor に今のモード)
local function concealing(win)
    if vim.api.nvim_get_option_value("conceallevel", { win = win }) < 2 then
        return false
    end
    local mode = vim.api.nvim_get_mode().mode:sub(1, 1)
    if mode == "V" or mode == "\22" then
        mode = "v"
    end
    local concealcursor = vim.api.nvim_get_option_value("concealcursor", { win = win })
    return concealcursor:find(mode, 1, true) ~= nil
end

-- 1 回の動作で辿る隠れた文字の上限。URL の長さを十分に超える値で、万一の無限ループを止める
local MAX_STEPS = 400

---key の動作を、隠れた文字に着地しなくなるまで繰り返す
---@param key string
local function motion(key)
    return function()
        local win = vim.api.nvim_get_current_win()
        local buf = vim.api.nvim_win_get_buf(win)
        local count = vim.v.count1
        if not concealing(win) then
            vim.cmd.normal({ count .. key, bang = true })
            return
        end
        for _ = 1, count do
            vim.cmd.normal({ key, bang = true })
            for _ = 1, MAX_STEPS do
                local cursor = vim.api.nvim_win_get_cursor(win)
                if not M.hidden(buf, cursor[1] - 1, cursor[2]) then
                    break
                end
                vim.cmd.normal({ key, bang = true })
                local after = vim.api.nvim_win_get_cursor(win)
                if after[1] == cursor[1] and after[2] == cursor[2] then
                    break -- バッファの端
                end
            end
        end
    end
end

local KEYS = { "w", "e", "b", "ge", "h", "l" }

---@param buf integer
local function map(buf)
    if vim.b[buf].dotfiles_md_motions then
        return
    end
    vim.b[buf].dotfiles_md_motions = true
    for _, key in ipairs(KEYS) do
        vim.keymap.set({ "n", "x" }, key, motion(key), {
            buffer = buf,
            desc = "Markdown: 隠れた文字を飛ばして移動",
        })
    end
end

function M.setup()
    local group = vim.api.nvim_create_augroup("dotfiles-md-motions", { clear = true })
    vim.api.nvim_create_autocmd("FileType", {
        group = group,
        pattern = "markdown",
        callback = function(args)
            map(args.buf)
        end,
    })
    -- render-markdown は ft=markdown で遅延読込されるので、setup が走った時点のバッファにも張る
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "markdown" then
            map(buf)
        end
    end
end

return M
