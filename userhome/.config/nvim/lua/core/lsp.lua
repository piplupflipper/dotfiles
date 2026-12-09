-- LSP 共通設定 (各サーバ非依存)
--   - vim.diagnostic.config: virtual_lines、signs、float
--   - LspAttach autocmd: 追加 keymap、LSP 側 format 機能の無効化、inlay hint 有効化
-- nvim 0.11+ の標準キーマップは基本的にそのまま使う。
-- 独自キーマップは <leader>l に集め、場所系 (definition / implementation / type definition) は
-- 小文字 = フロートで覗く (peek)、大文字 = 遷移、と分ける。VS Code 標準キーは遷移側のミラー。
-- hover と peek のフロートは同じ経路 (open_float) で描き、開いた時点でフォーカスを入れる。
-- vtsls バッファの hover は型を展開する版に差し替える (vtsls_verbose_hover)。

local M = {}

-- diagnostic 表示 ----------------------------------
-- virtual_lines / virtual_text はネイティブ行に描画するため使わない
-- (カーソルが診断行に乗るたびにバッファが縦に押し下げられ画面がガタつく)。
-- 代わりに gutter の sign + CursorHold で float ポップアップを上にオーバーレイする。
vim.diagnostic.config({
    virtual_lines = false,
    virtual_text  = false,
    signs = {
        text = {
            [vim.diagnostic.severity.ERROR] = "✘",
            [vim.diagnostic.severity.WARN]  = "▲",
            [vim.diagnostic.severity.INFO]  = "ⓘ",
            [vim.diagnostic.severity.HINT]  = "⚑",
        },
    },
    severity_sort   = true,
    underline       = true,
    update_in_insert = false,
    -- float にソース名 ([pyright]/[ruff]/[ty] 等) を常時表示し、ルールコード
    -- (ruff の F401 / pyright の reportUnusedImport 等) も "message (code)" で併記する。
    float = {
        border = vim.o.winborder,
        source = true,
        format = function(d)
            return d.code and string.format("%s (%s)", d.message, d.code) or d.message
        end,
    },
})

-- カーソルを止めると現在行の診断を float ポップアップで表示する。
-- focusable=false でフォーカスを奪わず、カーソル移動で自動的に閉じる。
-- 反応速度は updatetime (core/options.lua = 100ms) が決める。
vim.api.nvim_create_autocmd("CursorHold", {
    group = vim.api.nvim_create_augroup("dotfiles-diagnostic-float", { clear = true }),
    callback = function()
        -- 既に float 窓 (LSP hover 等) の中にいる場合は多重表示しない
        if vim.api.nvim_win_get_config(0).relative ~= "" then return end
        vim.diagnostic.open_float(nil, {
            border = vim.o.winborder,
            focusable = false,
            scope = "line",
        })
    end,
})

-- LSP キーヘルプ ポップアップ (<leader>l?) ----------
-- 「今このバッファで効く LSP 系キー」をフロートで表示する。
-- 動的収集・ミラーキーの併合・フロート表示は core/keyhelp.lua (共通部品) に委譲。
-- nvim 0.11+ 標準キー (K/[d/]d/gr*/gO/<C-s>) と全 float 共通の <leader>yp は
-- 本リポジトリ管理外でも変動しにくいため、注記付き静的ブロックで併記する。
local function show_lsp_help(bufnr)
    local keyhelp = require("core.keyhelp")

    -- 1) このバッファの LSP/Diagnostic 系 buffer-local keymap を動的収集 (desc で識別)
    local rows = keyhelp.keymap_rows({ "LSP:", "Diagnostic:" }, { bufnr = bufnr })

    local lines = { "# LSP キーヘルプ (このバッファ)", "", "## キーマップ (このバッファで定義 / 動的)" }
    if #rows == 0 then
        lines[#lines + 1] = "  (LSP 由来の buffer-local キーは見つかりません)"
    else
        vim.list_extend(lines, rows)
    end

    -- 2) nvim 標準 + 全 float 共通キー: 注記付き静的ブロック
    vim.list_extend(lines, {
        "",
        "## nvim 標準 / 共通",
        "  K              hover (開いた時点でフロートに入る / vtsls は型を展開)",
        "  peek の中       q / <Esc> 閉じる、<CR> でその行へ遷移",
        "  [d / ]d        前 / 次の診断",
        "  grn / grr      rename / references",
        "  gra / gri      code action / implementation",
        "  grt / gO       type definition / document symbol",
        "  <C-s>          signature help (insert 中)",
        "  <leader>yp     float の中身をクリップボードへコピー",
    })

    -- 3) アタッチ中クライアントの capability を動的表示
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## アタッチ中のクライアント"
    local clients = vim.lsp.get_clients({ bufnr = bufnr })
    if #clients == 0 then
        lines[#lines + 1] = "  (なし)"
    else
        local function mark(v) return v and "✔" or "✘" end
        for _, c in ipairs(clients) do
            local caps = c.server_capabilities or {}
            lines[#lines + 1] = "  " .. c.name
            lines[#lines + 1] = string.format(
                "    def %s hover %s rename %s action %s refs %s inlay %s",
                mark(caps.definitionProvider), mark(caps.hoverProvider),
                mark(caps.renameProvider), mark(caps.codeActionProvider),
                mark(caps.referencesProvider), mark(caps.inlayHintProvider)
            )
        end
        lines[#lines + 1] = "  (format は conform.nvim に委譲 / LSP format は無効)"
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "q / <Esc> で閉じる"

    keyhelp.open_float(lines, " LSP help ")
end

-- <leader>l? はグローバルにも張る。LspAttach の buffer-local 版 (下) と同じ関数で、
-- アタッチ済みバッファでは buffer-local が優先されるだけ。LSP の無いバッファ
-- (dap-view ペイン等) でも「(なし)」表示のヘルプが開き、無反応にならない。
vim.keymap.set("n", "<leader>l?", function()
    show_lsp_help(vim.api.nvim_get_current_buf())
end, { silent = true, desc = "LSP: このバッファのキーヘルプ" })

-- フロート共通 (hover / 場所の peek) ------------------
-- K の hover と <leader>ld 等の peek は同じ経路で描く。
-- vim.lsp.util.open_floating_preview に任せるのは、枠 (winborder)・サイズと位置の計算・
-- 元バッファ側の CursorMoved / BufLeave で自動的に閉じる挙動・q で閉じる map・
-- <leader>yp の対象になる点を、標準の hover と揃えるため。
-- 標準との違いは「開いた時点でフォーカスを入れる」こと (2026-10-23 に決定)。標準は 1 回目は
-- 開くだけで 2 回目の K でフロートに入るが、覗いてすぐ q / <Esc> で閉じたり <CR> で飛んだり
-- したいので最初から中に入る。元バッファから見た CursorMoved はフロート内では起きないので、
-- 中で j / k しても閉じない。
-- noice は vim.lsp.buf.hover を自前の view に差し替えるが、この経路は通らないので
-- plugins/noice.lua で hover の置換を切っている。
local function open_float(contents, syntax, opts)
    opts = vim.tbl_extend("keep", opts or {}, {
        border    = vim.o.winborder,
        max_width = 100,
        wrap      = true,
    })
    local buf, win = vim.lsp.util.open_floating_preview(contents, syntax, opts)
    if not (win and vim.api.nvim_win_is_valid(win)) then return end
    vim.api.nvim_set_current_win(win)
    -- q は open_floating_preview が張る (<cmd>bdelete<cr>)。<Esc> も同じ動きにする。
    vim.keymap.set("n", "<Esc>", "<cmd>bdelete<cr>", { buffer = buf, silent = true, nowait = true, desc = "Close float" })
    return buf, win
end

-- リクエスト時のカーソル位置を覚え、応答が来た時点でずれていたら捨てるための述語。
-- 遅いサーバの応答で、別の場所に移った後にフロートが開くのを防ぐ (標準 hover の ctx_is_valid 相当)。
local function cursor_snapshot()
    local win = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_win_get_buf(win)
    local pos = vim.api.nvim_win_get_cursor(win)
    return function()
        return vim.api.nvim_win_is_valid(win)
            and vim.api.nvim_get_current_win() == win
            and vim.api.nvim_win_get_buf(win) == buf
            and vim.deep_equal(vim.api.nvim_win_get_cursor(win), pos)
    end
end

-- buf_request_all の params 引数。クライアントごとの offset_encoding で位置を作る。
local function position_params(client)
    return vim.lsp.util.make_position_params(0, client.offset_encoding)
end

-- hover (K / <C-k><C-i> / <leader>lh) ----------------
-- 標準の vim.lsp.buf.hover と同じ組み立て (複数クライアントは "# name" 見出しと --- で区切る)
-- をして open_float で開く。標準をそのまま使わないのは、標準がフロートの window id を返さず、
-- 開いた直後にフォーカスを入れる手段が無いため。
local function lsp_hover()
    local still_here = cursor_snapshot()
    vim.lsp.buf_request_all(0, "textDocument/hover", position_params, function(results)
        if not still_here() then return end
        local sections = {}
        for client_id, resp in pairs(results) do
            local contents = resp.result and resp.result.contents
            if contents then
                local lines = vim.lsp.util.convert_input_to_markdown_lines(contents)
                if #lines > 0 then
                    local client = vim.lsp.get_client_by_id(client_id)
                    sections[#sections + 1] = { name = client and client.name or "?", lines = lines }
                end
            end
        end
        if #sections == 0 then
            vim.notify("No information available", vim.log.levels.INFO)
            return
        end
        local lines = {}
        for i, s in ipairs(sections) do
            if #sections > 1 then lines[#lines + 1] = "# " .. s.name end
            vim.list_extend(lines, s.lines)
            if i < #sections then lines[#lines + 1] = "---" end
        end
        open_float(lines, "markdown")
    end)
end

-- 場所の peek (<leader>ld / li / lt) ----------------
-- definition / implementation / typeDefinition の結果を、その場を離れずにフロートで覗く。
--   1 件     : 対象ファイルの全行を scratch に写したフロートを開き、対象行にカーソルを置く。
--              全行写すのは、範囲の行だけだと前後の文脈が無く j / k で読み進められないため。
--   0 件     : notify
--   2 件以上 : fzf-lua のピッカー (一覧 + preview) へ回し、<leader>lr と操作感を揃える
-- 大文字キー (<leader>lD / lI / lT) は従来どおり vim.lsp.buf.* でその場へ遷移する。
local PEEK = {
    definition      = { method = "textDocument/definition",     picker = "lsp_definitions" },
    implementation  = { method = "textDocument/implementation", picker = "lsp_implementations" },
    type_definition = { method = "textDocument/typeDefinition", picker = "lsp_typedefs" },
}

-- Location / LocationLink から uri と「カーソルを置く範囲」を取り出す。
-- LocationLink では targetSelectionRange (シンボル名) を使い、targetRange (本体全体) は使わない。
local function location_target(loc)
    return loc.targetUri or loc.uri, loc.targetSelectionRange or loc.range
end

local function peek_open(loc, encoding)
    local uri, range = location_target(loc)
    local target_buf = vim.uri_to_bufnr(uri)
    if not vim.api.nvim_buf_is_loaded(target_buf) then vim.fn.bufload(target_buf) end
    local path  = vim.uri_to_fname(uri)
    local lines = vim.api.nvim_buf_get_lines(target_buf, 0, -1, false)

    -- open_floating_preview は先頭と末尾の空行を落とす。先頭側の行数だけ行番号がずれるので、
    -- フロートの行 r は元ファイルの行 r + lead として扱う。
    local lead = 0
    while lines[lead + 1] == "" do lead = lead + 1 end

    -- LSP の character は offset_encoding 単位。カーソルはバイト列なので換算する。
    local row = range.start.line + 1
    local ok_col, col = pcall(vim.str_byteindex, lines[row] or "", encoding, range.start.character, false)
    if not ok_col then col = 0 end

    local ft = vim.bo[target_buf].filetype
    if ft == "" then ft = vim.filetype.match({ filename = path }) or "" end

    local src_win = vim.api.nvim_get_current_win()
    local title = string.format(" %s:%d ", vim.fn.fnamemodify(path, ":~:."), row)
    -- 幅は「本文の最長行 + 行番号の桁」を最初から width で渡す。open_floating_preview は
    -- 本文の幅しか見ないので、後から number を出すと右端が桁ぶん欠ける。開いた後に広げる
    -- 方法は採らない: 再描画前の nvim_win_get_position は確定前の座標を返すことがあり
    -- (右側の窓で columns を超える列が返った)、画面端までの余白を誤って幅が潰れる。
    -- 左右どちらへ伸ばすかの判断は nvim 側 (make_floating_popup_options) に任せる。
    local numw = math.max(vim.o.numberwidth, #tostring(#lines) + 1)
    local width = vim.fn.strdisplaywidth(title)
    for _, l in ipairs(lines) do width = math.max(width, vim.fn.strdisplaywidth(l) + numw) end
    -- syntax は渡さず treesitter で色付けする (本文バッファと同じ見た目にする)。
    -- パーサが無い filetype だけ legacy syntax に落とす。
    local buf, win = open_float(lines, nil, {
        title      = title,
        wrap       = false,
        width      = math.min(width, 120, vim.o.columns - 4),
        max_height = 30,
    })
    if not win then return end
    local lang = vim.treesitter.language.get_lang(ft)
    if not (lang and pcall(vim.treesitter.start, buf, lang)) and ft ~= "" then
        vim.bo[buf].syntax = ft
    end
    vim.wo[win].number     = true
    vim.wo[win].cursorline = true
    -- 対象行を上から 1/3 の位置に置く。末尾近くでは zz のように終端を越えて空行を
    -- 見せず、最終行を窓の底に合わせる。
    local frow = math.max(row - lead, 1)
    vim.api.nvim_win_set_cursor(win, { frow, col })
    local height  = vim.api.nvim_win_get_height(win)
    local topline = math.max(1, math.min(frow - math.floor(height / 3), vim.api.nvim_buf_line_count(buf) - height + 1))
    vim.api.nvim_win_call(win, function() vim.fn.winrestview({ topline = topline }) end)

    -- <CR>: フロートのカーソル行へ本当に遷移して閉じる (覗いてから行く、を 1 キーで繋ぐ)。
    -- 遷移は show_document に任せ、jumplist への登録や既に開いている窓の再利用を標準に揃える。
    vim.keymap.set("n", "<CR>", function()
        local cur = vim.api.nvim_win_get_cursor(win)
        local target_line = cur[1] + lead - 1 -- 0-based
        local ok_ch, character = pcall(vim.str_utfindex, lines[target_line + 1] or "", encoding, cur[2], false)
        if not ok_ch then character = 0 end
        vim.api.nvim_win_close(win, true)
        if vim.api.nvim_win_is_valid(src_win) then vim.api.nvim_set_current_win(src_win) end
        local pos = { line = target_line, character = character }
        vim.lsp.util.show_document({ uri = uri, range = { start = pos, ["end"] = pos } }, encoding, { focus = true })
    end, { buffer = buf, silent = true, nowait = true, desc = "Jump to this line" })
end

local function peek(kind)
    local spec = PEEK[kind]
    local still_here = cursor_snapshot()
    vim.lsp.buf_request_all(0, spec.method, position_params, function(results)
        if not still_here() then return end
        local found, seen = {}, {}
        for client_id, resp in pairs(results) do
            local res = resp.result
            if res and not vim.islist(res) then res = { res } end -- 単一の Location で返すサーバ向け
            local client   = vim.lsp.get_client_by_id(client_id)
            local encoding = client and client.offset_encoding or "utf-16"
            for _, loc in ipairs(res or {}) do
                local uri, range = location_target(loc)
                local key = string.format("%s:%d:%d", uri, range.start.line, range.start.character)
                if not seen[key] then
                    seen[key] = true
                    found[#found + 1] = { loc = loc, encoding = encoding }
                end
            end
        end
        if #found == 0 then
            vim.notify("LSP: " .. (kind:gsub("_", " ")) .. " が見つかりません", vim.log.levels.INFO)
        elseif #found == 1 then
            peek_open(found[1].loc, found[1].encoding)
        else
            require("fzf-lua")[spec.picker]()
        end
    end)
end

-- vtsls 用の展開 hover ------------------------------
-- vtsls の LSP hover は quickinfo を verbosityLevel=0 で呼ぶため、interface や type alias が
-- 名前だけで返る (`(alias) interface Foo` のみでメンバーが出ない)。
-- TypeScript 5.9 は quickinfo の verbosityLevel 引数でメンバーを展開して返せるが、
-- vtsls は provideHover を context 抜きで呼ぶので LSP 経由ではレベルが常に 0 になる
-- (VS Code の +/- による展開 UI は LSP に露出していない)。
-- vtsls は typescript.tsserverRequest コマンドを workspace/executeCommand で公開しているので、
-- quickinfo を verbosityLevel 付きで直接叩いて展開済みの型を得る。
--
-- レベルは 1 固定にする (フロートは開いた時点でフォーカスが入るので、2 回目の操作で
-- レベルを上げる余地は無い)。
local TSSERVER_VERBOSITY = 1

local function vtsls_verbose_hover(client, bufnr)
    local fallback = lsp_hover

    -- tsserver の line/offset は 1-based。offset は UTF-16 code unit なので
    -- client の offset_encoding で換算した character をそのまま使う。
    local pos = vim.lsp.util.make_position_params(0, client.offset_encoding)
    local ok = client:request("workspace/executeCommand", {
        command = "typescript.tsserverRequest",
        arguments = {
            "quickinfo",
            {
                -- vtsls は file が Uri インスタンスのときだけパス変換する。LSP 経由で届く
                -- 文字列は素通しで tsserver に渡るため、URI ではなく実パスを渡す。
                file   = vim.api.nvim_buf_get_name(bufnr),
                line   = pos.position.line + 1,
                offset = pos.position.character + 1,
                verbosityLevel = TSSERVER_VERBOSITY,
            },
        },
    }, function(err, res)
        local body = (not err) and res and res.body or nil
        if not body or not body.displayString or body.displayString == "" then
            fallback()
            return
        end

        local lines = { "```typescript" }
        vim.list_extend(lines, vim.split(body.displayString, "\n", { plain = true }))
        lines[#lines + 1] = "```"
        -- documentation は TS のバージョンにより文字列 / パート配列のどちらもありうる
        local doc = body.documentation
        if type(doc) == "table" then
            local parts = {}
            for _, part in ipairs(doc) do
                parts[#parts + 1] = type(part) == "table" and part.text or tostring(part)
            end
            doc = table.concat(parts)
        end
        if type(doc) == "string" and doc ~= "" then
            lines[#lines + 1] = ""
            vim.list_extend(lines, vim.split(doc, "\n", { plain = true }))
        end

        -- 標準 hover (lsp_hover) と同じ経路で開く (共通枠・render-markdown・<leader>yp・即フォーカス)
        open_float(lines, "markdown")
    end, bufnr)

    if not ok then fallback() end
end

-- LspAttach autocmd --------------------------------
local group = vim.api.nvim_create_augroup("dotfiles-lsp-attach", { clear = true })

vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(args)
        local bufnr = args.buf
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        if not client then return end

        -- LSP の format は使わない (conform.nvim 一本)
        client.server_capabilities.documentFormattingProvider = false
        client.server_capabilities.documentRangeFormattingProvider = false

        -- inlay hint (サーバが対応していれば)
        if client:supports_method("textDocument/inlayHint", bufnr) then
            vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
        end

        -- specs.lua に server 固有 on_attach があれば実行
        -- (例: ruff の hover off、ty の publishDiagnostics nop 化など)
        local ok, specs = pcall(require, "lsp.specs")
        if ok then
            local spec = specs.servers and specs.servers[client.name]
            if spec and type(spec.on_attach) == "function" then
                spec.on_attach(client, bufnr)
            end
        end

        -- buffer-local keymaps: VS Code 標準キーと <leader>l の完全ミラー。
        -- Neovim 標準の gr* / gO / <C-s> は無効化せず、そのまま併用できる。
        local function map(mode, lhs, rhs, desc)
            vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
        end
        local function mirror(vscode_lhs, leader_lhs, rhs, desc)
            map("n", vscode_lhs, rhs, desc)
            map("n", leader_lhs, rhs, desc)
        end

        -- vtsls だけは型を展開した hover に差し替える (上の vtsls_verbose_hover 参照)。
        -- TS バッファには biome も同時にアタッチするので、アタッチ順で vtsls 版の hover が
        -- 標準版に上書きされないよう、バッファ変数で一度きりの決着を付ける。
        local hover
        if client.name == "vtsls" then
            vim.b[bufnr].dotfiles_verbose_hover = true
            hover = function()
                vtsls_verbose_hover(client, bufnr)
            end
        elseif not vim.b[bufnr].dotfiles_verbose_hover then
            hover = lsp_hover
        end
        if hover then
            -- nvim 0.11+ の既定 K は vim.lsp.buf.hover (2 回押しでフォーカス) なので、
            -- 開いた時点でフォーカスが入る lsp_hover へ揃える。
            local hover_desc = client.name == "vtsls"
                and "LSP: hover (型を展開 / vtsls)"
                or "LSP: hover (枠付き)"
            map("n", "K", hover, hover_desc)
            mirror("<C-k><C-i>", "<leader>lh", hover, hover_desc)
        end

        mirror("<F2>",     "<leader>ln", vim.lsp.buf.rename,         "LSP: rename")
        mirror("<C-.>",    "<leader>la", vim.lsp.buf.code_action,    "LSP: code action")
        -- 場所系は小文字 = フロートで覗く (peek)、大文字 = 遷移。VS Code キーは遷移側のミラー。
        -- declaration のキーは 2026-10-23 に廃止 (TS / Python で definition と別の場所を返す
        -- 場面が無く、<leader>lD を definition の遷移に空けるため)。
        map("n", "<leader>ld", function() peek("definition") end,      "LSP: definition (peek)")
        mirror("<F12>",   "<leader>lD", vim.lsp.buf.definition,        "LSP: definition (遷移)")
        -- 注意: Python では implementation は "not supported by any server" エラーになる。
        -- textDocument/implementation は pyright/ty とも未実装のため (2026-08-28 に
        -- pyright 1.1.410 / ty 0.0.39 のバイナリを grep して実測。Go to Implementation
        -- は Pylance 専用機能群の一つ)。仕様として受容し、Python では definition
        -- (<leader>ld / lD) を使う。基底/Protocol → 具象へ飛びたくなったら references
        -- (<leader>lr) で代用するか、実装済みの basedpyright v1.34.0+ への乗換を検討
        -- (https://docs.basedpyright.com/latest/benefits-over-pyright/pylance-features/)
        map("n", "<leader>li", function() peek("implementation") end,  "LSP: implementation (peek)")
        mirror("<C-F12>", "<leader>lI", vim.lsp.buf.implementation,    "LSP: implementation (遷移)")
        map("n", "<leader>lt", function() peek("type_definition") end, "LSP: type definition (peek)")
        map("n", "<leader>lT", vim.lsp.buf.type_definition,            "LSP: type definition (遷移)")

        local diagnostic_prev = function() vim.diagnostic.jump({ count = -1, float = true }) end
        local diagnostic_next = function() vim.diagnostic.jump({ count = 1,  float = true }) end
        mirror("<S-F8>", "<leader>lk", diagnostic_prev, "Diagnostic: prev")
        mirror("<F8>",   "<leader>lj", diagnostic_next, "Diagnostic: next")
        -- ポップアップ内容のコピーは <leader>yp (core/keymaps.lua、全 float 共通) に統一

        -- fzf-lua の LSP ピッカー (参照/シンボル/診断を一覧 + preview)。
        -- require はキー押下時に評価され、その時点で fzf-lua が遅延ロードされる。
        local references = function() require("fzf-lua").lsp_references() end
        mirror("<S-F12>", "<leader>lr", references, "LSP: references (fzf)")
        map("n", "<leader>ls", function() require("fzf-lua").lsp_document_symbols() end,       "LSP: document symbols (fzf)")
        map("n", "<leader>lS", function() require("fzf-lua").lsp_live_workspace_symbols() end, "LSP: workspace symbols (fzf)")
        map("n", "<leader>le", function() require("fzf-lua").diagnostics_document() end,       "LSP: document diagnostics (fzf)")
        map("n", "<leader>lE", function() require("fzf-lua").diagnostics_workspace() end,      "LSP: workspace diagnostics (fzf)")

        -- このバッファで効く LSP/診断キーをフロートで一覧 (動的生成 + クライアント capability)
        map("n", "<leader>l?", function() show_lsp_help(bufnr) end, "LSP: このバッファのキーヘルプ")
    end,
})

return M
