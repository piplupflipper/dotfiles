-- LSP/formatter のバイナリパス解決
-- 優先順位:
--   1. プロジェクト内 (.git を辿って依存先 bin を見る、TS=node_modules/.bin, Py=.venv/bin)
--   2. グローバル PATH (mise shims 経由)
--   3. なし → 一度だけ vim.notify で案内 (自動 install はしない)

local M = {}

-- ファイルまたはディレクトリを探索起点のディレクトリへ正規化する。
-- 未作成ファイルは fs_stat できないため、末尾をファイル名とみなして親を返す。
local function start_dir(path)
    path = path or vim.api.nvim_buf_get_name(0)
    if not path or path == "" then return nil end
    path = vim.fs.normalize(path)
    local stat = (vim.uv or vim.loop).fs_stat(path)
    return stat and stat.type == "directory" and path or vim.fs.dirname(path)
end

-- プロジェクトルートを返す (.git 発見地点)。なければ nil
-- .git はディレクトリ (通常) or ファイル (gwq worktree / git submodule の gitlink) のどちらでも検出する
function M.project_root(fname)
    local start = start_dir(fname)
    if not start then return nil end
    local found = vim.fs.find({ ".git" }, { upward = true, path = start })[1]
    if not found then return nil end
    return vim.fs.dirname(found)
end

-- ファイル位置から Git root まで上方向へたどり、最寄りの
-- node_modules/.bin/<name> を返す。monorepo member 固有の依存を root より優先する。
function M.node_bin(name, fname)
    local dir = start_dir(fname)
    if not dir then return nil end
    local root = M.project_root(dir)
    if not root then return nil end
    while dir do
        local bin = dir .. "/node_modules/.bin/" .. name
        if vim.fn.executable(bin) == 1 then return bin end
        if dir == root then break end
        local parent = vim.fs.dirname(dir)
        if not parent or parent == dir then break end
        dir = parent
    end
    return nil
end

-- $VIRTUAL_ENV またはファイルから最寄りの venv にある <name> を返す。
function M.python_bin(name, fname)
    local venv = M.python_venv(fname)
    local bin = venv and (venv .. "/bin/" .. name)
    if bin and vim.fn.executable(bin) == 1 then return bin end
    return nil
end

-- ファイル/ディレクトリから最寄りの venv を上方向に探索し、絶対パスを返す (無ければ nil)
-- 優先: $VIRTUAL_ENV → 各祖先の .venv → venv。bin/python が実在するもののみ採用。
-- uv ワークスペースではメンバーに .venv が無いため、探索が親をたどって
-- ワークスペース root の .venv に到達する。独立プロジェクトは自前の .venv に当たる。
-- @param path string|nil  ファイル or ディレクトリパス (nil なら現在バッファ)
function M.python_venv(path)
    path = path or vim.api.nvim_buf_get_name(0)
    -- activate 済み env が最優先
    local venv = vim.env.VIRTUAL_ENV
    if venv and vim.fn.executable(venv .. "/bin/python") == 1 then return venv end
    if not path or path == "" then return nil end

    -- 探索起点: path がディレクトリならそのもの、ファイルなら親ディレクトリ
    local start = vim.fn.isdirectory(path) == 1 and path or vim.fs.dirname(path)

    local function has_venv(dir)
        for _, name in ipairs({ ".venv", "venv" }) do
            local cand = dir .. "/" .. name
            if vim.fn.executable(cand .. "/bin/python") == 1 then return cand end
        end
    end

    local hit = has_venv(start)
    if hit then return hit end
    for d in vim.fs.parents(start) do
        hit = has_venv(d)
        if hit then return hit end
    end
    return nil
end

-- pyproject.toml 1 ファイル分の型チェッカ宣言を読む。
-- 戻り値: "ty" | "pyright" | nil (どちらの宣言も無い / ファイルが無い)
-- [tool.ty] / [tool.ty.*] / [[tool.ty.*]] を拾い、[tool.typing] 等の誤爆は避ける。
-- [tool.ty] と [tool.pyright] が両方あれば既定の "pyright" を採る。
local function read_diag_owner(dir)
    local pp = dir .. "/pyproject.toml"
    if vim.fn.filereadable(pp) == 0 then return nil end
    local has_ty, has_pyright = false, false
    for _, line in ipairs(vim.fn.readfile(pp)) do
        local s = line:gsub("^%s+", "") -- 行頭の字下げを除去 (コメント # は ^%[ に当たらない)
        if s:match("^%[%[?tool%.ty[%]%.]") then has_ty = true end
        if s:match("^%[%[?tool%.pyright[%]%.]") then has_pyright = true end
    end
    if has_pyright then return "pyright" end
    if has_ty then return "ty" end
    return nil
end

-- 判定結果のキャッシュ (起点ディレクトリ単位、セッション中有効)。
-- 判定材料は committed な pyproject なのでセッション中の変化は考慮しない。
local diag_owner_cache = {}

-- プロジェクトが宣言する Python 型チェッカ (診断の主担当) を pyproject.toml から判定する。
-- root (通常は LSP の root_dir = 最寄り pyproject のディレクトリ) から上方向に探索し、
-- 最初に [tool.ty] / [tool.pyright] を宣言している pyproject の宣言を採る。
-- uv ワークスペースで member に宣言が無くても workspace root の宣言に到達する。
-- どこにも宣言が無ければ既定の "pyright"。
-- 判定材料は committed な pyproject なので、どの gwq worktree でも同じ結果になる。
-- @param root string|nil  判定の起点ディレクトリ (通常 LSP root_dir)
-- @return string  "ty" | "pyright"
function M.python_diag_owner(root)
    if not root then return "pyright" end
    local cached = diag_owner_cache[root]
    if cached then return cached end
    local owner = read_diag_owner(root)
    if not owner then
        for dir in vim.fs.parents(root) do
            owner = read_diag_owner(dir)
            if owner then break end
        end
    end
    owner = owner or "pyright"
    diag_owner_cache[root] = owner
    return owner
end

-- 通知済みフラグ (セッション中 同じツールに対しては 1 回だけ通知)
local notified = {}

-- 指定したツールが PATH 上に無いことを mise install ヒント付きで通知
function M.notify_missing(name, mise_hint)
    if notified[name] then return end
    notified[name] = true
    local msg =
        string.format("[dotfiles] %s not found on PATH.\n  Install: mise use -g %s\n  Status:  :DotfilesStatus", name, mise_hint or ("<unknown>:" .. name))
    vim.notify(msg, vim.log.levels.WARN)
end

-- ツール名から実体パスを解決する
-- @param name string             バイナリ名 (例: "vtsls", "ruff")
-- @param project_resolver string|nil  "node" | "python" | nil
-- @param mise_hint string        不在時に通知する mise spec
-- @return string|nil  絶対パス or PATH 上のバイナリ名 (見つからなければ nil)
function M.resolve(name, project_resolver, mise_hint, path)
    if project_resolver == "node" then
        local bin = M.node_bin(name, path)
        if bin then return bin end
    elseif project_resolver == "python" then
        local bin = M.python_bin(name, path)
        if bin then return bin end
    end
    if vim.fn.executable(name) == 1 then return name end
    M.notify_missing(name, mise_hint)
    return nil
end

-- 全 LSP/tool の解決状況を返す (:DotfilesStatus 用)
-- @param specs table  { [name] = { bin = string, mise_hint = string, project_resolver = string|nil } }
-- @return table  { [name] = { found = bool, path = string|nil, source = "project"|"global"|nil, mise_hint = string } }
-- name はテーブルキー (例: "lua_ls") なので実バイナリ名と一致しないことがある。
-- 解決と executable() チェックは必ず spec.bin で行う (name フォールバックは bin 未指定時のみ)
function M.status(specs, path)
    local result = {}
    for name, spec in pairs(specs) do
        local bin = spec.bin or name
        local project_path
        if spec.project_resolver == "node" then
            project_path = M.node_bin(bin, path)
        elseif spec.project_resolver == "python" then
            project_path = M.python_bin(bin, path)
        end
        if project_path then
            result[name] = { found = true, path = project_path, source = "project", mise_hint = spec.mise_hint }
        elseif vim.fn.executable(bin) == 1 then
            result[name] = { found = true, path = bin, source = "global", mise_hint = spec.mise_hint }
        else
            result[name] = { found = false, mise_hint = spec.mise_hint }
        end
    end
    return result
end

return M
