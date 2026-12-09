-- suda.vim: root 権限が要るファイルの読み書き。
-- `:w !sudo tee %` は Neovim では動かない (sudo が端末からパスワードを読めない) ため、
-- プラグイン側で sudo を起動して書き込む。使い方は :SudaWrite / :SudaRead の明示のみ。
-- g:suda_smart_edit (書込不可ファイルを開いた時点で suda:// に付け替える) は使わない。
-- 読むだけで開いた /etc 配下を :w した瞬間に root で書かれる事故を避けるため、
-- root で書く意思は :SudaWrite と打つ行為で表明する。
-- 既知の問題: パスワード誤入力時に再入力できず例外になる (lambdalisue/vim-suda#34)。
return {
    "lambdalisue/vim-suda",
    cmd = { "SudaWrite", "SudaRead" },
    init = function()
        vim.g["suda#prompt"] = "sudo パスワード: "
    end,
}
