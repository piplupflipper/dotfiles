-- LSP -----------------------------------------------------
-- nvim-lspconfig v2 は lsp/<name>.lua ファイルを提供するだけ。
-- ここで vim.lsp.config で specs.lua の値を上書きし、ファイルタイプを
-- 開いたタイミングで resolver 経由でバイナリ解決 → vim.lsp.enable する。
-- バイナリ不在の場合は resolver が一度だけ vim.notify で案内する。
--
-- == アタッチの流れ (FileType 起点) ==================================
--   BufReadPre/BufNewFile で lazy がこのプラグインをロード
--     1. specs を vim.lsp.config に登録 (settings/filetypes/root_markers、
--        Python は後述の before_init / root_dir / 診断抑制フックも付与)。
--        capabilities は blink.lua の vim.lsp.config("*") が供給する。
--     2. FileType で resolver.resolve がバイナリの存在を確認
--        (プロジェクト内 .venv/bin・node_modules/.bin → PATH(mise shims))
--     3. vim.lsp.enable(name) (サーバ毎 1 回)
--     4. enable が root_dir ごとに client を起動/再利用。cmd(dispatchers, config) が
--        解決済み root_dir を基準にバイナリを再解決するため、複数リポジトリを同一
--        セッションで開いても最初のプロジェクトのローカルbinに固定されない
--
-- == Python (uv プロジェクト) の venv 解決 ===========================
-- uv ワークスペースは単一の .venv がワークスペース root にあり、各メンバーも
-- 自前の pyproject.toml を持つ。そのため LSP root が各メンバーになり root の
-- .venv を見失う。これを resolver.python_venv() が「ファイルから最寄りの .venv
-- を上方向探索」で解決する ($VIRTUAL_ENV 優先 → 祖先の .venv/venv)。
--   - ワークスペースメンバー → 親をたどって root の .venv に到達
--   - 独立プロジェクト       → 自前の .venv (未作成なら要 uv sync)
--
-- 解決した venv を各サーバへ渡す方法はサーバごとに異なる (実機検証で確定):
--   - pyright: before_init で settings.python.pythonPath に <venv>/bin/python を
--              絶対パス注入する。LSP settings の venvPath/venv は pyright
--              langserver に無視されるため使わない。root_dir は最寄り pyproject
--              のままでよい (pythonPath が効くので root に依らず解決する)。
--   - ty:      root_dir は最寄りの pyproject.toml (uv ワークスペースなら member)。
--              `ty server` は `ty check` と違いバイナリ位置から venv を発見しないので
--              (2026-08-13 実測)、cmd を関数形式にして client (root_dir) 単位に
--              bin と VIRTUAL_ENV を解決する。venv 内 ty でも VIRTUAL_ENV は必須。
--              workspace root を root_dir にすると monorepo で root の [tool.ty] が
--              使われ、サービス間の同名トップレベルパッケージ衝突で tests の import が
--              解決できないため member 単位にする。
--              ty 主担当のリポにだけ attach し、pyright とは同時に起動しない。
--   - ruff:    lint/format。venv の特別扱いは不要。
-- ====================================================================
return {
    "neovim/nvim-lspconfig",
    cond = not vim.g.vscode, -- LSP は vscode 内蔵 (二重起動を避ける)
    event = { "BufReadPre", "BufNewFile" },
    dependencies = { "saghen/blink.cmp" }, -- capabilities 設定を先に走らせる
    config = function()
        local specs = require("lsp.specs").servers
        local resolver = require("lsp.resolver")

        -- specs を vim.lsp.config に登録する。
        for name, spec in pairs(specs) do
            -- cmd closure から loop variable を安全に参照するため iteration ごとに固定する。
            local server_spec = spec
            local cfg = {}
            if spec.settings then cfg.settings = spec.settings end
            if spec.filetypes then cfg.filetypes = spec.filetypes end
            if spec.root_markers then cfg.root_markers = spec.root_markers end

            -- pyright: venv の python を絶対 pythonPath で動的注入する。
            -- (LSP settings の venvPath/venv は pyright langserver が無視するため、
            --  pythonPath が唯一効く。client=プロジェクトごとに root_dir から解決)
            if spec.inject_python_path then
                cfg.before_init = function(_, config)
                    local venv = resolver.python_venv(config.root_dir)
                    if venv then
                        config.settings = config.settings or {}
                        config.settings.python = config.settings.python or {}
                        config.settings.python.pythonPath = venv .. "/bin/python"
                    end
                end
            end

            -- pyright / ty: プロジェクトの主担当がそのサーバのときだけ attach する。
            -- pyproject が ty 主担当 (=[tool.ty] あり・[tool.pyright] 無し) を宣言していれば
            -- ty だけ、それ以外は pyright だけが client を作る (もう片方は on_dir を呼ばない)。
            -- enable は 1 回でも root_dir 関数はバッファ毎に評価されるので、リポ単位で
            -- attach/非 attach を動的に切替えられる。主担当判定は決まった root
            -- (member) を起点に python_diag_owner が上方向へ探索する (member に宣言が
            -- 無ければ workspace root の宣言に到達する)。
            local function gate(on_dir, root)
                local want = spec.gate_by_diag_owner
                if not want then return on_dir(root) end
                if root and resolver.python_diag_owner(root) == want then on_dir(root) end
            end
            if spec.gate_by_diag_owner then
                local markers = spec.root_markers or { ".git" }
                cfg.root_dir = function(bufnr, on_dir)
                    gate(on_dir, vim.fs.root(bufnr, markers))
                end
            end

            -- ty: root_dir を最寄りの pyproject.toml (member) にする。
            -- pyproject が無ければ venv のあるディレクトリ → root_markers の順で
            -- フォールバック。ty は project 設定を root_dir から発見するため、これで
            -- member の pyproject (無ければ ty デフォルトの src レイアウト自動検出) が
            -- 使われ、monorepo root の [tool.ty] には依存しなくなる。
            if spec.pyproject_root_dir then
                local markers = spec.root_markers or { ".git" }
                cfg.root_dir = function(bufnr, on_dir)
                    local member = vim.fs.root(bufnr, { "pyproject.toml" })
                    if member then return gate(on_dir, member) end
                    local venv = resolver.python_venv(vim.api.nvim_buf_get_name(bufnr))
                    gate(on_dir, venv and vim.fs.dirname(venv) or vim.fs.root(bufnr, markers))
                end
            end

            -- 全LSPの cmd を client (root_dir) 単位で解決する。
            -- 静的な cmd を最初の FileType で設定すると、その後に別リポジトリを開いても
            -- 最初のプロジェクトの node_modules/.bin / .venv/bin を使い続けるため、
            -- Neovim 0.12 の関数形式 cmd で解決済み config.root_dir を利用する。
            --
            -- ty は追加でVIRTUAL_ENVを渡す。`ty server` は `ty check` と違い
            -- 自分のバイナリ位置から venv を発見しない
            -- (2026-08-13 実測: venv 内 ty + member root でも unresolved-import が出る)。
            -- そのため venv の指定は VIRTUAL_ENV で行い、venv 内 ty / PATH の ty を問わず
            -- 常に渡す。cmd は関数形式 (fun(dispatchers, config)) にでき、config には
            -- 解決済みの root_dir が入るので、セッション中に開いた最初のバッファに依存せず
            -- root_dir ごとの venv を使える。
            cfg.cmd = function(dispatchers, config)
                local venv
                local bin
                if server_spec.venv_cmd then
                    venv = resolver.python_venv(config.root_dir)
                    local venv_bin = venv and (venv .. "/bin/" .. server_spec.bin)
                    bin = venv_bin and vim.fn.executable(venv_bin) == 1 and venv_bin
                        or resolver.resolve(server_spec.bin, nil, server_spec.mise_hint, config.root_dir)
                else
                    bin = resolver.resolve(server_spec.bin, server_spec.project_resolver, server_spec.mise_hint, config.root_dir)
                end
                assert(bin, server_spec.bin .. " not found (project / PATH)")
                local cmd = { bin }
                vim.list_extend(cmd, server_spec.cmd_args or {})
                -- env は既存の環境変数に追加される (PATH 等は保たれる)
                return vim.lsp.rpc.start(cmd, dispatchers, {
                    env = venv and { VIRTUAL_ENV = venv } or nil,
                })
            end

            vim.lsp.config(name, cfg)
        end

        -- filetype → 該当 LSP の逆引きテーブル
        local ft_to_lsp = {}
        for name, spec in pairs(specs) do
            for _, ft in ipairs(spec.filetypes or {}) do
                ft_to_lsp[ft] = ft_to_lsp[ft] or {}
                table.insert(ft_to_lsp[ft], name)
            end
        end

        -- FileType event で動的に resolve & enable (重複 enable は無視)
        local enabled = {}
        vim.api.nvim_create_autocmd("FileType", {
            group = vim.api.nvim_create_augroup("dotfiles-lsp-enable", { clear = true }),
            callback = function(args)
                local names = ft_to_lsp[args.match]
                if not names then return end
                for _, name in ipairs(names) do
                    if not enabled[name] then
                        local spec = specs[name]
                        -- venv_cmd の spec では resolve は存在確認 (と不在時の通知) だけに使い、
                        -- 実際の cmd は client 起動時に root_dir から解決する
                        local path = vim.api.nvim_buf_get_name(args.buf)
                        local bin = resolver.resolve(spec.bin, spec.project_resolver, spec.mise_hint, path)
                        if bin then
                            vim.lsp.enable(name)
                            enabled[name] = true
                        end
                    end
                end
            end,
        })
    end,
}
