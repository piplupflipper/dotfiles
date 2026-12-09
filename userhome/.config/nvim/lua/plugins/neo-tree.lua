-- ファイルツリー: neo-tree (既定=フロート / 任意でサイドバー) -----------------
-- VSCode 風のツリービューが欲しいが、サイドバー常駐はレイアウト/分割を
-- 1ウィンドウ占有し vim のバッファモデルと別パラダイムを横付けする形になる。
-- そこで既定は「キーでフロート(ポップアップ)起動 → ファイルを選んだら閉じる」運用にし、
-- bufferline のタブ列 (<Tab>/<S-Tab> = :bn/:bp) や分割レイアウトに一切干渉させない。
-- これにより fzf-lua (<C-p>) と同じ作法でツリーの階層ビューだけを得る (<leader>e)。
--
-- ただし MrReview の diff レビュー中など「今どのファイルを見ているか常に把握したい」
-- 場面向けに、左サイドバーとして常駐させる toggle (<leader>E) も別途用意する。
-- follow_current_file が ON なので、開いておけばファイル切替に自動追従する。
-- ツリーバッファは unlisted なので、サイドバー運用でも <Tab> 循環には出ない。
-- 依存 (nui / plenary) は gitlab.nvim と共有 (lazy.nvim が dedupe)。

-- `/` フィルタ入力中の Esc。
-- 既定は "close" (フィルタ入力だけ閉じてツリーに戻る) だが、抜けた直後に
-- フォーカスがフィルタ入力用の neo-tree-popup バッファに残る (ウィンドウも 3→5 に増える)。
-- <esc>="cancel" は neo-tree バッファ側の割当なので popup 上では無反応になり、
-- 結果として何度 Esc を押してもフロートが閉じない。
-- そこでフロート表示なら 1 回の Esc でツリーごと閉じる。
-- サイドバー (<leader>E) は常駐運用なので従来どおりフィルタ解除だけに留める。
-- フィルタだけ取り消してツリーに戻りたいときは <C-CR> (close_clear_filter)。
local function filter_esc(state)
    vim.cmd("stopinsert")
    if state and state.current_position ~= "float" then
        -- サイドバー: フィルタ入力を閉じるだけ。後始末は neo-tree の BufLeave フックが行う。
        pcall(vim.api.nvim_win_close, 0, true)
        return
    end
    -- フィルタ入力を閉じると BufLeave フックで neo-tree の close が走り、
    -- search_pattern が残っていると refresh → 再描画でフロートが開き直してしまう。
    -- 先に空にして再描画を抑止する (どのみちツリーごと捨てるので影響はない)。
    state.search_pattern = nil
    -- 入力は nui.Input の独立ウィンドウで renderer の管理外なので個別に閉じる
    pcall(vim.api.nvim_win_close, 0, true)
    -- ツリー本体は renderer 管理のフロート ("cancel" が float に対して行うのと同じ処理)
    require("neo-tree.ui.renderer").close_all_floating_windows()
end

-- フロートを Esc で閉じた直後に開き直る問題への対処。
-- use_libuv_file_watcher の変更検知 → manager.refresh → 非同期スキャン (async_directory_scan="auto")
-- の完了前に Esc で閉じると、スキャン完了後の描画 (renderer.draw → acquire_window) が
-- 「ウィンドウが無い」と判断して新しいフロートを作ってしまう。
-- 配下でファイルが書き換わり続ける状況 (Claude Code の編集中など) では refresh が連発するので、
-- 何度 Esc を押しても開き直り、nvim を終了するしかなくなる。
-- neo-tree 側にフロートの後追い描画を捨てる仕組みは無いので、公開イベントで検出して閉じる。
--   before_render: フロート状態でウィンドウが無い = 閉じた後に届いた遅延描画。印を付ける
--   after_render : 印があれば、描画で作られたフロートをそのまま閉じる (cancel と同じ処理)
-- ユーザー操作で開くときは fs_scan.get_items が同期的に acquire_window を済ませてから描画するので、
-- before_render 時点でウィンドウが存在し、この経路には乗らない。
-- 印は state の独自フィールドに置き、neo-tree の内部名と衝突しないよう接頭辞を付ける。
local STALE_FLOAT_FLAG = "_dotfiles_stale_float_render"

local function mark_stale_float_render(state)
    if state.current_position ~= "float" then
        return
    end
    if require("neo-tree.ui.renderer").window_exists(state) then
        return
    end
    state[STALE_FLOAT_FLAG] = true
end

local function close_stale_float_render(state)
    if not state[STALE_FLOAT_FLAG] then
        return
    end
    state[STALE_FLOAT_FLAG] = nil
    require("neo-tree.ui.renderer").close_all_floating_windows()
end

return {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    cond = not vim.g.vscode, -- ファイルツリーは vscode 本体が担当
    dependencies = {
        "nvim-lua/plenary.nvim",
        "nvim-tree/nvim-web-devicons",
        "MunifTanjim/nui.nvim",
    },
    cmd = "Neotree",
    keys = {
        {
            "<leader>e",
            function()
                require("neo-tree.command").execute({
                    position = "float",
                    reveal = true, -- 現在ファイルの位置までツリーを展開してフォーカス
                    toggle = true,
                })
            end,
            desc = "Explorer: ファイルツリーをフロート表示",
        },
        {
            "<leader>E",
            function()
                require("neo-tree.command").execute({
                    position = "left", -- 左サイドバーとして常駐させる (出しっぱなし運用)
                    reveal = true,     -- 開いた瞬間に現在ファイルへ展開
                    toggle = true,     -- もう一度押すと閉じる
                })
            end,
            -- follow_current_file (ON) により、開いておけば MrReview のファイル切替にも追従する
            desc = "Explorer: ファイルツリーを左サイドバーで開閉 (常駐・現在ファイル追従)",
        },
    },
    opts = {
        -- neo-tree の既定 "NC" を使わず、ツリー本体・入力・確認 popup を全体方針へ揃える
        popup_border_style = vim.o.winborder,
        -- ツリーからファイルを開いたらフロートは自動で閉じる (neo-tree のフロート既定)
        close_if_last_window = true,
        enable_git_status = true,
        enable_diagnostics = true,
        -- 閉じた後に届いた遅延描画でフロートが開き直るのを抑止する (上の mark/close 参照)
        event_handlers = {
            { event = "before_render", handler = mark_stale_float_render },
            { event = "after_render", handler = close_stale_float_render },
        },
        filesystem = {
            -- :e <dir> 等を乗っ取らない。ツリーはあくまでフロートからのみ開く。
            -- (netrw は別途無効化済み)
            hijack_netrw_behavior = "disabled",
            -- reveal 時、別ファイルへ移動するたびツリーを追従させる
            follow_current_file = { enabled = true },
            use_libuv_file_watcher = true,
            filtered_items = {
                -- dotfiles リポジトリなので隠しファイルも既定で見せる
                hide_dotfiles = false,
                -- gitignored (node_modules 等) はノイズになるので隠す。tree 内 H で切替可。
                hide_gitignored = true,
            },
            window = {
                -- `/` フィルタ入力ウィンドウのキーマップ。
                -- normal mode 分は配列要素として渡す必要がある (neo-tree 側が
                -- ipairs でモード別テーブルを走査するため。既定も同じ形)。
                fuzzy_finder_mappings = {
                    ["<Esc>"] = filter_esc,
                    { n = { ["<esc>"] = filter_esc } },
                },
            },
        },
        window = {
            popup = {
                -- ツリー本体の float は popup_border_style とは別設定
                border = vim.o.winborder,
            },
            -- ツリー内キーマップ (neo-tree の既定にマージされる)。
            -- 公開コマンド名で指定しているのでバージョン更新に強い。
            mappings = {
                -- l: ディレクトリは展開 (既に展開済みなら折りたたみ)、ファイルは開く
                ["l"] = "open",
                -- h: ディレクトリを折りたたむ / リーフ上なら親ノードへ
                ["h"] = "close_node",
                -- <CR>: ファイルを開く (ディレクトリ上では l と同じくトグル)
                ["<cr>"] = "open",
            },
        },
    },
}
