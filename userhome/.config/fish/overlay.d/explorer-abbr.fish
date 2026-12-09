# 個人 overlay: WSL で e を explorer.exe に展開 (e . でカレントを Windows Explorer で開く)
# explorer.exe が PATH にある環境 (WSL interop) でのみ定義し、macOS/Linux サーバでは無効
if command -q explorer.exe
    abbr -a e explorer.exe
end
