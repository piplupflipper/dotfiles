-- Debug Adapter Protocol: nvim-dap + nvim-dap-view (UI) + nvim-dap-virtual-text
-- adapter バイナリは scripts/dotfiles.sh setup で導入する方針 (mason は使わない)。
--
-- バイナリ/インタプリタ解決は LSP と同じ lsp.resolver に寄せる (ハードコードしない):
--   Python interpreter = resolver.python_venv() (uv workspace はメンバーから root .venv へ到達)
--   debugpy-adapter    = uv tool の隔離バイナリを PATH 解決 (各 venv に debugpy 不要)
--   node               = プロジェクトの .node-version を mise で明示解決 (mise は idiomatic
--                        file を既定で読まず global latest を返すため。無ければ PATH の node)
--   tsx                = resolver 経由 (project node_modules → PATH(mise shim)) → 無ければ notify
--   js-debug entry     = setup 導入物を存在確認し、不在は notify
--
-- 依存プラグイン (dap-view / dap-virtual-text) は dependencies に inline で定義する。
-- 別 spec として登録すると lazy-load トリガを持たない関係で eager load され、
-- dap-virtual-text 経由で nvim-dap の config が走ったタイミングで dap-view が
-- 並行ロード中になり Lua の require が "loop or previous error" を返すため。

-- ---- バイナリ/インタプリタ解決ヘルパ (lsp.resolver 再利用) --------------------

-- デバッグ対象 Python の interpreter を返す (uv workspace 対応)。
-- ファイルから最寄り (祖先の) .venv を探索し、その python。無ければ PATH python3。
-- これにより uv workspace のメンバー (自前 .venv 無し) でも root の .venv を掴む。
local function python_path(fname)
    local resolver = require("lsp.resolver")
    local venv = resolver.python_venv(fname)
    if venv and vim.fn.executable(venv .. "/bin/python") == 1 then
        return venv .. "/bin/python"
    end
    return vim.fn.exepath("python3") ~= "" and "python3" or "python"
end

-- デバッグ時の cwd を返す (workspace root 優先 → project root → getcwd)
local function project_cwd(fname)
    local resolver = require("lsp.resolver")
    local venv = resolver.python_venv(fname)
    if venv then return vim.fs.dirname(venv) end
    return resolver.project_root(fname) or vim.fn.getcwd()
end

-- node を返す。プロジェクトに .node-version があれば mise でそのバージョンを解決する
-- (mise は .node-version を既定で尊重しないため明示解決。素の PATH だと global latest を
--  掴み、Node 22 固定のリポで非互換になる)。.node-version 無し or 解決失敗は PATH の node。
local function node_path(fname)
    local resolver = require("lsp.resolver")
    local root = resolver.project_root(fname)
    local nv = root and (root .. "/.node-version")
    if nv and vim.fn.filereadable(nv) == 1 then
        local ver = vim.trim((vim.fn.readfile(nv)[1]) or "")
        if ver ~= "" then
            local dir = vim.trim(vim.fn.system({ "mise", "where", "node@" .. ver }))
            if vim.v.shell_error == 0 and dir ~= "" and vim.fn.executable(dir .. "/bin/node") == 1 then
                return dir .. "/bin/node"
            end
        end
    end
    return vim.fn.exepath("node") ~= "" and vim.fn.exepath("node") or "node"
end

-- tsx シム (PATH(mise shim) or project node_modules/.bin)。フォールバック用。
-- 注意: シムは mise global の node で走るため .node-version に追従しない (下の tsx_cli を優先)。
local function tsx_path()
    local resolver = require("lsp.resolver")
    return resolver.resolve("tsx", "node", "npm:tsx") or "tsx"
end

-- TS を .node-version の node で実行するための tsx CLI (dist/cli.mjs) を返す。
-- vscode-js-debug に runtimeExecutable=node(22) + runtimeArgs={cli} を渡すと、tsx シム経由
-- (mise global node=別バージョン) を避けて node_path() の node で TS を走らせられる。
-- project node_modules → mise global npm:tsx の順。見つからなければ nil (呼び側はシムへ)。
local _mise_tsx_cli = nil -- nil=未探索 / false=無し / string=path (mise global は不変なのでキャッシュ)
local function mise_tsx_cli()
    if _mise_tsx_cli ~= nil then return _mise_tsx_cli or nil end
    local dir = vim.trim(vim.fn.system({ "mise", "where", "npm:tsx" }))
    local p = (vim.v.shell_error == 0 and dir ~= "") and (dir .. "/lib/node_modules/tsx/dist/cli.mjs") or nil
    _mise_tsx_cli = (p and vim.fn.filereadable(p) == 1) and p or false
    return _mise_tsx_cli or nil
end
local function tsx_cli(fname)
    local resolver = require("lsp.resolver")
    local root = resolver.project_root(fname)
    if root then
        local p = root .. "/node_modules/tsx/dist/cli.mjs"
        if vim.fn.filereadable(p) == 1 then return p end
    end
    return mise_tsx_cli()
end

-- vscode-js-debug の dapDebugServer.js。存在しなければ notify して nil を返す。
local function js_debug_entry()
    local resolver = require("lsp.resolver")
    local p = vim.fn.expand("~/.local/share/vscode-js-debug/js-debug/src/dapDebugServer.js")
    if vim.fn.filereadable(p) == 1 then return p end
    resolver.notify_missing("vscode-js-debug", "dotfiles.sh setup (install_dap_adapters)")
    return nil
end

-- ---- signs / keymaps ---------------------------------------------------------

-- DAP キーヘルプ (<leader>d?)。<leader>l? の DAP 版。
-- グローバルの "DAP:" desc キーは core/keyhelp.lua で動的収集する (キーの足し引きに
-- 自動追従)。dap-view ペイン内のキーはプラグイン側の定義 (desc に前置詞が無い) なので
-- 静的ブロックで要約し、詳細はペイン内の g? (dap-view 内蔵ヘルプ) へ誘導する。
local function show_dap_help()
    local keyhelp = require("core.keyhelp")

    local lines = { "# DAP キーヘルプ", "", "## キーマップ (グローバル / 動的)" }
    local rows = keyhelp.keymap_rows({ "DAP:" }, { global = true, bufnr = vim.api.nvim_get_current_buf() })
    if #rows == 0 then
        lines[#lines + 1] = "  (DAP キーは見つかりません)"
    else
        vim.list_extend(lines, rows)
    end

    vim.list_extend(lines, {
        "",
        "## dap-view ペイン内 (フォーカス時)",
        "  <Tab> / <S-Tab>  section 切替 (]v / [v、先頭/末尾は [V / ]V)",
        "  g?               dap-view 内蔵ヘルプ (ペイン毎の詳細キー一覧)",
        "  <CR>             scopes/watches: 変数の展開 / 折りたたみ",
        "  s / c            scopes/watches: 値を設定 / (watches) 値をコピー",
        "  a / i / e / d    watches: 式を追加 / 挿入 / 編集 / 削除",
        "",
        "## REPL (repl section)",
        "  i → 式 <CR>      式を評価 (補完はデバッグセッション由来 / blink)",
        "  [[ / ]]          前 / 次のプロンプト行へ移動",
        "  <up> / <down>    (insert 中) 入力履歴",
    })

    -- セッション状態 (<leader>l? の「アタッチ中のクライアント」に相当する動的部)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## セッション"
    local session = require("dap").session()
    if not session then
        lines[#lines + 1] = "  (なし)"
    else
        local cfg = session.config or {}
        local state = session.stopped_thread_id
            and ("stopped (thread " .. session.stopped_thread_id .. ")") or "running"
        lines[#lines + 1] = string.format("  %s [%s] %s", cfg.name or "?", cfg.type or "?", state)
    end
    local bp_count = 0
    for _, list in pairs(require("dap.breakpoints").get()) do
        bp_count = bp_count + #list
    end
    lines[#lines + 1] = "  breakpoints: " .. bp_count .. " 件"

    lines[#lines + 1] = ""
    lines[#lines + 1] = "q / <Esc> で閉じる"

    keyhelp.open_float(lines, " DAP help ")
end

local function setup_signs()
    vim.fn.sign_define("DapBreakpoint",          { text = "●", texthl = "DiagnosticError", linehl = "", numhl = "" })
    vim.fn.sign_define("DapBreakpointCondition", { text = "◆", texthl = "DiagnosticWarn",  linehl = "", numhl = "" })
    vim.fn.sign_define("DapBreakpointRejected",  { text = "✖", texthl = "DiagnosticError", linehl = "", numhl = "" })
    vim.fn.sign_define("DapLogPoint",            { text = "◆", texthl = "DiagnosticHint",  linehl = "", numhl = "" })
    vim.fn.sign_define("DapStopped",             { text = "▶", texthl = "DiagnosticInfo",  linehl = "Visual", numhl = "" })
end

local function setup_keymaps()
    local dap = require("dap")
    local function nmap(lhs, fn, desc)
        vim.keymap.set("n", lhs, fn, { silent = true, desc = desc })
    end
    local function mirror(vscode_lhs, leader_lhs, fn, desc)
        nmap(vscode_lhs, fn, desc)
        nmap(leader_lhs, fn, desc)
    end

    mirror("<F5>",       "<leader>dc", dap.continue,          "DAP: continue / start")
    mirror("<F6>",       "<leader>dp", dap.pause,             "DAP: pause")
    mirror("<S-F5>",     "<leader>dt", dap.terminate,         "DAP: terminate")
    mirror("<C-S-F5>",   "<leader>dr", dap.restart,           "DAP: restart")
    mirror("<F9>",       "<leader>db", dap.toggle_breakpoint, "DAP: toggle breakpoint")
    mirror("<F10>",      "<leader>dn", dap.step_over,         "DAP: step over")
    mirror("<F11>",      "<leader>di", dap.step_into,         "DAP: step into")
    mirror("<S-F11>",    "<leader>do", dap.step_out,          "DAP: step out")
    nmap("<leader>dB", function() dap.set_breakpoint(vim.fn.input("Breakpoint condition: ")) end, "DAP: conditional breakpoint")
    nmap("<leader>dX", function()
        dap.clear_breakpoints()
        vim.notify("すべてのブレークポイントを解除しました", vim.log.levels.INFO)
    end, "DAP: clear all breakpoints")
    nmap("<leader>dl", dap.run_last, "DAP: run last")
    nmap("<leader>du", function() require("dap-view").toggle() end, "DAP: toggle UI")
    nmap("<leader>d?", show_dap_help, "DAP: キーヘルプ (float)")
end

-- ---- adapter / configurations ------------------------------------------------

local function setup_python(dap)
    local resolver = require("lsp.resolver")
    -- adapter は uv tool の隔離 debugpy-adapter を使う (各 venv に debugpy 不要)。
    -- debuggee の interpreter は launch config の `python` = python_path() で明示する。
    dap.adapters.python = {
        type = "executable",
        command = resolver.resolve("debugpy-adapter", nil, "uv tool install debugpy") or "debugpy-adapter",
    }
    -- VSCode の launch.json は type="debugpy" を使う。nvim-dap は
    -- .vscode/launch.json を自動で configurations に取り込むが、adapter は type 名で
    -- 引くため、エイリアスを張って launch.json の構成をそのまま選択可能にする。
    dap.adapters.debugpy = dap.adapters.python

    -- 全 Python config 共通のベース (cwd/python は launch 時にバッファから動的解決)
    local function base(name, extra)
        local c = {
            type = "python",
            request = "launch",
            name = name,
            console = "integratedTerminal",
            cwd = function() return project_cwd(vim.api.nvim_buf_get_name(0)) end,
            python = function() return python_path(vim.api.nvim_buf_get_name(0)) end,
        }
        return vim.tbl_extend("force", c, extra or {})
    end

    dap.configurations.python = {
        base("Launch current file", { program = "${file}" }),
        base("Launch current file (with args)", {
            program = "${file}",
            args = function()
                return vim.split(vim.fn.input("Args: "), " ", { trimempty = true })
            end,
        }),
        -- pytest: module 実行。debuggee python = venv なので pytest/依存が解決できる
        base("pytest: current file", {
            module = "pytest",
            args = { "-s", "${file}" },
        }),
        base("pytest: current file (prompt -k)", {
            module = "pytest",
            args = function()
                local a = { "-s", "${file}" }
                local k = vim.fn.input("pytest -k: ")
                if k ~= "" then
                    table.insert(a, "-k")
                    table.insert(a, k)
                end
                return a
            end,
        }),
        -- :DapScratch (core/dap_scratch.lua) が生成した使い捨て pytest を実行する。
        -- scratch はリポジトリ外 (~/.cache) に居るため、バッファパスからの祖先探索では
        -- venv/cwd を解決できない。ヘッダの target= (対象ファイル絶対パス) を起点に
        -- 解決し直し、プロジェクトの pytest ini 設定 (asyncio_mode 等) は
        -- -c <root>/pyproject.toml で効かせる (conftest.py は rootdir 外のため対象外)。
        {
            type = "python",
            request = "launch",
            name = "pytest: dap-scratch",
            console = "integratedTerminal",
            module = "pytest",
            args = function()
                local a = { "-s", vim.api.nvim_buf_get_name(0) }
                local target = require("core.dap_scratch").target_of(0)
                local root = target and require("lsp.resolver").project_root(target)
                local ini = root and (root .. "/pyproject.toml")
                if ini and vim.fn.filereadable(ini) == 1 then
                    vim.list_extend(a, { "-c", ini })
                end
                return a
            end,
            cwd = function()
                local target = require("core.dap_scratch").target_of(0)
                return project_cwd(target or vim.api.nvim_buf_get_name(0))
            end,
            python = function()
                local target = require("core.dap_scratch").target_of(0)
                return python_path(target or vim.api.nvim_buf_get_name(0))
            end,
        },
        -- 任意 module の -m 実行。パッケージ内モジュールは相対 import (from .config import ...)
        -- を持つため program="${file}" の直実行では ImportError になる。daemon 系
        -- (python -m pkg.worker) や uvicorn のような CLI エントリもこの構成で起動する
        base("Launch module (-m, prompt)", {
            module = function() return vim.fn.input("Module (-m): ") end,
            args = function()
                return vim.split(vim.fn.input("Args: "), " ", { trimempty = true })
            end,
        }),
        -- debugpy --listen している別プロセス (コンテナ等) へ attach する。base() は
        -- request=launch なので使わない (interpreter も debuggee 側が持つ)。
        -- connect / pathMappings はテーブルごと関数で返し、値の遅延解決を launch 系と揃える
        -- (nvim-dap の変数展開はネストも辿るが、トップレベル関数の方が評価順が自明)。
        -- ソースは bind mount 前提で localRoot(=project root) と remoteRoot を対応づける
        {
            type = "python",
            request = "attach",
            name = "Attach to debugpy (remote, prompt port)",
            -- ライブラリ内 (site-packages) でも止めたいので既定の true にしない
            justMyCode = false,
            connect = function()
                return {
                    host = "127.0.0.1",
                    port = tonumber(vim.fn.input("debugpy port: ")) or 5678,
                }
            end,
            pathMappings = function()
                return {
                    {
                        localRoot = project_cwd(vim.api.nvim_buf_get_name(0)),
                        remoteRoot = vim.fn.input("remoteRoot: ", "/app"),
                    },
                }
            end,
        },
    }
end

local function setup_js(dap)
    local entry = js_debug_entry()

    -- pwa-node / pwa-chrome は同一の dapDebugServer が type で捌く。adapter を関数形に
    -- して node をセッション毎に解決する (プロジェクトの .node-version に追従)。
    local function server_adapter(cb, _)
        cb({
            type = "server",
            host = "127.0.0.1",
            port = "${port}",
            executable = {
                command = node_path(vim.api.nvim_buf_get_name(0)),
                args = { entry, "${port}" },
            },
        })
    end
    dap.adapters["pwa-node"] = server_adapter
    dap.adapters["pwa-chrome"] = server_adapter

    -- node --inspect / Chrome CDP への attach 系 (全 JS/TS filetype で共通)
    local function attach_configs()
        return {
            {
                type = "pwa-node",
                request = "attach",
                name = "Attach to process (pick)",
                processId = require("dap.utils").pick_process,
                cwd = "${workspaceFolder}",
                sourceMaps = true,
            },
            {
                type = "pwa-node",
                request = "attach",
                name = "Attach to Next.js dev server :9229",
                -- 事前に host で: NODE_OPTIONS=--inspect npm run dev -w <workspace>
                -- (console 起動は make 管理外の host dev。Next は node --inspect で 9229 を開く)
                port = 9229,
                cwd = "${workspaceFolder}",
                sourceMaps = true,
                resolveSourceMapLocations = { "${workspaceFolder}/**", "!**/node_modules/**" },
                skipFiles = { "<node_internals>/**" },
            },
            {
                type = "pwa-chrome",
                request = "attach",
                name = "Attach to Chrome :9222 (browser / SSH-forwarded)",
                -- この鯖に Chrome は無い。chrome-cdp-debug の SSH 転送で Windows Chrome の
                -- --remote-debugging-port=9222 を localhost:9222 へ通してから attach する
                port = 9222,
                webRoot = "${workspaceFolder}",
                sourceMaps = true,
            },
        }
    end

    for _, lang in ipairs({ "javascript", "javascriptreact", "typescript", "typescriptreact" }) do
        local is_ts = (lang == "typescript" or lang == "typescriptreact")
        local launch = {
            type = "pwa-node",
            request = "launch",
            name = is_ts and "Launch current file (tsx)" or "Launch current file (node)",
            program = "${file}",
            cwd = "${workspaceFolder}",
            sourceMaps = true,
            skipFiles = { "<node_internals>/**" },
        }
        if is_ts then
            -- TS は node(.node-version) + tsx CLI で実行し、tsx シムの node バージョン引きずりを
            -- 回避する。cli 解決不可なら tsx シムへフォールバック (その場合 node は mise global)。
            launch.runtimeExecutable = function()
                local f = vim.api.nvim_buf_get_name(0)
                return tsx_cli(f) and node_path(f) or tsx_path()
            end
            launch.runtimeArgs = function()
                local cli = tsx_cli(vim.api.nvim_buf_get_name(0))
                return cli and { cli } or {}
            end
        else
            -- JS は node 直 (.node-version の node)
            launch.runtimeExecutable = function() return node_path(vim.api.nvim_buf_get_name(0)) end
        end
        local configs = { launch }
        for _, c in ipairs(attach_configs()) do
            table.insert(configs, c)
        end
        dap.configurations[lang] = configs
    end
end

return {
    {
        "mfussenegger/nvim-dap",
        cond = not vim.g.vscode, -- デバッガは vscode 内蔵
        dependencies = {
            {
                "igorlfs/nvim-dap-view",
                opts = {
                    winbar = {
                        show = true,
                        sections = { "watches", "scopes", "exceptions", "breakpoints", "threads", "repl", "console" },
                        default_section = "scopes",
                    },
                    -- 下ペイン (main/repl/console いずれも) フォーカス中の section 切替。
                    -- 既定の ]v / [v に Tab / S-Tab を追加 (buffer-local な normal mode map
                    -- のため、挿入モード補完や他バッファの <C-i> ジャンプとは干渉しない)
                    keymaps = {
                        base = {
                            next_view = { "]v", "<Tab>" },
                            prev_view = { "[v", "<S-Tab>" },
                        },
                    },
                },
            },
            {
                "theHamsta/nvim-dap-virtual-text",
                opts = {
                    virt_text_pos = "eol",
                    commented = true,
                },
            },
        },
        -- キー押下で初めてロード (起動時コストを払わない)
        keys = {
            { "<F5>",        desc = "DAP: continue / start" },
            { "<F6>",        desc = "DAP: pause" },
            { "<S-F5>",      desc = "DAP: terminate" },
            { "<C-S-F5>",    desc = "DAP: restart" },
            { "<F9>",        desc = "DAP: toggle breakpoint" },
            { "<F10>",       desc = "DAP: step over" },
            { "<F11>",       desc = "DAP: step into" },
            { "<S-F11>",     desc = "DAP: step out" },
            { "<leader>dc",  desc = "DAP: continue / start" },
            { "<leader>dp",  desc = "DAP: pause" },
            { "<leader>dt",  desc = "DAP: terminate" },
            { "<leader>dr",  desc = "DAP: restart" },
            { "<leader>db",  desc = "DAP: toggle breakpoint" },
            { "<leader>dn",  desc = "DAP: step over" },
            { "<leader>di",  desc = "DAP: step into" },
            { "<leader>do",  desc = "DAP: step out" },
            { "<leader>dB",  desc = "DAP: conditional breakpoint" },
            { "<leader>dX",  desc = "DAP: clear all breakpoints" },
            { "<leader>dl",  desc = "DAP: run last" },
            { "<leader>du",  desc = "DAP: toggle UI" },
            { "<leader>d?",  desc = "DAP: key help" },
        },
        config = function()
            setup_signs()
            setup_keymaps()

            local dap = require("dap")

            -- セッション開始/終了で UI を自動 open/close
            local view = require("dap-view")
            dap.listeners.before.attach["dap-view"]          = function() view.open() end
            dap.listeners.before.launch["dap-view"]          = function() view.open() end
            dap.listeners.before.event_terminated["dap-view"] = function() view.close() end
            dap.listeners.before.event_exited["dap-view"]     = function() view.close() end

            setup_python(dap)
            setup_js(dap)

            -- overlay (dotfiles.sh link が別リポジトリから配置するファイル) が lua/overlay/dap.lua を
            -- 置いていれば、その setup(dap) で構成を足す
            if vim.uv.fs_stat(vim.fn.stdpath("config") .. "/lua/overlay/dap.lua") then
                require("overlay.dap").setup(dap)
            end
        end,
    },
}
