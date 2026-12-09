-- :DotfilesHelp
-- このリポジトリで独自に定義したキーマップ / コマンドをキュレーションして一覧表示する。
-- 出力は右側 vsplit の scratch buffer。q で閉じる。
-- nvim 標準 / プラグイン由来でも、運用上よく使うものは「(標準)」等の注記付きで載せる。
--
-- 注意: この一覧は手書きなので、keymaps.lua / lsp.lua / plugins/*.lua の
-- キーマップ・コマンドを変更したらここも更新すること。

local M = {}

-- { セクション見出し, { {lhs, 説明}, ... } } の配列
local SECTIONS = {
    {
        "PNG プレビュー (image.nvim)",
        {
            { ":edit /path/to/image.png", "PNG を Sixel 対応端末内に表示 (ImageMagick が必要、herdr / VS Code 内は無効)" },
            { "SVG の閲覧", "Chromium 等で PNG に変換して開く。元の SVG や Markdown は変更しない" },
            { "Windows Terminal", "1.22 以降。herdr 外で SSH 接続し、Linux の nvim で開く" },
        },
    },
    {
        "Buffers",
        {
            { "<Tab> / <S-Tab>", "次 / 前のバッファへ" },
            { "<leader>x", "バッファを閉じる (最後の1つなら enew してから)" },
            { ":BDel[!]", "同上 (コマンド版、! で強制)" },
        },
    },
    {
        "Editing",
        {
            { "j / k", "表示行単位で上下移動 (gj / gk)" },
            { "U", "redo (<C-r>)" },
            { "Y", "行末まで yank (y$)" },
            { "x", "yank レジスタを汚さず1文字削除" },
            { "< / >", "インデント (normal=1打鍵, visual=選択維持)" },
            { "*", "カーソル下の語をハイライト (移動しない)" },
            { "<leader>a", "全選択 (ggVG)" },
            { "<leader>yp", "ポップアップ(hover/診断/blame等)の中身をコピー" },
            { "<C-_> / <C-/>", "コメントトグル (Neovim標準gc/gcc)" },
            { "<C-a> / <C-x>", "数値/日付/真偽値などの増減 (dial)" },
            { "ac (textobj)", "現在チャンク(スコープ)を選択/操作 例: vac/dac (hlchunk)" },
        },
    },
    { "Search", {
        { "<C-l>", "検索ハイライト解除 + 画面再描画" },
    } },
    {
        "Find (fzf-lua)",
        {
            { "<C-p>", "ファイル検索" },
            { "<leader>ff", "ファイル検索" },
            { "<leader>fg", "live grep (プロジェクト横断の全文検索)" },
            { "<leader>f.", "live grep (現在ファイルのディレクトリ配下だけ)" },
            { "<leader>fb", "バッファ一覧" },
            { "<leader>fl", "現在バッファ内を検索" },
            { "<leader>fw", "カーソル下の語を grep" },
            { "<leader>fh", "ヘルプタグ検索" },
            { "<leader>fk", "キーマップ検索" },
            { "<leader>fp", "直前のピッカーを再開" },
            { "<leader>ft", "TODO/FIXME/HACK コメント一覧 (todo-comments)" },
            { "<Tab> / alt-a", "(ピッカー内) 複数選択 / 全選択" },
            { "alt-q", "(ピッカー内) 選択結果を quickfix へ送る" },
            { "alt-h / alt-i", "(ピッカー内) 隠しファイル / gitignore の対象を切替" },
            { "ctrl-g", "(grep 内) live grep ⇄ 取得済み結果の fzf 絞り込み を切替" },
            { "検索語 -- glob", "(grep 内) ファイル種別で絞る 例: foo -- --iglob '*.lua'" },
        },
    },
    {
        "TODO コメント (todo-comments)",
        {
            { "]t / [t", "次 / 前の TODO コメントへジャンプ" },
            { ":TodoFzfLua", "TODO 一覧 (<leader>ft と同じ)" },
        },
    },
    {
        "File tree (neo-tree)",
        {
            { "<leader>e", "ファイルツリーをフロート表示 (現在ファイルを reveal, toggle)" },
            { "<leader>E", "左サイドバーで開閉 (常駐・現在ファイルに追従, MrReview 併用に便利)" },
            { "l / h", "(tree 内) ディレクトリを展開 / 折りたたみ" },
            { "<CR>", "(tree 内) ファイルを開く (フロートを閉じる)" },
            { "a / d / r", "(tree 内) 新規 / 削除 / リネーム" },
            { "H", "(tree 内) 隠しファイル(dotfiles)の表示 toggle" },
            { "/ / #", "(tree 内) 名前で絞り込み / fuzzy ソート" },
            { "<Esc>", "(float) フィルタ入力中でも1回でフロートを閉じる" },
            { "<C-CR>", "(フィルタ中) フィルタだけ解除してツリーに戻る" },
            { "? / q", "(tree 内) キーマップヘルプ / 閉じる" },
        },
    },
    {
        "Treesitter textobjects",
        {
            { "af / if", "関数を選択 (a=outer / i=inner)" },
            { "aa / ia", "引数(parameter)を選択" },
            { "]m / [m", "次 / 前の関数の先頭へ" },
            { "]M / [M", "次 / 前の関数の末尾へ" },
        },
    },
    {
        "sandwich (vim-sandwich)",
        {
            { "saiw(", "単語を () で囲む" },
            { "sd( / sdb", "囲み ( を削除 / 最寄りの括弧系を削除" },
            { 'sr(" / srb"', "囲み ( を \" に変更 / 最寄りの括弧系を \" に変更" },
            { "ib / ab", "囲みを自動検索するテキストオブジェクト (内側 / 込み)" },
        },
    },
    {
        "Markdown (render-markdown)",
        {
            { "<leader>mt", "レンダリング表示の ON/OFF (:RenderMarkdown toggle)" },
            { "<leader>mm", "mermaid 図の描画 ON/OFF (ソースを隠して Unicode 罫線の図を仮想行で表示)" },
            { "mermaid", "変換は外部コマンド ma (mise 導入)。非対応の図種 (pie/gantt 等) や失敗時はソース表示 + 警告行" },
            { "mermaid (カーソル)", "図の上ではソース行が隠れたままなのでカーソルは見えない。素を見るなら insert か <leader>mm" },
            { "<leader>mp", "カーソル位置 (その上で最も近い) の mermaid 図を幅制限なしで組み、横スクロールできるフロートに表示 (q で閉じる)" },
            { "mermaid (幅)", "窓幅に収まらない erDiagram は属性の説明を省略して描画し注記を添える。それでも無理ならソース表示 + 警告行 → <leader>mp" },
            { "insert mode", "入っている間だけ素の Markdown 表示 (normal は現在行も描画)" },
            { "折り返し", "描画中も wrap。文節 / 単語の切れ目で折り返す (幅広のテーブルはセル単位)" },
            { "w / e / b / ge / h / l", "描画中は conceal で隠れた文字 (リンクの [ ]( ) と URL 等) を飛ばす (normal / visual。dw 等の operator は素のまま)" },
            { "j / k (テーブル)", "セル折り返しされた行が絡むときは画面の桁を保って移動。同じセルに次の段があればその段へ、無ければ隣の行へ (他は gj / gk のまま)" },
            { "カーソル (テーブル)", "セル折り返しされた行では反転表示で位置を示す (本物のカーソルは隠す)" },
            { "高いテーブル", "画面より高いテーブルではカーソル行だけ素の表示 (nvim の制約)" },
            { "複数窓 (テーブル)", "最後に描画した窓の幅で組まれる。カレント窓へ入ると組み直す" },
            { ":RenderMarkdown preview", "別ウィンドウにレンダリング結果を表示" },
            { "対象外", "このヘルプ / :DotfilesStatus / <leader>l? は桁揃えのため描画しない" },
        },
    },
    {
        "LSP / Diagnostics",
        {
            { "<F2> / <leader>ln", "rename" },
            { "<C-.> / <leader>la", "code action" },
            { "<C-k><C-i> / <leader>lh", "hover (開いた時点でフロートに入る。TS/JS は interface / type の中身も展開)" },
            { "<leader>ld", "definition をフロートで覗く (peek)。複数件は fzf 一覧" },
            { "<F12> / <leader>lD", "definition へ遷移" },
            { "<leader>li", "implementation を peek" },
            { "<C-F12> / <leader>lI", "implementation へ遷移" },
            { "<leader>lt", "type definition を peek" },
            { "<leader>lT", "type definition へ遷移" },
            { "peek の中", "q / <Esc> で閉じる、<CR> でカーソル行へ遷移。j / k で読み進められる" },
            { "<S-F12> / <leader>lr", "references (fzf)" },
            { "<S-F8> / <leader>lk", "前の診断へ移動 (float 表示)" },
            { "<F8> / <leader>lj", "次の診断へ移動 (float 表示)" },
            { "<leader>ls / <leader>lS", "document / workspace symbols (fzf)" },
            { "<leader>le / <leader>lE", "document / workspace diagnostics (fzf)" },
            { "<leader>l?", "このバッファで効く LSP キー一覧をフロート表示 (動的。未アタッチでも開ける)" },
            { "grn / grr", "rename / references (nvim 標準)" },
            { "gra / gri", "code action / implementation (nvim 標準)" },
            { "grt / gO", "type definition / document symbol (nvim 標準)" },
            { "K / [d / ]d", "hover (<leader>lh と同じ) / 前後の診断 (nvim 標準、無効化せず併用)" },
            { "<C-s>", "signature help / insert 中 (nvim 標準)" },
        },
    },
    {
        "Git (gitsigns / 要 git 管理下)",
        {
            { "]h / [h", "次 / 前の hunk へ移動" },
            { "<leader>gb", "blame をポップアップ表示 (full)" },
            { "<leader>gB", "行末インライン blame の ON/OFF" },
            { "<leader>gp", "hunk を preview" },
            { "<leader>gs", "hunk を stage" },
            { "<leader>gr", "hunk を reset" },
            { "<leader>gd", "index との差分表示 (diffthis)" },
            { "<leader>gh", "ファイル更新履歴 (commits を辿る)" },
            { "<leader>g?", "Git キー一覧 + バッファの差分状態をフロート表示 (動的。未追跡バッファでも開ける)" },
            { "q / <Esc>", "blame/preview ポップアップを閉じる (表示中のみ)" },
        },
    },
    {
        "Diff (diffview / 別タブページで開く)",
        {
            { "<leader>gv", "diffview 開閉 toggle (作業ツリーの差分)" },
            { "<leader>gH", "現在ファイルの更新履歴 (diffview)" },
            { ":DiffviewOpen A...B", "ブランチ間 diff (例: origin/main...HEAD)" },
            { "gt / gT", "タブページ移動: diff ⇄ 元の編集 (標準。右下にタブ表示)" },
            { ":DiffviewToggleFiles", "ファイルパネル (左のツリー) の表示切替" },
        },
    },
    {
        "GitLab MR レビュー (gitlab.nvim / 要 GITLAB_TOKEN)",
        {
            { "glc", "レビューする MR を選択 (checkout して開く)" },
            { "glS", "checkout 済みブランチの MR レビュー開始" },
            { "gld", "discussion ツリーの表示 toggle" },
            { "c / s {motion}", "(reviewer 内) 行/範囲にコメント / suggestion 作成" },
            { "gln", "行に紐づかないコメント (note) を作成" },
            { "r / e / dd", "(tree 内) discussion に返信 / 編集 / 削除" },
            { "-", "(tree 内) resolve / unresolve を toggle" },
            { "o / a", "(tree 内) コメント位置へジャンプ (ファイル / diff)" },
            { "glA / glR", "approve / approve 取り消し" },
            { "glM", "MR をマージ" },
            { "gls", "MR の summary (description) を表示・編集" },
            { "glo / glu", "MR をブラウザで開く / URL をコピー" },
            { "glD / glP", "draft モード toggle / draft コメント一括投稿" },
            { "g?", "gitlab.nvim のキーマップヘルプ popup" },
            { "ZZ / ZQ", "(popup 内) コメント等を送信 / 破棄して閉じる" },
        },
    },
    {
        "MrReview (自作 diff レビューワ / 要 glab)",
        {
            { ":MrReview [base] [--dir <dir>]", "レビュー開始 (全差分。repo root/cwd相対dir配下だけに絞り込み可)" },
            { ":MrReviewScope", "fzfでスコープを選択してレビュー (diffから自動導出したコンポーネント/tests + 設定済み)" },
            { ":MrReview!", "確認済みファイルも除外せず全表示" },
            { "<leader>mf", "変更ファイル一覧を fzf で表示して選択 (:MrReviewFiles。<CR> diff / <C-o> 通常バッファ)" },
            { "<Tab> / <S-Tab>", "次 / 前の変更ファイル (]r / [r も可)" },
            { "]c / [c", "次 / 前の差分 (hunk 単位。末端でファイルを跨ぐ, count 可)" },
            { "<leader>x", "このファイルを閉じる (:MrReviewClose。MR 連携時は確認済みとして永続化, 次回除外)" },
            { ":MrReviewed", "確認済みファイルを選んで解除 (:MrReviewedClear で全解除)" },
            { "<leader>z", "未変更行の畳み / 展開トグル (:MrReviewFold。zR/zM/za も可)" },
            { ":MrReviewNext / :MrReviewPrev", "次 / 前の変更ファイル (<Tab> / <S-Tab> のコマンド版)" },
            { ":MrReviewDiff", "diff 表示を現在バッファに同期 (貼り直し)" },
            { "<leader>m?", "MrReview キー / コマンド一覧 + 進捗をフロート表示 (動的。セッション外でも開ける)" },
            { "対象外 / 新規ファイルを開く", "diff を一時解除 (変更ファイルへ戻ると自動再開)" },
            { ":MrComment", "カーソル行 / 選択範囲に MR コメント投稿 (:'<,'> で範囲)" },
            { "<leader>mc", "カーソル行のコメントをポップアップ表示 (:MrPeek。draft も全文。<leader>yp でコピー)" },
            { ":MrThread", "カーソル行の discussion を開く (返信 / resolve / 削除)" },
            { "<leader>mn", "MR 全体コメントを開く (:MrNotes。行に紐づかず diff 上に出ないもの)" },
            { ":MrDraftToggle", "draft モード切替 (:MrComment を下書きに)" },
            { ":MrDraftPublish", "溜めた draft を一括公開 (:MrDraftDiscard で全破棄)" },
            { ":MrReviewOff", "レビュー終了 (分割・diff を片付け)" },
            { "statusline", "MR !番号 と 進捗 i/N (未紐づけは vs <base>)" },
            { "  ⚠base不一致", "赤。ローカルが古く差分が別物 (要 origin 追従)" },
            { "", "git fetch; git reset --hard origin/<branch>" },
            { "  ⚠HEADずれ", "黄。head_sha と HEAD が不一致。行位置がずれうる" },
        },
    },
    {
        "DAP / Debug (nvim-dap + dap-view)",
        {
            { "<F5> / <leader>dc", "continue / 開始 (未開始なら構成を選択)" },
            { "<F6> / <leader>dp", "pause" },
            { "<S-F5> / <leader>dt", "terminate" },
            { "<C-S-F5> / <leader>dr", "restart" },
            { "<F9> / <leader>db", "ブレークポイント toggle" },
            { "<F10> / <leader>dn", "step over" },
            { "<F11> / <leader>di", "step into" },
            { "<S-F11> / <leader>do", "step out" },
            { "<leader>dB", "条件付きブレークポイント (条件入力)" },
            { "<leader>dX", "すべてのブレークポイントを解除" },
            { "<leader>dl", "直前のセッションを再実行" },
            { "<leader>du", "dap-view UI を toggle (セッション中は自動表示)" },
            { "<Tab> / <S-Tab>", "dap-view 下ペイン内で section (watches/scopes/...) を切替 (]v / [v も同じ)" },
            { "<leader>ds", "カーソル下の Python 関数から dap-scratch 生成 (:DapScratch)" },
            { "<leader>d?", "DAP キー一覧 + セッション状態をフロート表示 (動的)" },
            { ":DapScratch", "モックデータで関数を狙い撃ちデバッグする pytest 雛形を ~/.cache に生成" },
            { "Python 構成", "current file / +args / -m module (prompt) / pytest / pytest -k / pytest: dap-scratch / debugpy attach (prompt port)" },
        },
    },
    {
        "Completion (blink.cmp)",
        {
            { "<C-space>", "補完を開く" },
            { "<CR>", "選択中の候補を確定 (未選択なら素の改行。先頭候補が勝手に入らない)" },
            { "<Tab> / <S-Tab>", "候補を下 / 上に移動 = 選択 (メニューが無ければスニペットジャンプ)" },
            { "<C-n> / <C-p>", "候補を下 / 上に移動 (同上の代替)" },
            { "<C-e>", "補完を閉じる" },
            { "DAP REPL", "デバッグセッション由来の補完 (属性名や REPL 内で定義した変数も出る)" },
        },
    },
    {
        "LLM インライン補完 (minuet / 要 MINUET_FIM_END_POINT と MINUET_FIM_MODEL)",
        {
            { "<A-A>", "候補を全部確定" },
            { "<A-a>", "候補を 1 行だけ確定" },
            { "<A-z>", "候補を n 行確定 (続けて数字と <CR>)" },
            { "<A-n> / <A-p>", "次 / 前の候補。候補が無ければ手動で要求 (markdown 等の自動で出ないファイルでも使える)" },
            { "<A-e>", "候補を消す" },
            { ":Minuet virtualtext toggle", "このバッファで自動で出すかを切り替える" },
        },
    },
    {
        "ペイン透過移動 (tmux / herdr)",
        {
            { "<A-h/j/k/l>", "nvim 分割 → 端なら multiplexer のペインへ透過移動" },
            { "tmux", "vim-tmux-navigator + ~/.tmux.conf の is_vim 判定" },
            { "herdr", "自前実装 (~/.local/bin/herdr-pane-nav + herdr CLI)" },
        },
    },
    {
        "cmdline",
        {
            { "<C-a> / <C-e>", "行頭 / 行末へ (readline 流)" },
            { "<Up> / <Down>", "wildmenu 表示中は候補選択、通常は履歴" },
        },
    },
    {
        "Commands",
        {
            { ":DotfilesHelp", "このヘルプを表示" },
            { ":DotfilesStatus", "LSP / formatter / DAP / Treesitter の導入状況 (popup)" },
            { ":MemUsage", "nvim と子プロセス (LSP 等) のメモリ内訳 (popup / 合計は statusline 右下)" },
            { ":ReloadConfig", "core 設定を再読込 (plugins は対象外)" },
            { ":CopyPath", "開いているファイルの絶対パスをクリップボードへコピー" },
            { ":SudaWrite [path]", "root 権限で保存 (sudo パスワードを聞かれる / suda.vim)" },
            { ":SudaRead [path]", "root 専用ファイルを読み込む (suda.vim)" },
            { ":ConformInfo", "formatter の状態 (conform.nvim)" },
            { ":Lazy", "プラグイン管理 (lazy.nvim)" },
        },
    },
}

-- overlay (dotfiles.sh link が別リポジトリから配置するファイル) が lua/overlay/help.lua を
-- 置いていれば、それが返す { { 節の見出し, { { キー, 説明 }, ... } }, ... } を末尾に足す。
-- 同じ見出しの節が既にあれば、その節の末尾に項目を足す
local function sections()
    if not vim.uv.fs_stat(vim.fn.stdpath("config") .. "/lua/overlay/help.lua") then return SECTIONS end
    local merged = vim.deepcopy(SECTIONS)
    for _, extra in ipairs(require("overlay.help")) do
        local target
        for _, section in ipairs(merged) do
            if section[1] == extra[1] then target = section end
        end
        if target then
            vim.list_extend(target[2], extra[2])
        else
            table.insert(merged, extra)
        end
    end
    return merged
end

function M.show()
    local lines = { "# Dotfiles Help", "" }
    for _, section in ipairs(sections()) do
        table.insert(lines, "## " .. section[1])
        for _, entry in ipairs(section[2]) do
            table.insert(lines, string.format("  %-18s %s", entry[1], entry[2]))
        end
        table.insert(lines, "")
    end
    table.insert(lines, "q で閉じる")

    local buf = vim.api.nvim_create_buf(false, true)
    -- filetype=markdown は見出しの色付け目的で、中身は %-18s で桁を揃えた素のテキスト。
    -- render-markdown に描画させると `*` が箇条書き記号に、`[!]` が参照リンクとして
    -- conceal され、キー名が化けて桁も崩れるため除外する (plugins/render-markdown.lua の ignore)。
    vim.b[buf].dotfiles_plain_text = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.api.nvim_set_option_value("filetype", "markdown", { buf = buf })
    vim.api.nvim_set_option_value("modifiable", false, { buf = buf })
    vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
    pcall(vim.api.nvim_buf_set_name, buf, "DotfilesHelp")

    -- vnew は別の空 listed buffer も作るため、既存バッファの split に scratch を割り当てる。
    vim.cmd("botright vsplit")
    vim.api.nvim_win_set_buf(0, buf)
    vim.api.nvim_win_set_width(0, 70)

    -- :DotfilesStatus / LSP の <leader>l? float と同じく q / <Esc> どちらでも閉じられるようにする
    vim.keymap.set("n", "q", "<cmd>bdelete<cr>", { buffer = buf, silent = true, desc = "Close help" })
    vim.keymap.set("n", "<Esc>", "<cmd>bdelete<cr>", { buffer = buf, silent = true, desc = "Close help" })
end

vim.api.nvim_create_user_command("DotfilesHelp", function() M.show() end, {
    desc = "Show dotfiles custom keymaps / commands",
})

return M
