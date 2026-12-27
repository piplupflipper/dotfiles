# windows/herdr-app/update.cmd のテスト。Windows の PowerShell 7 で実行する。
#
#   pwsh tests/windows/run.ps1
#
# 偽の scp と herdr-app を PATH の先頭に置き、一時フォルダを USERPROFILE と LOCALAPPDATA にして動かす。
$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path "$PSScriptRoot/../..").Path
$root = Join-Path ([IO.Path]::GetTempPath()) "herdr-app-update-test-$([Guid]::NewGuid().ToString('N'))"
$bin = "$root\bin"
$remote = "$root\remote"
$userHome = "$root\user home"
$dest = "$userHome\.config\herdr-app"
$state = "$root\local\herdr-app-update"
$script:failed = 0

function Assert($condition, $message) {
    if ($condition) {
        Write-Host "ok: $message"
    } else {
        Write-Host "NG: $message" -ForegroundColor Red
        Write-Host $script:output
        $script:failed++
    }
}

function Invoke-Update($argument) {
    # 出力の文字コードを UTF-8 にし、標準入力を NUL にして pause を通す
    Set-Content "$root\call.cmd" @(
        '@echo off'
        'chcp 65001 >nul'
        "call `"$repo\windows\herdr-app\update.cmd`" $argument > `"$root\out.txt`" 2>&1 < nul"
        'exit /b %ERRORLEVEL%'
    )
    & cmd /c "$root\call.cmd"
    $script:rc = $LASTEXITCODE
    $script:output = Get-Content "$root\out.txt" -Raw -Encoding utf8
}

New-Item -ItemType Directory -Force $bin, $remote, $userHome, "$root\local" | Out-Null
Copy-Item -Recurse "$repo\windows\herdr-app" "$remote\herdr-app"
New-Item -ItemType Directory "$remote\herdr-app-mod" | Out-Null
Set-Content "$remote\herdr-app-mod\main.js" '// v1'
Set-Content "$remote\herdr-app-mod\mod.json" '{}'
Set-Content "$remote\herdr-app\mods\prefix\jsconfig.json" '{}'

Set-Content "$bin\scp.cmd" @(
    '@echo off'
    'echo %*>"%FAKE_ROOT%\scp-args.txt"'
    'if defined FAKE_SCP_FAIL exit /b 255'
    'xcopy /E /I /Q /Y "%FAKE_ROOT%\remote" "%~4" >nul'
)
Set-Content "$bin\herdr-app.cmd" @(
    '@echo off'
    'if defined FAKE_CHECK_FAIL (echo broken mod 1>&2& exit /b 1)'
    'echo check passed'
)

$env:FAKE_ROOT = $root
$env:PATH = "$bin;$env:PATH"
$env:USERPROFILE = $userHome
$env:LOCALAPPDATA = "$root\local"

try {
    Invoke-Update 'testhost'
    Assert ($rc -eq 1 -and $output -match '設定フォルダがありません') '設定フォルダが無ければ失敗する'

    New-Item -ItemType Directory -Force $dest | Out-Null
    Set-Content "$dest\keys.json" 'old'
    Set-Content "$dest\view.json" 'state'

    Invoke-Update ''
    Assert ($rc -eq 1 -and -not (Test-Path "$root\scp-args.txt")) '接続先が分からなければ scp を呼ばずに失敗する'

    $env:FAKE_SCP_FAIL = '1'
    Invoke-Update 'testhost'
    $env:FAKE_SCP_FAIL = $null
    Assert ($rc -eq 1 -and $output -match 'scp が失敗しました') 'scp の失敗を伝える'
    Assert ((Get-Content "$dest\keys.json") -eq 'old') 'scp が失敗したら何も変えない'

    Invoke-Update 'testhost'
    Assert ($rc -eq 0 -and $output -match '再起動してください') '更新したら再起動を促す'
    Assert ($output -match '更新: keys\.json' -and $output -match '追加: mods\\vi-imitation\\main\.js') '更新と追加を分けて表示する'
    Assert ((Get-FileHash "$dest\keys.json").Hash -eq (Get-FileHash "$remote\herdr-app\keys.json").Hash) 'keys.json を置き換える'
    Assert ((Test-Path "$dest\layouts\translucent.json") -and (Test-Path "$dest\mods\prefix\bindings.js") -and (Test-Path "$dest\mods\copy-mode\main.js")) 'レイアウトと mod を置く'
    Assert (-not (Test-Path "$dest\README.md") -and -not (Test-Path "$dest\update.cmd") -and -not (Test-Path "$dest\mods\prefix\jsconfig.json")) '対象外のファイルを置かない'
    Assert ((Get-Content "$dest\view.json") -eq 'state') '管理しないファイルに触らない'
    $saved = @(Get-ChildItem "$state\backup" -Recurse -File)
    Assert ($saved.Count -eq 1 -and (Get-Content $saved[0].FullName) -eq 'old') '更新前のファイルだけを退避する'

    Invoke-Update ''
    Assert ($rc -eq 0 -and $output -match '既に最新です' -and $output -notmatch '再起動') '差が無ければ最新と表示する'
    Assert ((Get-Content "$root\scp-args.txt") -match 'testhost:') '前回の接続先を使う'

    Set-Content "$remote\herdr-app-mod\main.js" '// v2'
    $env:FAKE_CHECK_FAIL = '1'
    Invoke-Update ''
    $env:FAKE_CHECK_FAIL = $null
    Assert ($rc -eq 1 -and $output -match '検査の通らない mod があります: vi-imitation' -and $output -match 'broken mod') 'mod の検査の失敗を伝える'

    Invoke-Update '-oProxyCommand=x'
    Assert ($rc -eq 1 -and $output -match '接続先の名前が正しくありません') 'オプションに見える接続先を断る'

    Assert (-not (Get-ChildItem ([IO.Path]::GetTempPath()) -Directory -Filter 'herdr-app-update-*' | Where-Object FullName -ne $root)) '一時フォルダを残さない'
} finally {
    Remove-Item -Recurse -Force $root
}

if ($failed) { throw "$failed 件失敗" }
Write-Host 'すべて成功'
# 失敗を確かめたときの終了コードが $LASTEXITCODE に残り、CI がそれをジョブの結果にするのを防ぐ
exit 0
