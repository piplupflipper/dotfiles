-- dap-scratch: カーソル下の Python 関数を「モックデータで狙い撃ち実行」するための
-- 使い捨て pytest 雛形を生成する (:DapScratch / <leader>ds)。
--
-- 生成先はリポジトリ外 (~/.cache/nvim/dap-scratch/<project>/) に置き、worktree を
-- 汚さない。その代償として scratch バッファからは祖先探索で venv/cwd を解決できない
-- ため、ヘッダ行 `# dap-scratch: target=<対象ファイル絶対パス>` に対象を記録し、
-- DAP 構成「pytest: dap-scratch」(plugins/dap.lua) が target_of() 経由で解決し直す。
--
-- 雛形の設計:
--   * sys.path.insert(0, <パッケージ親 dir>) を必ず出す。venv に旧版が editable
--     install されていても、checkout 中 (gwq worktree 含む) の実コードをデバッグする。
--   * async 関数は asyncio.run() で包む。pytest-asyncio の有無に依存しない。
--   * conftest.py の fixture はリポジトリ外配置のため使えない (許容済みトレードオフ)。
--     プロジェクトの pytest ini 設定は DAP 構成側が -c <root>/pyproject.toml で渡す。
--
-- 検証が済んで残す価値が出た scratch は tests/ へ mv してテストに昇格する。
--
-- 雛形のヘッダ行 (`# dap-scratch: target=`) と TODO マーカーは Claude Code の
-- /dap-mock スキル (userhome/.claude/skills/dap-mock) が読む契約。変更する場合は
-- スキル側も揃えること。

local M = {}

local scratch_root = vim.fn.stdpath("cache") .. "/dap-scratch"

-- scratch のヘッダから対象ファイル (絶対パス) を返す。scratch でなければ nil。
-- plugins/dap.lua の「pytest: dap-scratch」構成が venv/cwd 解決の起点に使う。
function M.target_of(buf)
    for _, line in ipairs(vim.api.nvim_buf_get_lines(buf or 0, 0, 3, false)) do
        local t = line:match("^#%s*dap%-scratch:%s*target=(.+)$")
        if t then
            return vim.trim(t)
        end
    end
    return nil
end

-- カーソル位置から最寄りの関数定義を treesitter で探す。
-- メソッドなら囲んでいる class 名も拾う。
-- @return { func, class|nil, is_async } | nil
local function find_function()
    -- highlighter が動いていないバッファ (headless 等) ではツリーが未 parse で
    -- get_node() が nil を返すため、明示的に parse してから辿る
    local ok_p, parser = pcall(vim.treesitter.get_parser, 0)
    if ok_p and parser then
        pcall(parser.parse, parser, true)
    end
    local ok, node = pcall(vim.treesitter.get_node)
    if not ok or not node then
        return nil
    end
    local info = nil
    while node do
        local t = node:type()
        if t == "function_definition" and not info then
            local name = node:field("name")[1]
            if name then
                local first = node:child(0)
                info = {
                    func = vim.treesitter.get_node_text(name, 0),
                    is_async = (first and first:type() == "async") or false,
                }
            end
        elseif t == "class_definition" and info and not info.class then
            local name = node:field("name")[1]
            if name then
                info.class = vim.treesitter.get_node_text(name, 0)
            end
        end
        node = node:parent()
    end
    return info
end

-- 対象ファイルの import 情報を返す。__init__.py を祖先方向に辿ってパッケージ境界を
-- 見つけ、dotted module 名と sys.path に入れるべき dir (パッケージの親) を返す。
-- @return module|nil, sys_root
local function module_info(fname)
    local stem = vim.fn.fnamemodify(fname, ":t:r")
    local dir = vim.fs.dirname(fname)
    local parts = {}
    if stem ~= "__init__" then
        table.insert(parts, stem)
    end
    while vim.fn.filereadable(dir .. "/__init__.py") == 1 do
        table.insert(parts, 1, vim.fs.basename(dir))
        dir = vim.fs.dirname(dir)
    end
    if #parts == 0 then
        return nil, dir -- パッケージ外の裸の __init__.py
    end
    return table.concat(parts, "."), dir
end

-- 雛形本文を行の配列で返す
local function render(fname, info, module, sys_root)
    local symbol = info.class or info.func
    local call_args = "data" -- 雛形上の仮引数。実引数はユーザーが埋める
    local call
    if info.class then
        call = ("obj.%s(%s)"):format(info.func, call_args)
    else
        call = ("%s(%s)"):format(info.func, call_args)
    end
    if info.is_async then
        call = ("asyncio.run(%s)"):format(call)
    end

    local lines = {
        "# dap-scratch: target=" .. fname,
        '# F5 → 構成「pytest: dap-scratch」で実行 (venv / cwd / pytest 設定は target 側から解決)',
        "# 残す価値があれば tests/ へ mv してテストに昇格する",
    }
    if info.is_async then
        table.insert(lines, "import asyncio")
    end
    vim.list_extend(lines, {
        "import sys",
        "",
        'sys.path.insert(0, "' .. sys_root .. '")  # venv に旧版が居ても checkout 中の実コードを使う',
        "",
        ("from %s import %s"):format(module, symbol),
        "",
        "",
        "def test_scratch():",
        "    data = None  # TODO: モックデータを組み立てる",
    })
    if info.class then
        table.insert(lines, ("    obj = %s()  # TODO: コンストラクタ引数"):format(info.class))
    end
    vim.list_extend(lines, {
        ("    result = %s"):format(call),
        "    print(result)",
        "    assert result is not None  # TODO: 期待値に書き換える",
    })
    return lines
end

-- カーソル下の関数から scratch を生成して開く。既存なら上書きせず再オープン。
function M.open()
    local fname = vim.api.nvim_buf_get_name(0)
    if vim.bo.filetype ~= "python" or fname == "" or vim.fn.filereadable(fname) ~= 1 then
        vim.notify("DapScratch: 実ファイルの Python バッファで実行してください", vim.log.levels.WARN)
        return
    end
    if M.target_of(0) then
        vim.notify("DapScratch: ここは scratch 自身です (F5 で実行)", vim.log.levels.WARN)
        return
    end
    local info = find_function()
    if not info then
        vim.notify("DapScratch: カーソル下に関数定義が見つかりません", vim.log.levels.WARN)
        return
    end
    local module, sys_root = module_info(fname)
    if not module then
        vim.notify("DapScratch: module 名を解決できません (__init__.py 単体?)", vim.log.levels.WARN)
        return
    end

    local resolver = require("lsp.resolver")
    local root = resolver.project_root(fname)
    local dir = scratch_root .. "/" .. vim.fs.basename(root or sys_root)
    -- module 末尾 + class + 関数名で命名し、プロジェクト内の同名関数と衝突しにくくする
    local mod_tail = module:match("([^.]+)$")
    local name = ("test_%s_%s%s.py"):format(mod_tail, info.class and (info.class .. "_") or "", info.func)
    local path = dir .. "/" .. name

    if vim.fn.filereadable(path) == 1 then
        vim.cmd.edit(vim.fn.fnameescape(path))
        vim.notify("DapScratch: 既存 scratch を開きました: " .. name)
        return
    end

    vim.fn.mkdir(dir, "p")
    vim.fn.writefile(render(fname, info, module, sys_root), path)
    vim.cmd.edit(vim.fn.fnameescape(path))
    vim.fn.search("TODO: モックデータ")

    -- venv 不在 (gwq worktree で uv sync 未実行など) は実行が PATH python3 に落ちて
    -- 依存解決できないため、生成時点で気付けるように警告しておく
    if not resolver.python_venv(fname) then
        vim.notify("DapScratch: venv が見つかりません (uv sync 済み?)。実行は PATH の python3 に落ちます", vim.log.levels.WARN)
    else
        vim.notify("DapScratch: 生成しました: " .. name)
    end
end

return M
