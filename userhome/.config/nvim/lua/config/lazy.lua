-- lazy.nvim bootstrap + プラグイン読み込みのエントリポイント。
-- 各プラグインの設定は lua/plugins/<name>.lua に分割し、import で一括読み込みする。
-- 新しいプラグインを足すときは lua/plugins/ に 1 ファイル追加するだけでよい。
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
    local out = vim.fn.system({
        "git",
        "clone",
        "--filter=blob:none",
        "--branch=stable",
        "https://github.com/folke/lazy.nvim.git",
        lazypath,
    })
    if vim.v.shell_error ~= 0 then
        vim.api.nvim_echo({
            { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
            { out, "WarningMsg" },
        }, true, {})
        os.exit(1)
    end
end
vim.opt.rtp:prepend(lazypath)

-- overlay (dotfiles.sh link が別リポジトリから配置するファイル) が lua/overlay/plugins/ に
-- plugin spec を置いていれば、それも読む。無いホストで import するとエラーになるので存在を確かめる。
-- lazy-lock.json はこのリポジトリのファイルなので、overlay のプラグインもここへ記録される。
local spec = { { import = "plugins" } }
if (vim.uv or vim.loop).fs_stat(vim.fn.stdpath("config") .. "/lua/overlay/plugins") then
    table.insert(spec, { import = "overlay.plugins" })
end

require("lazy").setup(spec, {
    ui = { border = vim.o.winborder },
    -- 現在の構成に LuaRocks 依存は無い。hererocks の探索・health warning を抑止する。
    rocks = { enabled = false },
})
