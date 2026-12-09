-- Linux / macOS 共通の Neovim 設定。

-- remote plugin host は利用しない。探索処理と :checkhealth の不要な警告を抑止する。
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_python3_provider = 0
vim.g.loaded_ruby_provider = 0

vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- 標準ファイラ netrw を無効化 (:e <dir>/ で起動しないようにする)
-- ディレクトリを開こうとすると E17 エラーになるだけ
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

require("core.options")
require("core.keymaps")
require("core.lsp")
require("core.help")
require("core.status")
require("core.memusage")
require("config.lazy")

-- overlay (dotfiles.sh link が別リポジトリから配置するファイル) の設定があれば最後に読む
if (vim.uv or vim.loop).fs_stat(vim.fn.stdpath("config") .. "/lua/overlay/init.lua") then
    require("overlay")
end
