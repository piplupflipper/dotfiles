-- 引数の Lua ファイルをコンパイルだけして (実行しない)、構文エラーがあれば表示して失敗する。
-- luajit と nvim -l のどちらでも動く。
local failed = false
for _, file in ipairs(arg) do
    local chunk, err = loadfile(file)
    if not chunk then
        io.stderr:write(err .. "\n")
        failed = true
    end
end
os.exit(failed and 1 or 0)
