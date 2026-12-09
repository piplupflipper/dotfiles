-- Markdown の折り返し位置を、文節 (和文) / 単語 (欧文) の切れ目へ寄せる。
--
-- nvim の wrap は文字単位でしか折り返せない。'linebreak' は 'breakat' が ASCII 限定で、和文は
-- 空白まで全部が 1 語になり、行の大半を空けて折り返してしまう。
-- そこで、折り返したい位置の直前に「その表示行の残りセル数ぶんの空白」を inline virtual text で
-- 挟み、nvim 本体の wrap にそこで折り返させる。本文は書き換えない。
--
-- * 文節の切れ目は BudouX (delphinus/budoux.lua)。未導入なら欧文の単語と禁則だけで動く。
-- * 対象は描画中 (render-markdown が描いている間) の地の文。コードブロックとテーブル行
--   (引用や箇条書きの中にあるものも含む) は除く。
--   テーブルのセル内は markdown/table_rows.lua が同じ break_points で折り返す。
-- * 詰め物の幅はウィンドウ幅に依存する。同じバッファを幅の違う 2 窓で開くと、最後に描画した
--   窓の幅に合う (extmark はバッファに付くため)。
-- * conceal で隠れた文字 (リンクの URL 等) も nvim は折り返しの幅に数える。ここでも同じく
--   数えているので計算は合うが、見た目の行の長さは不揃いになる。
--
-- 呼び出し元は markdown/table_rows.lua (render-markdown の描画のたびに refresh、素の表示へ
-- 戻るときに clear)。
local M = {}

local ns = vim.api.nvim_create_namespace("dotfiles-md-softwrap")

-- 行頭に置かない文字 / 行末に置かない文字 (禁則)
local NO_BREAK_BEFORE = "、。，．,.!?！？）)」』】］〕〉》:;：；・ーっゃゅょぁぃぅぇぉッャュョァィゥェォ々…‥"
local NO_BREAK_AFTER = "（(「『【［〔〈《"

---@class dotfiles.md.softwrap.State
---@field tick integer
---@field width integer
---@field fenced table<integer, true> コードブロック内の行 (0-based)
---@field lines table<integer, string> 計算済みの行 (0-based) -> その時点の inline virtual text の署名

local states = {} ---@type table<integer, dotfiles.md.softwrap.State>

local parser ---@type table|false|nil  false = budoux.lua が無い
local function budoux()
    if parser == nil then
        local ok, mod = pcall(require, "budoux")
        parser = ok and mod.load_default_japanese_parser() or false
    end
    return parser
end

local function is_space(text)
    return text == " " or text == "\t"
end

local function is_ascii_word(text)
    return #text == 1 and not is_space(text)
end

---折り返してよい位置を求める。
---@param list { text: string }[] 1 文字ずつの列
---@return table<integer, true> allowed その index の文字の直前で折り返してよい
function M.break_points(list)
    local allowed = {}
    local segmenter = budoux()
    if segmenter then
        local by_col, col, parts = {}, 0, {}
        for i, ch in ipairs(list) do
            by_col[col] = i
            col = col + #ch.text
            parts[i] = ch.text
        end
        local offset = 0
        for _, chunk in ipairs(segmenter:parse(table.concat(parts))) do
            if offset > 0 and by_col[offset] then
                allowed[by_col[offset]] = true
            end
            offset = offset + #chunk
        end
    end
    for i = 2, #list do
        local prev, cur = list[i - 1].text, list[i].text
        if is_space(prev) and not is_space(cur) then
            allowed[i] = true -- 空白の直後
        elseif not is_space(prev) and not is_space(cur) and is_ascii_word(prev) ~= is_ascii_word(cur) then
            allowed[i] = true -- 和文と欧文の境目
        end
    end
    for i = 2, #list do
        local prev, cur = list[i - 1].text, list[i].text
        if
            (is_ascii_word(prev) and is_ascii_word(cur)) -- 欧文の単語の途中
            or is_space(cur) -- 行頭に空白を送らない
            or NO_BREAK_BEFORE:find(cur, 1, true)
            or NO_BREAK_AFTER:find(prev, 1, true)
        then
            allowed[i] = nil
        end
    end
    return allowed
end

---テーブル行か。引用や箇条書きの中のテーブル (`> | a |`, `- | a |`) も詰め物の対象から外す。
---セル内の折り返しは markdown/table_rows.lua が別に行うため、ここで触ると二重になる。
---@param text string
local function is_table_row(text)
    local rest = text:gsub("^%s*", "")
    while true do
        local inner = rest:match("^>%s*(.*)$")
            or rest:match("^[-*+]%s+(.*)$")
            or rest:match("^%d+[.)]%s+(.*)$")
        if not inner then
            break
        end
        rest = inner
    end
    return rest:sub(1, 1) == "|"
end

---@param text string
---@return { col: integer, text: string }[]
local function chars(text)
    local list = {}
    for _, start in ipairs(vim.str_utf_pos(text)) do
        list[#list + 1] = { col = start - 1, text = text:sub(start, start + vim.str_utf_end(text, start)) }
    end
    return list
end

---他の namespace (render-markdown のアイコン等) が置いた inline virtual text の幅を byte col ごとに集める
---@return table<integer, integer> widths, string signature
local function inline_widths(buf, row)
    local widths, parts = {}, {}
    local marks = vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, { details = true })
    for _, mark in ipairs(marks) do
        local details = mark[4]
        if details.ns_id ~= ns and details.virt_text_pos == "inline" and details.virt_text then
            local width = 0
            for _, chunk in ipairs(details.virt_text) do
                width = width + vim.fn.strdisplaywidth(chunk[1])
            end
            widths[mark[3]] = (widths[mark[3]] or 0) + width
            parts[#parts + 1] = mark[3] .. ":" .. width
        end
    end
    return widths, table.concat(parts, ",")
end

---1 行ぶんの詰め物を置く
---@param first integer 1 表示行目に入るセル数
---@param cont integer 2 表示行目以降に入るセル数 (breakindent / showbreak を引いた値)
local function layout(buf, row, text, inline, first, cont)
    local list = chars(text)
    local allowed = M.break_points(list)
    local function cells(n, col)
        return (inline[list[n].col] or 0) + vim.fn.strdisplaywidth(list[n].text, col)
    end
    local cap, col = first, 0
    local i = 1
    while i <= #list do
        -- i から始まる、途中で折り返せない塊 [i, j)
        local j = i + 1
        while j <= #list and not allowed[j] do
            j = j + 1
        end
        local unit = 0
        for n = i, j - 1 do
            unit = unit + cells(n, col)
        end
        -- 塊が今の表示行に入りきらず、次の表示行になら収まる -> 手前に詰め物を置いて送る。
        -- 次の表示行にも収まらない長さなら、詰めずに nvim の文字単位の折り返しに任せる。
        if col > 0 and col + unit > cap and unit <= cont then
            -- +1 は refresh が空けている右端 1 桁ぶん
            vim.api.nvim_buf_set_extmark(buf, ns, row, list[i].col, {
                virt_text = { { (" "):rep(cap - col + 1), "Normal" } },
                virt_text_pos = "inline",
                right_gravity = false,
            })
            cap, col = cont, 0
        end
        for n = i, j - 1 do
            local width = cells(n, col)
            if col + width > cap then
                cap, col = cont, 0
            end
            col = col + width
        end
        i = j
    end
end

---@param buf integer
function M.clear(buf)
    if states[buf] then
        states[buf] = nil
        vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    end
end

---描画のたびに呼ぶ。画面に見えている範囲 (前後 1 画面ぶんの余裕つき) だけ計算する。
---@param buf integer
---@param win integer
function M.refresh(buf, win)
    if not vim.wo[win].wrap then
        M.clear(buf)
        return
    end
    local info = vim.fn.getwininfo(win)[1]
    -- 右端 1 桁は空ける。nvim-scrollview のバーが右端の桁に重なり、行末ちょうどに来た全角文字は
    -- 右半分を上書きされて文字ごと消えるため。
    local width = info.width - info.textoff - 1
    local tick = vim.api.nvim_buf_get_changedtick(buf)
    local state = states[buf]
    if not state or state.tick ~= tick or state.width ~= width then
        M.clear(buf)
        state = { tick = tick, width = width, fenced = {}, lines = {} }
        states[buf] = state
        local fenced = false
        for row, text in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
            local fence = text:match("^%s*```") or text:match("^%s*~~~")
            if fence then
                fenced = not fenced
            end
            if fence or fenced then
                state.fenced[row - 1] = true
            end
        end
    end

    local showbreak = vim.fn.strdisplaywidth(vim.wo[win].showbreak)
    local top = math.max(info.topline - 1 - info.height, 0)
    local bottom = math.min(info.botline + info.height, vim.api.nvim_buf_line_count(buf))
    for offset, text in ipairs(vim.api.nvim_buf_get_lines(buf, top, bottom, false)) do
        local row = top + offset - 1
        if not state.fenced[row] and not is_table_row(text) and vim.fn.strdisplaywidth(text) > width then
            -- render-markdown は見えている範囲しか描かないので、後から描かれた行はアイコン等の
            -- inline virtual text が増える。署名が変わった行だけ計算し直す。
            local inline, signature = inline_widths(buf, row)
            if state.lines[row] ~= signature then
                vim.api.nvim_buf_clear_namespace(buf, ns, row, row + 1)
                state.lines[row] = signature
                local indent = vim.wo[win].breakindent and vim.fn.strdisplaywidth(text:match("^%s*")) or 0
                local cont = width - indent - showbreak
                if cont >= 20 then
                    layout(buf, row, text, inline, width, cont)
                end
            end
        end
    end
end

vim.api.nvim_create_autocmd("BufWipeout", {
    group = vim.api.nvim_create_augroup("dotfiles-md-softwrap", { clear = true }),
    callback = function(args)
        states[args.buf] = nil
    end,
})

return M
