local root = vim.fn.getcwd()
vim.opt.runtimepath:prepend(root .. "/userhome/.config/nvim")
package.path = table.concat({
    root .. "/userhome/.config/nvim/lua/?.lua",
    root .. "/userhome/.config/nvim/lua/?/init.lua",
    package.path,
}, ";")

local passed = 0

local function assert_equal(actual, expected, message)
    if not vim.deep_equal(actual, expected) then
        error(string.format("%s\nexpected: %s\nactual:   %s", message or "values differ", vim.inspect(expected), vim.inspect(actual)))
    end
end

local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if not ok then
        io.stderr:write("not ok - " .. name .. "\n" .. err .. "\n")
        vim.cmd("cquit 1")
        return
    end
    passed = passed + 1
    print("ok - " .. name)
end

local function executable(path)
    vim.fn.writefile({ "#!/bin/sh", "exit 0" }, path)
    assert((vim.uv or vim.loop).fs_chmod(path, 493))
end

test("resolver selects nearest project-local binaries", function()
    local resolver = require("lsp.resolver")
    local temp = vim.fn.tempname()
    local previous_venv = vim.env.VIRTUAL_ENV

    local ok, err = xpcall(function()
        local member = temp .. "/packages/app"
        vim.fn.mkdir(member .. "/src", "p")
        vim.fn.mkdir(temp .. "/.git", "p")
        vim.fn.mkdir(temp .. "/node_modules/.bin", "p")
        vim.fn.mkdir(member .. "/node_modules/.bin", "p")
        vim.fn.mkdir(member .. "/.venv/bin", "p")
        executable(temp .. "/node_modules/.bin/vtsls")
        executable(member .. "/node_modules/.bin/vtsls")
        executable(member .. "/.venv/bin/python")
        executable(member .. "/.venv/bin/ruff")

        vim.env.VIRTUAL_ENV = nil
        local source = member .. "/src/new-file.ts"
        assert_equal(vim.fn.executable(member .. "/node_modules/.bin/vtsls"), 1, "member fixture is executable")
        assert_equal(resolver.project_root(source), temp)
        assert_equal(resolver.node_bin("vtsls", source), member .. "/node_modules/.bin/vtsls")
        assert_equal(resolver.python_venv(source), member .. "/.venv")
        assert_equal(resolver.python_bin("ruff", source), member .. "/.venv/bin/ruff")
    end, debug.traceback)

    vim.env.VIRTUAL_ENV = previous_venv
    vim.fn.delete(temp, "rf")
    if not ok then error(err) end
end)

test("memusage は Linux で ps を起動せず /proc から子孫を集計する", function()
    if not (vim.uv or vim.loop).fs_stat("/proc/self/status") then
        print("# skip: /proc が無い")
        return
    end
    package.loaded["core.memusage"] = nil
    local memusage = require("core.memusage")
    local child = vim.system({ "sleep", "30" })
    local previous_system = vim.system
    local ok, err = xpcall(function()
        vim.system = function() error("ps を起動した") end
        local r = memusage.collect()
        assert(r.self > 0, "nvim 自身の RSS が 0")
        local row
        for _, candidate in ipairs(r.rows) do
            if candidate.pid == child.pid then row = candidate end
        end
        assert(row, "子プロセスが内訳に無い")
        assert_equal(row.args, "sleep 30")
        assert_equal(row.kind, "lsp")
        assert(row.rss > 0, "子プロセスの RSS が 0")
    end, debug.traceback)
    vim.system = previous_system
    child:kill(9)
    if not ok then error(err) end
end)

print(string.format("1..%d", passed))
