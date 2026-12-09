-- Markdown のバッファ内レンダリング: render-markdown.nvim
-- 見出し / 箇条書き / コードブロック / テーブル / チェックボックス / callout を
-- 編集中のバッファ上でそのまま装飾表示する (別ウィンドウのプレビューは開かない)。
-- 描画は treesitter (markdown / markdown_inline) ベースで、両パーサは
-- plugins/treesitter.lua の want に含めてある。
-- 描画中だけ conceallevel を 3 に、折り返し行の字下げ (breakindent / showbreak) を
-- 描画用の値に切り替え、抜けると元の値に戻す (プラグインの win_options が管理)。
-- 描画中も wrap のまま読めるように、折り返し位置を文節 / 単語の切れ目へ寄せ
-- (lua/markdown/softwrap.lua)、セル折り返しされたテーブル行はカーソルが乗っても描画を保つ
-- (lua/markdown/table_rows.lua。プラグイン内部を差し替えるので、更新時は要動作確認)。
-- カーソル行も描画したままにし、素の Markdown を見るのは insert mode に入ったときだけ。
-- その代わり w / e / b / ge / h / l は、conceal で隠れた文字 (リンクの記法と URL 等) を飛ばして
-- 見える文字にだけ止まる (lua/markdown/motions.lua)。operator-pending (dw 等) は素のまま。
-- 全体を素の表示に戻したいときは <leader>mt (:RenderMarkdown toggle)。
-- mermaid のコードブロックは外部コマンド ma で Unicode 罫線テキストへ変換し、仮想行として
-- 描画する (lua/markdown/mermaid.lua)。図だけの ON/OFF は <leader>mm、幅に収まらない図を
-- 横スクロールできるフロートで見るのは <leader>mp。
--
-- LSP の hover (<C-k><C-i> / <leader>lh) など nvim 標準の markdown float にも効く。
-- 一方、本リポジトリ自作のヘルプ系バッファ (:DotfilesHelp / :DotfilesStatus /
-- LSP の <leader>l? float) は見出しの色付け目的で filetype=markdown にしているだけの
-- 桁揃えテキストなので、ignore で描画対象から外す (下記参照)。

-- 描画中に使う listchars: 共通設定 (core/options.lua) から eol だけを除いたもの。
-- pipe_table.wrap はテーブルをウィンドウ幅ちょうどに収めるため、行末に eol の 1 セルが
-- 付くとその 1 セルだけが次の表示行へ折り返し、行の間に隙間ができて罫線が切れる。
local function listchars_without_eol()
    local parts = {}
    for name, chars in pairs(vim.opt.listchars:get()) do
        if name ~= "eol" then
            parts[#parts + 1] = name .. ":" .. chars
        end
    end
    table.sort(parts)
    return table.concat(parts, ",")
end

return {
    "MeanderingProgrammer/render-markdown.nvim",
    cond = not vim.g.vscode, -- vscode 側の markdown プレビューに任せる (conceal 描画も非対応)
    dependencies = {
        "nvim-treesitter/nvim-treesitter",
        "nvim-tree/nvim-web-devicons",
        -- 和文の文節分割 (BudouX の Lua 実装)。折り返し位置の計算に使う
        "delphinus/budoux.lua",
    },
    ft = { "markdown" },
    keys = {
        { "<leader>mt", "<cmd>RenderMarkdown toggle<cr>", desc = "Markdown: レンダリング toggle" },
        { "<leader>mm", function() require("markdown.mermaid").toggle() end, desc = "Markdown: mermaid 図の描画 toggle" },
        { "<leader>mp", function() require("markdown.mermaid").preview() end, desc = "Markdown: mermaid 図を幅制限なしでフロート表示" },
    },
    ---@module "render-markdown"
    ---@type render.md.UserConfig
    opts = {
        -- 数式描画には latex パーサと pylatexenc (latex2text) が要る。どちらも
        -- 導入していないため切る (有効なままだと数式箇所に警告が描画される)。
        latex = { enabled = false },
        -- 自作ヘルプ系スクラッチバッファは描画しない。これらは桁揃えした素のテキストで、
        -- 描画すると行頭 `*` が箇条書き記号 `●` に、`:BDel[!]` の `[!]` が参照リンクとして
        -- conceal され、キー名が化けて桁も崩れる。目印は各バッファ生成側で立てている
        -- (core/help.lua, core/status.lua, core/lsp.lua の open_help_float)。
        ignore = function(buf)
            return vim.b[buf].dotfiles_plain_text == true
        end,
        -- 既定ではカーソル行だけ描画を外して素の Markdown を見せる (anti-conceal) が、
        -- 行の見た目が上下に動いて落ち着かないため無効化する。
        -- 素の記法を見たいときは insert mode に入ればよい: render_modes の既定は
        -- { "n", "c", "t" } で insert は含まれないため、insert 中はバッファ全体が素に戻る。
        anti_conceal = { enabled = false },
        -- 描画中も wrap は触らず、長い地の文を折り返して読めるようにする。
        -- 幅広のテーブルは pipe_table.wrap (既定 true) がセル単位で折り返してウィンドウ幅に
        -- 収めるため、wrap のままでも罫線は崩れない。
        -- 折り返した 2 行目以降を本文の開始位置へ揃え、引用の縦線を繰り返し描けるよう、
        -- showbreak / breakindent / breakindentopt を README (quote.repeat_linebreak) が
        -- 求める値にする。
        -- 描画していない間 (insert mode / :RenderMarkdown toggle 後) は元の値へ戻る。
        win_options = {
            showbreak = { default = vim.o.showbreak, rendered = "  " },
            breakindent = { default = vim.o.breakindent, rendered = true },
            breakindentopt = { default = vim.o.breakindentopt, rendered = "" },
            listchars = { default = vim.o.listchars, rendered = listchars_without_eol() },
        },
        -- 引用を折り返したとき、2 行目以降にも縦線を描く (上の showbreak / breakindent が前提)。
        quote = { repeat_linebreak = true },
        -- diff モードのウィンドウでも描画する (既定は diff 中は素の表示)。
        -- :MrReview で md を閲覧するときも装飾を効かせるため。base 側の
        -- scratch (buftype=nofile) は既定の overrides で描画対象なので設定不要。
        -- code block の背景はプラグインが diff 窓では自動で消すため、diff の
        -- 追加/変更ハイライトは隠れない。
        render = { diff = true },
        -- mermaid ブロックを図 (Unicode 罫線テキスト) として描く。extends = true で
        -- 組み込みの markdown handler も走らせ、他の要素の描画はそのまま残す。
        custom_handlers = {
            markdown = require("markdown.mermaid").handler,
        },
    },
    config = function(_, opts)
        require("render-markdown").setup(opts)
        require("markdown.table_rows").setup()
        require("markdown.motions").setup()
    end,
}
