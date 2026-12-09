-- カラースキーム
return {
    "cocopon/iceberg.vim",
    cond = not vim.g.vscode, -- 配色は vscode 側が描画 (nvim はレンダリングしない)
    priority = 1000,
    lazy = false,
    config = function()
        vim.cmd.colorscheme("iceberg")
        -- 背景透過: 端末側 (Windows Terminal) の背景色を見せる
        for _, group in ipairs({
            "Normal", "NormalNC", "NormalFloat",
            "SignColumn", "EndOfBuffer", "TabLineFill",
        }) do
            local hl = vim.api.nvim_get_hl(0, { name = group })
            hl.bg = nil
            vim.api.nvim_set_hl(0, group, hl)
        end

        -- inlay hint (ty 等の型ヒント) は既定で NonText (#242940) にリンクされ、
        -- 透過背景とほぼ同化して読めない。視認できて、かつ Comment (#6b7089 青グレー) や
        -- コード本体 (青/シアン主体) と混同しない薄紫に上書きする (italic は見づらいので無し)。
        vim.api.nvim_set_hl(0, "LspInlayHint", { fg = "#8b80a8" })

        -- diff の背景 (DiffAdd/Change/Delete/Text) は既定だと面積が大きく主張が強い。
        -- 背景 (#161821) 寄りにブレンドして薄いトーンにする。
        -- 前景色を指定すると変更行の syntax highlight を覆うため、背景だけを設定する。
        -- native diff (MrReview) / diffview / gitsigns の inline diff すべてに効く。
        -- 追加行と変更行は同じ色にして hunk の中の帯を 1 色にし、文字 diff (DiffText) だけを
        -- 帯より明るくして変わった箇所を示す。
        for group, bg in pairs({
            DiffAdd    = "#232830", -- 行の帯 (元 #45493e)
            DiffChange = "#232830", -- 行の帯 (元 #384851)
            DiffDelete = "#38272f", -- 赤系 (元 #53343b)
            DiffText   = "#3a4850", -- 文字 diff (元 #5b7881)
        }) do
            vim.api.nvim_set_hl(0, group, { bg = bg })
        end
    end,
}
