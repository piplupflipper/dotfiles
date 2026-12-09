-- nvim と、nvim が起動した子孫プロセスのメモリ使用量 (RSS)。
--   - status(): lualine 用の短い文字列 ("nvim 56M · LSP 390M")
--   - :MemUsage: プロセスごとの内訳を popup で表示
--
-- nvim 0.12 は LSP client の pid を公開しないので、nvim を根にプロセスツリーをたどって
-- 子孫を集める。:terminal のシェル (とその子) は LSP ではないので「LSP」の合計から外し、
-- 内訳では term として分けて出す。それ以外の子孫 (LSP サーバ、短命な git / rg など) は
-- LSP に数える。
-- RSS は共有ライブラリを重複して数えるため、PSS より少し大きい値になる。
--
-- Linux では /proc から nvim の子孫だけを読む。`ps -A` で全プロセスの出力を 5 秒ごとに
-- Lua の文字列にすると、プロセスの多いホストでは 1 回 100KB を超え、作っては捨てる
-- 繰り返しで LuaJIT のヒープが断片化して nvim が GB 単位に膨らむ。
-- /proc の無い macOS では `ps -A -o pid=,ppid=,rss=,args=` で集計する。
local M = {}

local INTERVAL_MS = 5000

local cache = nil -- 直近の status() 文字列
local timer = nil
local running = false

local PS_CMD = { "ps", "-A", "-o", "pid=,ppid=,rss=,args=" }
local PS_ARGS = table.concat(PS_CMD, " ")

-- 子の一覧を返す /proc/<pid>/task/<tid>/children は Linux 3.5 以降で読める
local HAS_PROC = vim.uv.fs_stat("/proc/self/task/" .. vim.uv.os_getpid() .. "/children") ~= nil

local function read_file(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

-- /proc から読むプロセス情報。children(pid) は子の pid の配列、info(pid) は { rss, args } を返す
local proc_source = {}

function proc_source.children(pid)
    local result = {}
    local dir = vim.uv.fs_scandir("/proc/" .. pid .. "/task")
    if not dir then return result end
    while true do
        local tid = vim.uv.fs_scandir_next(dir)
        if not tid then break end
        local data = read_file("/proc/" .. pid .. "/task/" .. tid .. "/children") or ""
        for child in data:gmatch("%d+") do
            table.insert(result, tonumber(child))
        end
    end
    return result
end

function proc_source.info(pid)
    local status = read_file("/proc/" .. pid .. "/status")
    if not status then return nil end
    -- カーネルスレッドとゾンビには VmRSS が無い
    local rss = tonumber(status:match("\nVmRSS:%s*(%d+)")) or 0
    local args = (read_file("/proc/" .. pid .. "/cmdline") or ""):gsub("%z+$", ""):gsub("%z", " ")
    if args == "" then
        args = "[" .. (status:match("^Name:%s*([^\n]*)") or "?") .. "]"
    end
    return { rss = rss, args = args }
end

-- ps の出力を proc_source と同じ形 (children と info) に変換する
local function ps_source(stdout)
    local procs = {}
    for line in stdout:gmatch("[^\n]+") do
        local pid, ppid, rss, args = line:match("^%s*(%d+)%s+(%d+)%s+(%d+)%s*(.*)$")
        -- 集計のために起動した ps 自身は数えない
        if pid and args ~= PS_ARGS then
            procs[tonumber(pid)] = { ppid = tonumber(ppid), rss = tonumber(rss), args = args }
        end
    end
    local children = {}
    for pid, p in pairs(procs) do
        children[p.ppid] = children[p.ppid] or {}
        table.insert(children[p.ppid], pid)
    end
    return {
        children = function(pid) return children[pid] or {} end,
        info = function(pid) return procs[pid] end,
    }
end

-- :terminal バッファのジョブ pid の集合
local function terminal_pids()
    local pids = {}
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.bo[buf].buftype == "terminal" then
            local ok, pid = pcall(vim.fn.jobpid, vim.bo[buf].channel)
            if ok and pid > 0 then pids[pid] = true end
        end
    end
    return pids
end

-- nvim を根に子孫を集計する。source は proc_source か ps_source の戻り値。
-- 戻り値: { self = rss_kb, lsp = rss_kb, term = rss_kb, rows = { {pid, rss, args, kind}, ... } }
local function collect(source)
    local root = vim.fn.getpid()
    local term = terminal_pids()
    local me = source.info(root)
    local result = { self = me and me.rss or 0, lsp = 0, term = 0, rows = {} }

    local function walk(pid, kind)
        for _, child in ipairs(source.children(pid)) do
            local k = (kind == "term" or term[child]) and "term" or "lsp"
            -- 子の一覧を読んだあとに終了したプロセスは飛ばす
            local p = source.info(child)
            if p then
                result[k] = result[k] + p.rss
                table.insert(result.rows, { pid = child, rss = p.rss, args = p.args, kind = k })
                walk(child, k)
            end
        end
    end
    walk(root, "lsp")
    table.sort(result.rows, function(a, b) return a.rss > b.rss end)
    return result
end

local function fmt(kb)
    local mb = kb / 1024
    if mb >= 1024 then return string.format("%.1fG", mb / 1024) end
    return string.format("%dM", math.floor(mb + 0.5))
end

local function summary(r)
    return string.format("nvim %s · LSP %s", fmt(r.self), fmt(r.lsp))
end

local function refresh()
    if HAS_PROC then
        -- 読むのは nvim の子孫の数ファイルだけなので、メインループで同期に読む
        cache = summary(collect(proc_source))
        return
    end
    if running then return end
    running = true
    vim.system(PS_CMD, { text = true }, function(out)
        running = false
        if out.code ~= 0 then return end
        -- terminal_pids / getpid は API を呼ぶのでメインループへ戻す
        vim.schedule(function()
            cache = summary(collect(ps_source(out.stdout)))
        end)
    end)
end

-- lualine から描画のたびに呼ばれる。初回呼び出しで定期取得を始め、以後はキャッシュを返す
-- (描画ごとに ps を起動しない)。
function M.status()
    if not timer then
        timer = vim.uv.new_timer()
        timer:start(0, INTERVAL_MS, vim.schedule_wrap(refresh))
    end
    return cache or ""
end

-- 集計結果を返す。HAS_PROC が偽なら ps を待つ。ps が失敗したら nil
function M.collect()
    if HAS_PROC then return collect(proc_source) end
    local out = vim.system(PS_CMD, { text = true }):wait()
    if out.code ~= 0 then return nil end
    return collect(ps_source(out.stdout))
end

function M.show()
    local r = M.collect()
    if not r then
        vim.notify("MemUsage: ps の実行に失敗しました", vim.log.levels.ERROR)
        return
    end

    local lines = {
        string.format("合計 %s  (nvim %s / LSP %s / term %s)",
            fmt(r.self + r.lsp + r.term), fmt(r.self), fmt(r.lsp), fmt(r.term)),
        "",
        string.format("%8s  %6s  %-4s  %s", "PID", "RSS", "KIND", "COMMAND"),
        string.format("%8d  %6s  %-4s  %s", vim.fn.getpid(), fmt(r.self), "nvim", "(この nvim)"),
    }
    for _, row in ipairs(r.rows) do
        table.insert(lines, string.format("%8d  %6s  %-4s  %s", row.pid, fmt(row.rss), row.kind, row.args))
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.api.nvim_set_option_value("modifiable", false, { buf = buf })
    vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })

    local ui = vim.api.nvim_list_uis()[1] or { width = 120, height = 40 }
    local width = math.min(120, math.floor(ui.width * 0.9))
    local height = math.min(#lines, math.floor(ui.height * 0.8))
    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        width = width,
        height = height,
        row = math.floor((ui.height - height) / 2),
        col = math.floor((ui.width - width) / 2),
        style = "minimal",
        border = vim.o.winborder,
        title = " Memory Usage (RSS) ",
        title_pos = "center",
    })
    vim.api.nvim_set_option_value("winhighlight", "Normal:NormalFloat,FloatBorder:FloatBorder", { win = win })
    vim.api.nvim_set_option_value("wrap", false, { win = win })

    local function close()
        if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
    end
    vim.keymap.set("n", "q", close, { buffer = buf, silent = true, desc = "Close memusage" })
    vim.keymap.set("n", "<Esc>", close, { buffer = buf, silent = true, desc = "Close memusage" })
end

vim.api.nvim_create_user_command("MemUsage", function() M.show() end, {
    desc = "nvim と子プロセス (LSP 等) のメモリ使用量の内訳",
})

return M
