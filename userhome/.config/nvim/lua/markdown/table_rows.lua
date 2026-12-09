-- render-markdown.nvim の内部を差し替えて、セル折り返しされたテーブル行を常に描画したままにする。
--
-- 背景: pipe_table.wrap は、ウィンドウ幅に収まらないテーブル行を conceal_lines で隠し、セル単位で
-- 折り返した仮想行 (virt_lines) に置き換える (以下「置換行」)。プラグインはカーソルが置換行に
-- 乗ると、その行だけ素の表示へ戻す (core/ui.lua の Updater:hide。設定では切れない)。wrap 中は
-- 素の行が複数の表示行に広がり、テーブルが崩れて見える。
--
-- ここでやること:
--   1. カーソルが乗っても置換行を描画したままにする (Updater.hide)
--   2. 置換行は実体が隠れていて行番号もカーソルも検索ハイライトも出ないので、仮想行の上に
--      自前で描く (replacements.resolve)。カーソル位置は「セル内の何文字目か」を求めて反転
--      表示にし、無関係な位置に出る本物の端末カーソルは置換行の上にいる間だけ隠す
--   3. j / k を置換行が絡むときは画面の桁を保って動かす (core/keymaps.lua の gj / gk だと、隠れた
--      素の行の表示行を 1 つずつ進んでしまい、何度か押さないと抜けない。素の j / k だと手前の
--      セルの余白ぶん桁が横に飛ぶ)。同じセルに次の断片があればその断片へ動く
--   4. セル内の折り返しを文節 / 単語の切れ目へ寄せる (Parser.wrap)
--   5. 置換行へ来た直後はその行の最終行 (末尾なら下罫線も) まで、同じ行に留まる間は描いた
--      カーソルの断片が、画面に入るまでスクロールする (Updater.display)。見えていれば何もせず、
--      利用者の <C-e> / <C-y> を打ち消さない
--   6. 地の文の折り返し (markdown/softwrap.lua) を描画に合わせて更新する (Updater.display / clear)
--   7. 窓に出ていない間に幅が変わったバッファを、戻ってきたときに描き直す (BufWinEnter / WinEnter)
--
-- 既知の制限:
--   * 仮想行の合計が窓の高さに達するテーブルでは、カーソル行だけ素の表示に戻す。隠した行は
--     表示行を持たず、nvim は仮想行のかたまりの途中で止まれないため、描画を保つとカーソルの
--     行き先が画面外から動かせなくなる。素の行を 1 つ挟んでかたまりを割るしかない。
--   * テーブルは最後に描画した窓の幅で組まれる (extmark はバッファに付くため、窓ごとに別の
--     幅で描き分けられない)。同じバッファを複数の窓で開くと、幅の違う窓では罫線が折り返して
--     行がずれ、描いたカーソルも両方の窓に出る。別のバッファの窓にいる間に幅が変わった窓も
--     古い幅のまま。いずれもカレント窓へ入った時点で、その窓の幅で組み直す (責務 7)。
--   * 追従スクロールは描いたカーソルの断片を画面内に保つので、その断片が最下行に来ると
--     <C-y> はそこで止まる (実行のカーソルを画面外へ出せない nvim と同じ振る舞い)。
--   * 置換行には listchars の先頭空白記号が出ない。listchars は実体の行にしか効かない。
--   * 端末幅が列の最小幅を割ると、プラグインが折り返しを諦めて表示が崩れる。
--   * ヘッダ行と区切り行だけのテーブルには下罫線が出ない (プラグインの作り)。
--   * 全セルが空の本文行があると treesitter がそこで ERROR になり、以降のテーブルが素の表示
--     へ落ちる (markdown パーサの制約)。
--
-- 差し替えるのは非公開の実装なので、プラグイン更新で形が変わりうる。setup は必要な関数が
-- 1 つでも見つからなければ何もしない (プラグイン素の挙動に落ちる)。差し替え後に自前の処理が
-- 失敗したら、一度だけ通知して以後は素の処理へ素通しする。lazy-lock.json の
-- render-markdown.nvim を上げたら、幅広のテーブルを含む Markdown で動作を確かめること。
local M = {}

local softwrap = require("markdown.softwrap")

local function width_of(text)
    return vim.fn.strdisplaywidth(text)
end

local function is_space(text)
    return text == " " or text == "\t"
end

---@param line [string, any][]
local function line_width(line)
    local total = 0
    for _, chunk in ipairs(line) do
        total = total + width_of(chunk[1])
    end
    return total
end

local function with_hl(hl, extra)
    if hl == nil then
        return extra
    end
    local list = type(hl) == "table" and vim.list_slice(hl) or { hl }
    list[#list + 1] = extra
    return list
end

---line の表示桁 [from, from + len) に hl を重ねる
local function overlay(line, from, len, hl)
    local result, col = {}, 0
    for _, chunk in ipairs(line) do
        local text, base = chunk[1], chunk[2]
        local width = width_of(text)
        if col + width <= from or col >= from + len then
            result[#result + 1] = chunk
        else
            local run, run_hit = "", nil
            local function flush()
                if run ~= "" then
                    result[#result + 1] = { run, run_hit and with_hl(base, hl) or base }
                end
                run = ""
            end
            local at = col
            -- 基底文字 + 結合文字を 1 単位にする (プラグインの str.chars と同じ割り方)。
            -- コードポイント単位だと単独の結合文字が幅 1 に数えられ、桁が 1 つ進みすぎる
            for _, ch in ipairs(vim.fn.split(text, "\\zs")) do
                local hit = at >= from and at < from + len
                if hit ~= run_hit then
                    flush()
                    run_hit = hit
                end
                run = run .. ch
                at = at + width_of(ch)
            end
            flush()
        end
        col = col + width
    end
    return result
end

---連続する置換行は 1 つの仮想行のかたまり (以下「ブロック」) にまとめられ、「次に見える実行」
---(以下「錨」) の上へ virt_lines_above で吊るされる (lib/replacements.lua の resolve)。
---同じ手順を辿って、置換行ごとに「どのブロックの何行目から始まるか」を求める。
---@param buf integer
---@param marks table[] render.md.Mark の配列
---@return table<integer, { group: { anchor: integer, height: integer }, offset: integer }>
local function block_layout(buf, marks)
    local hidden, replace = {}, {}
    for _, mark in ipairs(marks) do
        if mark.opts.conceal_lines then
            local last = mark.opts.end_row or mark.start_row
            if last > mark.start_row and mark.opts.end_col == 0 then
                last = last - 1
            end
            for row = mark.start_row, last do
                hidden[row] = true
            end
        end
        if mark.replace then
            replace[#replace + 1] = mark
        end
    end
    table.sort(replace, function(a, b)
        return a.start_row < b.start_row
    end)
    local count = vim.api.nvim_buf_line_count(buf)
    local layout, groups = {}, {}
    for _, mark in ipairs(replace) do
        local anchor = mark.start_row + 1
        while anchor < count and hidden[anchor] do
            anchor = anchor + 1
        end
        local group = groups[anchor]
        if not group then
            group = { anchor = anchor, height = 0 }
            groups[anchor] = group
        end
        layout[mark.start_row] = { group = group, offset = group.height }
        group.height = group.height + #mark.replace
    end
    return layout
end

function M.setup()
    local ok_ui, ui = pcall(require, "render-markdown.core.ui")
    local ok_rep, replacements = pcall(require, "render-markdown.lib.replacements")
    local ok_tbl, Render = pcall(require, "render-markdown.render.markdown.table")
    local ok_par, Parser = pcall(require, "render-markdown.parser.table")
    local ok_dis, display_lib = pcall(require, "render-markdown.lib.display")
    local updater = ok_ui and ui.updater
    if
        not (updater and ok_rep and ok_tbl and ok_par and ok_dis)
        or type(updater.display) ~= "function"
        or type(updater.hide) ~= "function"
        or type(updater.clear) ~= "function"
        or type(replacements.resolve) ~= "function"
        or type(Render.wrapped_row) ~= "function"
        or type(Parser.wrap) ~= "function"
        or type(Parser.units) ~= "function"
        or type(display_lib.line) ~= "function"
    then
        return
    end

    local original = {
        display = updater.display,
        hide = updater.hide,
        clear = updater.clear,
        resolve = replacements.resolve,
        wrapped_row = Render.wrapped_row,
        wrap = Parser.wrap,
    }

    -- 自前の処理が失敗したら、一度だけ通知して以後は素の処理へ素通しする
    local broken = false
    local function guard(what, fn, ...)
        if broken then
            return false
        end
        local results = { pcall(fn, ...) }
        if not results[1] then
            broken = true
            vim.schedule(function()
                vim.notify(
                    ("markdown.table_rows: %s に失敗したため無効化しました\n%s"):format(what, results[2]),
                    vim.log.levels.WARN
                )
            end)
            return false
        end
        return true, results[2]
    end

    vim.api.nvim_set_hl(0, "DotfilesMdCursor", { reverse = true, default = true })

    local active -- display() 実行中の Updater (buf / win を resolve へ渡す)
    local replaced = {} ---@type table<integer, table<integer, true>>  buf -> 置換行 (0-based)
    local mapped = {} ---@type table<integer, true>  j / k を差し替え済みの buf
    local rows = {} ---@type table<integer, { tick: integer, [integer]: table }>  buf -> 行 -> 描画時の情報
    local spans = setmetatable({}, { __mode = "k" }) -- units -> 折り返した断片ごとの { first, last }
    local widths = {} ---@type table<integer, { n: integer, width: integer }>  buf -> 組んだときの本文の幅
    local plain_row ---@type integer?  display() 実行中、素の表示へ戻すカーソル行 (責務 5 の制限)
    local follow ---@type table?  display() 後にスクロールを合わせるための情報
    local revealed = {} ---@type { buf?: integer, row?: integer }  直前に追従した置換行
    local refitting = false -- 非カレント窓の描画後にカレント窓を組み直す予約が入っているか

    -- 4. セル内の折り返し。本家と同じ形 (断片ごとの chunk 列) を返し、断片の unit 範囲も控える。
    local function wrap_cell(units, width)
        local allowed = softwrap.break_points(units)
        local result, ranges = {}, {}
        local first = 1
        while first <= #units do
            local last, used, best = first - 1, 0, nil
            while last < #units and used + units[last + 1].width <= width do
                last = last + 1
                used = used + units[last].width
                if last < #units and allowed[last + 1] then
                    best = last
                end
            end
            if last < first then
                last = first -- 1 文字が列幅を超える
            elseif last < #units and best then
                last = best
            end
            local next_first = last + 1
            while last > first and is_space(units[last].text) do
                last = last - 1
            end
            local line = {}
            for i = first, last do
                local unit, previous = units[i], line[#line]
                -- タブは仮想行では tabstop まで伸びて罫線がずれる。数えている幅ぶんの空白にする
                local text = unit.text == "\t" and (" "):rep(unit.width) or unit.text
                if previous and vim.deep_equal(previous[2], unit.highlight) then
                    previous[1] = previous[1] .. text
                else
                    line[#line + 1] = { text, unit.highlight }
                end
            end
            result[#result + 1] = line
            ranges[#ranges + 1] = { first, last }
            first = next_first
            while first <= #units and is_space(units[first].text) do
                first = first + 1
            end
        end
        spans[units] = ranges
        return #result > 0 and result or { {} }
    end

    Parser.wrap = function(units, width)
        local ok, result = guard("セルの折り返し", wrap_cell, units, width)
        if ok then
            return result
        end
        return original.wrap(units, width)
    end

    -- 2. カーソル位置を求めるため、置換行を組み立てたときの情報を控える
    Render.wrapped_row = function(self, row)
        -- 本家が桁を数える strdisplaywidth は「カレント窓で折り返したときの表示幅」を返すので、
        -- 描画対象の窓がカレントでないと、その窓の本文幅を超える長さのセルだけ showbreak のぶん
        -- 余分に数え、断片の右側の詰めが足りず罫線が手前へずれる。対象の窓の中で呼ぶ。
        local win = self.context.win
        local lines
        if vim.api.nvim_win_is_valid(win) and win ~= vim.api.nvim_get_current_win() then
            lines = vim.api.nvim_win_call(win, function()
                return original.wrapped_row(self, row)
            end)
        else
            lines = original.wrapped_row(self, row)
        end
        guard("置換行の記録", function()
            local buf = self.context.buf
            local start_row = row.node.start_row
            local prefix = self.data.prefixes[start_row] or {}
            local prefix_width = line_width(prefix)
            -- 素の空白でインデントしたテーブルは、引用記号や箇条書き記号と違って prefix に
            -- 入らない。罫線 (Render:border が layout.col で詰めている) と桁を揃えるため、
            -- 同じ幅の空白を prefix の後ろへ足す。
            local pad = self.data.layout.col - prefix_width
            if pad > 0 then
                for _, line in ipairs(lines) do
                    table.insert(line, #prefix + 1, { (" "):rep(pad) })
                end
                prefix_width = prefix_width + pad
            end
            local tick = vim.api.nvim_buf_get_changedtick(buf)
            if not rows[buf] or rows[buf].tick ~= tick then
                rows[buf] = { tick = tick }
            end
            rows[buf][start_row] = {
                context = self.context,
                cells = row.cells,
                pipes = row.pipes,
                cols = self.data.cols,
                padding = self.config.padding,
                icon = width_of(self.config.border[10]),
                prefix = prefix_width,
                -- 上罫線は後から replace 配列の先頭へ差し込まれることがある (B-3)。ずれを
                -- 測れるよう、差し込まれる前の先頭断片を控える
                head = lines[1],
                -- 最初のパイプより手前 (引用記号・インデント) の桁を数えるための素の行
                text = vim.api.nvim_buf_get_lines(buf, start_row, start_row + 1, false)[1] or "",
            }
        end)
        return lines
    end

    ---行が何断片に折り返されたか
    local function fragment_count(info)
        local count = 1
        for _, cell in ipairs(info.cells) do
            local ranges = spans[cell.units]
            count = math.max(count, ranges and #ranges or 1)
        end
        return count
    end

    ---display_lib.line は end_col ちょうどに付くインライン置換 (画像・脚注・リンクのアイコン) も
    ---足してしまう。カーソルの桁に付く置換の文字数を数えて、後で差し引く。
    local function inline_units(context, node, start_col, cursor)
        local extra = 0
        local values = context.inline:get({
            start_row = node.start_row,
            end_row = node.end_row,
            start_col = start_col,
            end_col = cursor,
        }, true)
        for _, value in ipairs(values) do
            if value.col == cursor then
                extra = extra + #Parser.units(value.line)
            end
        end
        return extra
    end

    ---カーソルの byte col から、仮想行の上の位置を求める。cell はセルの中にいるときのセル番号
    ---@return { line: integer, col: integer, len: integer, cell?: integer }?
    local function locate(info, cursor)
        local head = info.pipes[1]
        -- 最初のパイプより手前 (引用記号・箇条書き記号・インデントの空白) にカーソルがある。
        -- 仮想行の prefix は素の行と幅が違いうるので、prefix の中に収まるよう丸める。
        if head and cursor < head.start_col then
            if info.prefix == 0 then
                return { line = 1, col = 0, len = info.icon }
            end
            local at = width_of(info.text:sub(1, cursor))
            return { line = 1, col = math.min(at, info.prefix - 1), len = 1 }
        end
        local x = info.prefix
        for i, cell in ipairs(info.cells) do
            local node, col = cell.node, info.cols[i]
            local pipe = info.pipes[i]
            if pipe and cursor >= pipe.start_col and cursor < node.start_col then
                -- パイプとセルの間の空白は、描画側の padding の桁へ写す
                if cursor >= pipe.end_col and info.padding > 0 then
                    local at = math.min(cursor - pipe.end_col, info.padding - 1)
                    return { line = 1, col = x + info.icon + at, len = 1 }
                end
                return { line = 1, col = x, len = info.icon }
            end
            x = x + info.icon
            if cursor >= node.start_col and cursor < node.end_col then
                local units, ranges = cell.units or {}, spans[cell.units] or {}
                if #units == 0 or #ranges == 0 then
                    return { line = 1, col = x + info.padding, len = 1, cell = i }
                end
                local left = #node.text:match("^%s*")
                local right = #node.text:match("%s*$")
                local first_col, end_col = node.start_col + left, node.end_col - right
                ---断片 n の中身の開始桁と、そこに収まる文字の幅を返す
                local function place(n, index)
                    local range = ranges[n]
                    local used, offset = 0, 0
                    for u = range[1], range[2] do
                        if u < index then
                            offset = offset + units[u].width
                        end
                        used = used + units[u].width
                    end
                    local extra = col.width - 2 * info.padding - used
                    local shift = col.alignment == "right" and extra
                        or col.alignment == "center" and math.floor(extra / 2)
                        or 0
                    return x + info.padding + shift + offset, used
                end
                -- セルの後ろの余白。最終断片の、中身の直後の桁へ写す。
                -- 最後のセルは行末パイプと同じく行の最終断片の右端 padding に出す ($ から h で
                -- 上の断片へ飛ばないように)
                if cursor >= end_col and i == #info.cells then
                    return { line = fragment_count(info), col = x + col.width - 1, len = 1, cell = i }
                end
                if cursor >= end_col then
                    local n = #ranges
                    local at, used = place(n, ranges[n][1])
                    return {
                        line = n,
                        col = math.min(at + used + (cursor - end_col), x + col.width - 1),
                        len = 1,
                        cell = i,
                    }
                end
                -- セル内の何文字目か。隠れた記法 (** や URL) を飛ばして数えるため、セルの先頭から
                -- カーソル手前までをプラグインと同じ手順で表示用の文字列にして、その文字数を取る。
                local index = 1
                if cursor > first_col then
                    local prefix = display_lib.line(info.context, {
                        start_row = node.start_row,
                        end_row = node.end_row,
                        start_col = first_col,
                        end_col = cursor,
                        text = node.text:sub(left + 1, left + cursor - first_col),
                    })
                    index = #Parser.units(prefix) + 1 - inline_units(info.context, node, first_col, cursor)
                end
                index = math.max(1, math.min(index, #units))
                for n, range in ipairs(ranges) do
                    if index <= range[2] or not ranges[n + 1] then
                        index = math.max(range[1], math.min(index, range[2]))
                        local at = place(n, index)
                        return { line = n, col = at, len = units[index].width, cell = i }
                    end
                end
            end
            x = x + col.width
        end
        local last = info.pipes[#info.pipes]
        if last and cursor >= last.start_col then
            -- 行末のパイプ。右端 1 桁は nvim-scrollview のバーに覆われうるので 1 つ内側へ出す。
            -- 断片が複数あるときの行末は最終断片なので、そこに描く
            return { line = fragment_count(info), col = math.max(x - 1, info.prefix), len = 1 }
        end
    end

    -- 2. 置換行の上では本物の端末カーソルを隠す。guicursor に blend=100 の highlight を当てると
    -- TUI はカーソルを消す。
    local saved_guicursor
    local function hide_cursor(hidden)
        if hidden and not saved_guicursor then
            saved_guicursor = vim.o.guicursor
            vim.api.nvim_set_hl(0, "DotfilesMdHiddenCursor", { blend = 100, nocombine = true })
            vim.o.guicursor = "a:DotfilesMdHiddenCursor"
        elseif not hidden and saved_guicursor then
            vim.o.guicursor = saved_guicursor
            saved_guicursor = nil
        end
    end
    local function on_replaced_row()
        local set = replaced[vim.api.nvim_get_current_buf()]
        return not broken
            and vim.api.nvim_get_mode().mode == "n"
            and set ~= nil
            and set[vim.fn.line(".") - 1] == true
    end
    local group = vim.api.nvim_create_augroup("dotfiles-md-table-rows", { clear = true })
    -- 描画が走らない経路 (別バッファ・別ウィンドウへの移動、モード変更、終了) でも必ず戻す
    vim.api.nvim_create_autocmd(
        { "CursorMoved", "ModeChanged", "BufEnter", "WinEnter", "CmdlineEnter", "VimLeavePre" },
        {
            group = group,
            callback = function(args)
                if args.event == "CmdlineEnter" or args.event == "VimLeavePre" or not on_replaced_row() then
                    hide_cursor(false)
                end
            end,
        }
    )

    -- 7. プラグインの Updater:changed() は「見えている行範囲を処理済みか」しか見ないので、窓に
    -- 出ていない間に幅が変わったバッファは、戻っても古い列幅のまま描かれる。幅が変わっていたら
    -- 強制的に描き直す。
    local function refit(event)
        local win = vim.api.nvim_get_current_win()
        local buf = vim.api.nvim_win_get_buf(win)
        local built = widths[buf]
        if broken or built == nil then
            return
        end
        local info = vim.fn.getwininfo(win)[1]
        if info and info.width - info.textoff ~= built.width then
            ui.update(buf, win, event, true)
        end
    end
    vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, {
        group = group,
        callback = function(args)
            refit(args.event)
        end,
    })
    -- 行番号欄や sign 列の幅が変わっても窓幅は変わらず、プラグインは組み直さない。
    -- 本文の幅 (width - textoff) が変わったら描き直す
    vim.api.nvim_create_autocmd("OptionSet", {
        group = group,
        pattern = { "number", "relativenumber", "numberwidth", "signcolumn", "foldcolumn" },
        callback = function(args)
            vim.schedule(function()
                refit(args.event)
            end)
        end,
    })

    -- 5. 置換行は表示行を持たないので、カーソルを動かしても nvim は画面を追従させない。描いた
    -- カーソルの断片が画面の外にいるときだけ、見えるところまで topline を動かす。見えている
    -- なら何もしないので、利用者が <C-e> / <C-y> でずらした画面を打ち消さない。
    -- topline はカーソル行を越えさせない (越えると nvim がカーソルを topline まで引きずる)。
    -- topline を動かす。nvim は隠れたカーソル行の下にも scrolloff ぶんの表示行を要求して
    -- topline を手前に丸めるので (文書末尾のテーブルで最終断片が見えない)、設定中だけ 0 にする。
    -- reveal はカレント窓に対してしか呼ばれない。nvim_win_call で包むと、抜けるときに view が
    -- 呼び出し前へ戻されて winrestview が効かないので、包まずに直接呼ぶ。
    local function set_topline(win, topline)
        if win ~= vim.api.nvim_get_current_win() then
            return
        end
        local saved = vim.api.nvim_get_option_value("scrolloff", { win = win })
        vim.api.nvim_set_option_value("scrolloff", 0, { win = win })
        vim.fn.winrestview({ topline = topline })
        -- winrestview は topline を要求するだけで、nvim が実際に確定させるのは次に窓の位置を
        -- 参照したとき。scrolloff を戻す前に line("w0") で確定させないと、戻した後の値で
        -- 丸められて要求した位置に届かない (文書末尾のテーブルで実測)
        vim.fn.line("w0", win)
        vim.api.nvim_set_option_value("scrolloff", saved, { win = win })
    end

    local function reveal(win, target)
        local info = vim.fn.getwininfo(win)[1]
        local top, height = info.topline, info.height
        if top > target.anchor then
            -- ブロックが画面より上。カーソル行を topline にするとブロックの先頭から見える
            set_topline(win, target.row + 1)
            return
        end
        -- 錨の 1 つ手前までの表示行数がブロックの開始位置。錨に吊るした仮想行は端に入らない。
        -- 錨が無い (文書末尾のブロック) ときも、最終行までの表示行数にブロックは含まれない
        local base = vim.api.nvim_win_text_height(win, { start_row = top - 1, end_row = target.anchor - 1 }).all
        local over = base + target.offset + 1 - height
        if over <= 0 then
            return
        end
        local topline = top
        while over > 0 and topline < target.row + 1 do
            over = over - vim.api.nvim_win_text_height(win, { start_row = topline - 1, end_row = topline - 1 }).all
            topline = topline + 1
        end
        if topline > top then
            set_topline(win, topline)
        end
    end

    -- 3. j / k。地の文は表示行単位 (gj / gk)。置換行が絡むときは、画面の桁を保って動かす。
    -- 置換行は表示行を持たないので gj / gk は隠れた実体行の表示行を数えて桁が飛び、素の j / k は
    -- 実体の仮想桁を保つので、手前のセルの余白が行ごとに違うぶんだけ桁が横に飛ぶ。
    --   * 現在の画面桁 (置換行なら描いたカーソルの桁、他は motions.display_col) を控え、移動先で
    --     その桁に最も近い見える文字へ着地する。控えた桁は窓ごとに持ち、j / k を続けている間だけ
    --     使う (vim の curswant と同じ)
    --   * 置換行の中で、今いるセルに次の断片があればその断片へ動く。無ければ隣の行へ抜ける
    --     (短いセルの上で段を 1 つずつ下るとどこにも描けないため)
    --   * 隣の行が置換行なら、その桁を含むセルの先頭断片 (下る) か最終断片 (上る) へ着地する
    -- 回数付き (5j など) は表示行単位そのものが噛み合わないので、素の j / k に落とす。
    local motions = require("markdown.motions")

    ---行の各文字 (見えるもの) の仮想行の上の位置
    ---@return { col: integer, at: table }[]
    local function candidates(info)
        local result = {}
        for _, pos in ipairs(vim.str_utf_pos(info.text)) do
            local col = pos - 1
            local at = locate(info, col)
            if at then
                result[#result + 1] = { col = col, at = at }
            end
        end
        return result
    end

    ---line 断片の上で want に最も近い文字 (cell を渡すとそのセルの中だけ)
    local function nearest(list, line, want, cell)
        local best, distance
        for _, item in ipairs(list) do
            local at = item.at
            if at.line == line and (cell == nil or at.cell == cell) then
                local d = math.abs(at.col - want)
                if not best or d < distance or (d == distance and at.col < best.at.col) then
                    best, distance = item, d
                end
            end
        end
        return best and best.col or nil
    end

    ---セル i が何断片に折り返されたか
    local function cell_fragments(info, i)
        local cell = info.cells[i]
        local ranges = cell and spans[cell.units]
        return ranges and #ranges or 1
    end

    ---画面桁 want を含むセルの番号
    local function cell_at(info, want)
        local x = info.prefix
        for i, col in ipairs(info.cols) do
            x = x + info.icon
            if want >= x and want < x + col.width then
                return i
            end
            x = x + col.width
        end
        return nil
    end

    ---置換行が絡む縦移動
    local function move_vertical(buf, win, row, step)
        local set = replaced[buf]
        local col = vim.api.nvim_win_get_cursor(win)[2]
        local function info_of(r)
            return set[r] and rows[buf] and rows[buf][r] or nil
        end
        local here = info_of(row)
        local at = here and locate(here, col)
        local memo = vim.w[win].dotfiles_md_want
        local want
        if type(memo) == "table" and memo.buf == buf and memo.row == row and memo.col == col then
            want = memo.want
        elseif at then
            want = at.col
        else
            want = motions.display_col(buf, row, col)
        end
        local function land(target, c)
            vim.api.nvim_win_set_cursor(win, { target + 1, c })
            vim.w[win].dotfiles_md_want = { buf = buf, row = target, col = c, want = want }
        end
        -- 同じ行の中で、今いるセルの次の断片へ
        if at and at.cell then
            local line = at.line + step
            if line >= 1 and line <= cell_fragments(here, at.cell) then
                local c = nearest(candidates(here), line, want, at.cell)
                if c then
                    land(row, c)
                    return
                end
            end
        end
        local target = row + step
        if target < 0 or target >= vim.api.nvim_buf_line_count(buf) then
            return
        end
        local there = info_of(target)
        if not there then
            land(target, motions.byte_col_at(buf, target, want))
            return
        end
        local list = candidates(there)
        local cell = cell_at(there, want)
        local c = cell and nearest(list, step > 0 and 1 or cell_fragments(there, cell), want, cell)
        c = c or nearest(list, step > 0 and 1 or fragment_count(there), want)
        land(target, c or 0)
    end

    local function map_vertical(buf)
        for key, display_key in pairs({ j = "gj", k = "gk" }) do
            local step = key == "j" and 1 or -1
            vim.keymap.set("n", key, function()
                if vim.v.count > 0 then
                    vim.cmd.normal({ vim.v.count .. key, bang = true })
                    return
                end
                local set = replaced[buf]
                local row = vim.fn.line(".") - 1
                if not set or not (set[row] or set[row + step]) then
                    vim.cmd.normal({ display_key, bang = true })
                    return
                end
                local win = vim.api.nvim_get_current_win()
                if not guard("置換行の縦移動", move_vertical, buf, win, row, step) then
                    vim.cmd.normal({ key, bang = true })
                end
            end, { buffer = buf, desc = "Markdown: 置換行では画面の桁を保って移動" })
        end
    end

    ---仮想行のブロックが窓に収まらないカーソル行を返す。ブロックの途中で画面を止められない以上、
    ---その行だけ本家に任せて素の表示へ戻し、実行としてブロックを割るしかない。
    local function tall_block_row(self)
        if self.buf ~= vim.api.nvim_get_current_buf() then
            return nil
        end
        local info = vim.fn.getwininfo(self.win)[1]
        if not info then
            return nil
        end
        local marks = {}
        for _, extmark in ipairs(self.decorator:get()) do
            marks[#marks + 1] = extmark:get()
        end
        local row = vim.api.nvim_win_get_cursor(self.win)[1] - 1
        local item = block_layout(self.buf, marks)[row]
        if item and item.group.height >= info.height - 1 then
            return row
        end
        return nil
    end

    updater.display = function(self)
        if broken then
            return original.display(self)
        end
        if not mapped[self.buf] then
            mapped[self.buf] = true
            map_vertical(self.buf)
            vim.api.nvim_create_autocmd("BufWipeout", {
                buffer = self.buf,
                callback = function(args)
                    mapped[args.buf], replaced[args.buf] = nil, nil
                    rows[args.buf], widths[args.buf] = nil, nil
                end,
            })
        end
        replaced[self.buf] = {}
        plain_row, follow = nil, nil
        guard("高いテーブルの判定", function()
            plain_row = tall_block_row(self)
        end)
        active = self
        local ok, err = pcall(original.display, self)
        active = nil
        if not ok then
            error(err, 0)
        end
        guard("描画後の処理", function()
            -- extmark を組み直した (再パースした) 描画のときだけ、そのときの幅を控える。
            -- 組み直していない描画の幅を控えると、古い列幅のままなのに「幅は同じ」と誤判定する
            local info = vim.fn.getwininfo(self.win)[1]
            local n = self.decorator.n
            if info and type(n) == "number" and (widths[self.buf] or {}).n ~= n then
                widths[self.buf] = { n = n, width = info.width - info.textoff }
            end
            if self.win == vim.api.nvim_get_current_win() then
                hide_cursor(on_replaced_row())
                if not follow then
                    -- 置換行を離れたら忘れる。戻ってきたときに行全体を見せるため
                    revealed = {}
                end
                if follow then
                    -- extmark を置いた直後は nvim 内部の行の高さが古く、winrestview が topline を
                    -- 手前に丸めて効かないことがある (文書末尾のテーブルで実測)。次の tick で動かす
                    local win, target = self.win, follow
                    local buf = self.buf
                    vim.schedule(function()
                        if
                            vim.api.nvim_win_is_valid(win)
                            and win == vim.api.nvim_get_current_win()
                            and vim.api.nvim_win_get_cursor(win)[1] - 1 == target.row
                        then
                            local same = revealed.buf == buf and revealed.row == target.row
                            revealed = { buf = buf, row = target.row }
                            if same then
                                target = vim.tbl_extend("force", target, { offset = target.cursor_offset })
                            end
                            guard("追従スクロール", reveal, win, target)
                        end
                    end)
                end
            end
            softwrap.refresh(self.buf, self.win)
            -- 同じバッファをカレント窓でも表示しているとき、非カレント窓の描画 (WinResized 等)
            -- が後から走るとその窓の幅で組んだ表が残る。カレント窓の幅で組み直しておく
            local current = vim.api.nvim_get_current_win()
            if self.win ~= current and not refitting and vim.api.nvim_win_get_buf(current) == self.buf then
                refitting = true
                vim.schedule(function()
                    refitting = false
                    if vim.api.nvim_win_is_valid(current) and vim.api.nvim_win_get_buf(current) == self.buf then
                        -- ui.update は debounce 中 (直前の描画から 100ms) の呼び出しを捨てるので、
                        -- Updater を直接走らせる
                        updater.new(self.buf, current, true):run()
                    end
                end)
            end
        end)
        if broken then
            hide_cursor(false)
            softwrap.clear(self.buf)
        end
    end

    updater.clear = function(self)
        -- 描画していない間は素の表示なので、j / k も既定 (gj / gk) へ戻す
        if replaced[self.buf] then
            replaced[self.buf] = {}
        end
        softwrap.clear(self.buf)
        if self.win == vim.api.nvim_get_current_win() then
            hide_cursor(false)
        end
        return original.clear(self)
    end

    -- 1. 本家は mark.replace を持つ mark をカーソル行で隠す。その判定だけを外して本家へ渡す。
    -- ただしブロックが窓より高いときのカーソル行は、本家のまま隠させる (上の制限)。
    updater.hide = function(self, extmark, range)
        if broken then
            return original.hide(self, extmark, range)
        end
        local mark = extmark:get()
        if not mark.replace or mark.start_row == plain_row then
            return original.hide(self, extmark, range)
        end
        local replace = mark.replace
        mark.replace = nil
        local ok, result = pcall(original.hide, self, extmark, range)
        mark.replace = replace
        if not ok then
            error(result, 0)
        end
        return result
    end

    ---仮想行の左端 (行番号の桁)。nvim 本体の number / relativenumber と同じ見え方にする。
    ---@param head boolean 置換行の先頭断片か (2 行目以降は空ける)
    local function gutter(win, textoff, row, cursor_row, head)
        local number, relative = vim.wo[win].number, vim.wo[win].relativenumber
        if not head or textoff < 2 or not (number or relative) then
            return (" "):rep(textoff)
        end
        local width = textoff - 1
        if relative and row ~= cursor_row then
            return ("%" .. width .. "d "):format(math.abs(row - cursor_row))
        elseif relative and number then
            -- カーソル行だけは絶対行番号を左詰めにする (nvim 本体と同じ)。左詰めの基準は
            -- 行番号の桁なので、sign 列などの幅 (textoff との差) を空白で埋めてから並べる
            local count = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
            local digits = math.max(vim.wo[win].numberwidth, #tostring(count) + 1)
            return (" "):rep(math.max(width - digits + 1, 0)) .. ("%-" .. math.max(digits - 1, 1) .. "d "):format(row + 1)
        elseif relative then
            return ("%" .. width .. "d "):format(0)
        else
            return ("%" .. width .. "d "):format(row + 1)
        end
    end

    ---上罫線は、直上の行が空でないとき先頭行の replace 配列の先頭へ差し込まれる
    ---(render/markdown/table.lua の Render:border)。控えておいた先頭断片の位置でずれを測る。
    local function border_shift(replace, info)
        local head = info and info.head
        if head then
            for i, line in ipairs(replace) do
                if line == head or vim.deep_equal(line, head) then
                    return i - 1
                end
            end
        end
        return 0
    end

    ---検索ハイライト。実体の行が隠れているので nvim 本体の Search は仮想行に届かない。
    ---最後の検索パターンの一致を、カーソルと同じ手順で断片の桁へ写す。
    ---@return table<integer, [integer, integer][]>? 断片の番号 -> { 開始桁, 幅 } の並び
    local function search_spans(info)
        if vim.v.hlsearch ~= 1 then
            return nil
        end
        local pattern = vim.fn.getreg("/")
        if pattern == "" then
            return nil
        end
        local result, from = {}, 0
        local function add(at, width)
            local list = result[at.line] or {}
            list[#list + 1] = { at.col, width }
            result[at.line] = list
        end
        -- 1 行あたりの一致数に上限を置く。描画のたびに走るので、どこにでも当たるパターン
        -- (/. など) で重くならないようにする
        for _ = 1, 24 do
            if from >= #info.text then
                break
            end
            local ok, match = pcall(vim.fn.matchstrpos, info.text, pattern, from)
            if not ok or type(match) ~= "table" or match[2] < 0 or match[3] <= match[2] then
                break
            end
            -- last は一致の最後の文字の先頭バイトに丸める。末尾バイトのままだと locate が
            -- 文字の途中を切って 1 文字先まで数え、マルチバイト文字で終わる一致が伸びる
            local first, last = match[2], match[3] - 1
            last = last + vim.str_utf_start(info.text, last + 1)
            local a, b = locate(info, first), locate(info, last)
            if a and b and a.line == b.line then
                add(a, math.max(b.col + b.len - a.col, 1))
            elseif a and b then
                -- 一致が断片をまたぐときだけ、桁ごとに写す (頻度が低いので素直に回す)
                for col = first, last do
                    local at = locate(info, col)
                    if at then
                        add(at, at.len)
                    end
                end
            end
            from = match[3]
        end
        return next(result) and result or nil
    end

    -- 2. 仮想行に行番号 / 現在行 / カーソルを描き足してから本家へ渡す。本家は置換行の仮想行を
    -- 「次に見える行の上」へまとめて繋ぐので、行ごとの加工はその前に済ませる。
    local function decorate(visible)
        local win, buf = active.win, active.buf
        local textoff = vim.fn.getwininfo(win)[1].textoff
        local cursor = vim.api.nvim_win_get_cursor(win)
        local cursor_row = cursor[1] - 1
        -- 描いたカーソルは extmark = バッファに付くので、窓ごとには描き分けられない。カレント窓の
        -- 描画のときだけ描き、それ以外の窓では何も出さない (nvim 本体の見え方に揃える)
        local focused = win == vim.api.nvim_get_current_win()
        local layout = block_layout(buf, visible)
        local marks = {}
        for i, mark in ipairs(visible) do
            if mark.replace then
                replaced[buf][mark.start_row] = true
                local info = rows[buf] and rows[buf][mark.start_row]
                local shift = border_shift(mark.replace, info)
                local current = focused and mark.start_row == cursor_row
                local target = current and info and locate(info, cursor[2])
                local found = info and search_spans(info)
                local lines = {}
                for n, line in ipairs(mark.replace) do
                    for _, span in ipairs(found and found[n - shift] or {}) do
                        line = overlay(line, span[1], span[2], "Search")
                    end
                    if target and target.line + shift == n then
                        line = overlay(line, target.col, target.len, "DotfilesMdCursor")
                    end
                    local new = {
                        { gutter(win, textoff, mark.start_row, cursor_row, n == shift + 1), current and "CursorLineNr" or "LineNr" },
                    }
                    vim.list_extend(new, line)
                    lines[n] = new
                end
                local item = layout[mark.start_row]
                if target and item then
                    follow = {
                        row = cursor_row,
                        anchor = item.group.anchor,
                        -- 行の最終行 (末尾行なら下罫線も含む)。nvim が wrap した行を表示行ごと
                        -- 見せるのと同じく、この行へ来た直後はここまで見せる
                        offset = item.offset + #lines - 1,
                        -- カーソルの断片。同じ行に留まっている間はここだけを守り、利用者の
                        -- <C-e> / <C-y> を打ち消さない
                        cursor_offset = item.offset + shift + target.line - 1,
                    }
                end
                -- mark は描画のたびに使い回されるので書き換えず、replace だけ差し替えた写しを渡す
                mark = setmetatable({ replace = lines }, { __index = mark })
            end
            marks[i] = mark
        end
        return marks
    end

    replacements.resolve = function(visible, line_count)
        local win = active and active.win
        if broken or not (win and vim.api.nvim_win_is_valid(win)) then
            return original.resolve(visible, line_count)
        end
        local ok, marks = guard("置換行の装飾", decorate, visible)
        if not ok then
            return original.resolve(visible, line_count)
        end
        local groups = original.resolve(marks, line_count)
        for _, item in ipairs(groups) do
            -- 行番号の桁から描くため、仮想行を窓の左端から始める
            item.opts.virt_lines_leftcol = true
        end
        return groups
    end
end

return M
