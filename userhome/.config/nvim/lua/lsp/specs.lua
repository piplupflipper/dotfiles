-- LSP / formatter のメタデータ集約
-- 設計判断:
--   - bin は LSP 起動バイナリ名、cmd_args は引数 (resolver.resolve で実体パス解決後に合成)
--   - root_markers は vim.lsp.config の root_markers にそのまま渡す
--   - project_resolver は「プロジェクト依存 bin を優先する種類」(TS=node, Python=python)
--   - mise_hint は不在時に :DotfilesStatus / vim.notify で表示する install ヒント
--   - settings は LSP 固有の workspace settings (nil なら指定なし)

local M = {}

-- LSP サーバ定義
-- key は vim.lsp.config(<key>, ...) で使う論理名
M.servers = {
    vtsls = {
        bin = "vtsls",
        cmd_args = { "--stdio" },
        filetypes = {
            "javascript", "javascriptreact", "javascript.jsx",
            "typescript", "typescriptreact", "typescript.tsx",
        },
        root_markers = { "package.json", "tsconfig.json", "jsconfig.json", ".git" },
        project_resolver = "node",
        mise_hint = "npm:@vtsls/language-server@latest",
    },

    -- biome: lint / format / import organize (TS の型解析は vtsls 側で担当)
    -- nvim-lspconfig 提供の lsp/biome.lua は workspace_required=true なので、
    -- biome.json が無いプロジェクトでは attach されない (conform 経由は別途動く)
    biome = {
        bin = "biome",
        cmd_args = { "lsp-proxy" },
        filetypes = {
            "javascript", "javascriptreact",
            "typescript", "typescriptreact",
            "json", "jsonc",
            "css", "graphql",
        },
        root_markers = { "biome.json", "biome.jsonc", ".git" },
        project_resolver = "node",
        mise_hint = "aqua:biomejs/biome@latest",
    },

    -- pyright: 型チェック主担当 (既定)
    -- venv の解決は settings.python.pythonPath (絶対パス) のみ有効。
    -- LSP settings 経由の venvPath/venv は pyright langserver が無視するため使わない。
    -- pythonPath は lspconfig.lua の before_init が python_venv() の結果を動的注入する
    -- (uv ワークスペースでもメンバーから root の .venv を自動解決)。
    -- import 整理は ruff に譲る (disableOrganizeImports=true)
    -- gate_by_diag_owner: プロジェクトが ty 主担当 (pyproject に [tool.ty]・pyright 設定
    -- 無し) を宣言している場合は attach しない (root_dir が nil を返す)。診断も hover も
    -- 出さず、その種のリポは ty に主担当を明け渡す。既定 (それ以外の全リポ) は pyright。
    pyright = {
        bin = "pyright-langserver",
        cmd_args = { "--stdio" },
        filetypes = { "python" },
        root_markers = { "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", "Pipfile", ".git" },
        project_resolver = "python",
        mise_hint = "npm:pyright@latest",
        inject_python_path = true, -- lspconfig.lua が before_init で pythonPath を動的注入
        gate_by_diag_owner = "pyright", -- python_diag_owner == "pyright" のプロジェクトのみ attach
        settings = {
            python = {
                analysis = {
                    typeCheckingMode = "standard",
                    autoSearchPaths = true,
                    useLibraryCodeForTypes = true,
                    diagnosticMode = "openFilesOnly",
                },
            },
            pyright = {
                disableOrganizeImports = true,
            },
        },
    },

    -- ty: astral 製の Python 型チェッカ (beta)。
    -- gate_by_diag_owner: プロジェクトが ty 主担当 (pyproject に [tool.ty]・pyright 設定
    -- 無し) を宣言しているリポにだけ attach する。pyright と排他で、1 リポに型チェッカは
    -- 1 つだけ起動する。以前は pyright 主担当のリポにも診断を捨てた補助 LSP として
    -- attach していたが、補完・hover は pyright と重複するうえ 1 プロセス 50〜100MB を
    -- 使うため止めた (2026-10-15 実測)。1.0 安定後に既定の主担当を再評価。
    -- pyproject_root_dir: root_dir を最寄りの pyproject.toml (uv ワークスペースなら
    -- member) にする。monorepo で workspace root の [tool.ty] 設定を使うと複数サービスの
    -- 同名トップレベルパッケージが衝突して tests が解決できないため、CI と同じ member
    -- 単位で ty を動かす。
    -- venv_cmd: cmd を client (root_dir) 単位に解決し、VIRTUAL_ENV を常に渡す
    -- (lspconfig.lua)。`ty server` は `ty check` と違い自分のバイナリ位置から venv を
    -- 発見しないため、venv 内の ty を起動しても member root では third-party が全滅する
    -- (2026-08-13 実測)。member root 直下に .venv は無いので、
    -- 環境の指定経路は VIRTUAL_ENV (または pyproject の environment.python) だけになる。
    -- `ty server` に --python は無い。
    ty = {
        bin = "ty",
        cmd_args = { "server" },
        filetypes = { "python" },
        root_markers = { "pyproject.toml", ".git" },
        project_resolver = "python",
        mise_hint = "ty@latest",
        pyproject_root_dir = true,
        venv_cmd = true,
        gate_by_diag_owner = "ty", -- python_diag_owner == "ty" のプロジェクトのみ attach
    },

    -- ruff: lint + format LSP。hover は pyright / ty に譲る (重複防止)
    ruff = {
        bin = "ruff",
        cmd_args = { "server" },
        filetypes = { "python" },
        root_markers = { "pyproject.toml", "ruff.toml", ".ruff.toml", ".git" },
        project_resolver = "python",
        mise_hint = "aqua:astral-sh/ruff@latest",
        on_attach = function(client, _)
            client.server_capabilities.hoverProvider = false
        end,
    },

    rust_analyzer = {
        bin = "rust-analyzer",
        filetypes = { "rust" },
        root_markers = { "Cargo.toml", "rust-project.json", ".git" },
        -- toolchain と紐付くため project_resolver 不要 (rustup が rust-toolchain.toml を尊重する)
        mise_hint = "ubi:rust-lang/rust-analyzer@latest",
    },

    clangd = {
        bin = "clangd",
        filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
        root_markers = { "compile_commands.json", "compile_flags.txt", ".clangd", ".git" },
        mise_hint = "aqua:clangd/clangd@latest",
    },

    lua_ls = {
        bin = "lua-language-server",
        filetypes = { "lua" },
        root_markers = { ".luarc.json", ".luarc.jsonc", ".stylua.toml", ".git" },
        mise_hint = "aqua:LuaLS/lua-language-server@latest",
        settings = {
            Lua = {
                runtime = { version = "LuaJIT" },
                workspace = {
                    checkThirdParty = false,
                    library = { vim.env.VIMRUNTIME },
                },
                telemetry = { enable = false },
                diagnostics = { globals = { "vim" } },
            },
        },
    },

    bashls = {
        bin = "bash-language-server",
        cmd_args = { "start" },
        filetypes = { "sh", "bash" },
        root_markers = { ".git" },
        mise_hint = "npm:bash-language-server@latest",
    },

    fish_lsp = {
        bin = "fish-lsp",
        cmd_args = { "start" },
        filetypes = { "fish" },
        root_markers = { ".git" },
        mise_hint = "npm:fish-lsp@latest",
    },

    jsonls = {
        bin = "vscode-json-language-server",
        cmd_args = { "--stdio" },
        filetypes = { "json", "jsonc" },
        root_markers = { ".git" },
        mise_hint = "npm:vscode-langservers-extracted@latest",
    },

    yamlls = {
        bin = "yaml-language-server",
        cmd_args = { "--stdio" },
        filetypes = { "yaml", "yaml.docker-compose", "yaml.gitlab" },
        root_markers = { ".git" },
        mise_hint = "npm:yaml-language-server@latest",
    },

    taplo = {
        bin = "taplo",
        cmd_args = { "lsp", "stdio" },
        filetypes = { "toml" },
        root_markers = { ".git" },
        mise_hint = "aqua:tamasfe/taplo@latest",
    },

    dockerls = {
        bin = "docker-langserver",
        cmd_args = { "--stdio" },
        filetypes = { "dockerfile" },
        root_markers = { "Dockerfile", ".git" },
        mise_hint = "npm:dockerfile-language-server-nodejs@latest",
    },
}

-- conform.nvim で使う formatter の bin メタデータ
-- key は conform formatter 名、value.bin は実バイナリ名 (PATH/プロジェクト解決対象)
M.formatters = {
    biome        = { bin = "biome",        project_resolver = "node",   mise_hint = "aqua:biomejs/biome@latest" },
    ruff_format  = { bin = "ruff",         project_resolver = "python", mise_hint = "aqua:astral-sh/ruff@latest" },
    stylua       = { bin = "stylua",       mise_hint = "aqua:JohnnyMorganz/StyLua@latest" },
    taplo        = { bin = "taplo",        mise_hint = "aqua:tamasfe/taplo@latest" },
    shfmt        = { bin = "shfmt",        mise_hint = "aqua:mvdan/sh@latest" },
    fish_indent  = { bin = "fish_indent",  mise_hint = "(bundled with fish)" },
    clang_format = { bin = "clang-format", mise_hint = "(bundled with clangd / brew install clang-format)" },
    rustfmt      = { bin = "rustfmt",      mise_hint = "(bundled with rust toolchain via rustup)" },
}

return M
