<# :
@echo off
rem The rest of this file after the comment block is PowerShell. Keep this part ASCII only.
setlocal
set "HERDR_UPDATE_SELF=%~f0"
set "HERDR_UPDATE_HOST=%~1"
rem Windows PowerShell fails to load its own modules when it inherits the path of PowerShell 7.
set "PSModulePath="
powershell -NoProfile -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create([IO.File]::ReadAllText($env:HERDR_UPDATE_SELF, [Text.Encoding]::UTF8)))"
set "HERDR_UPDATE_RC=%ERRORLEVEL%"
echo.
pause
exit /b %HERDR_UPDATE_RC%
#>

# herdr-app の設定と vi-imitation の mod を Linux サーバから取り出し、差のあるファイルだけを置き換える。
#
#   update.cmd [接続先]
#
# 接続先は ssh の接続先の名前。省くと前回の接続先を使い、前回が無ければ入力を求める。
# 終了コードは、最新か更新できたときに 0、失敗したときに 1。

$ErrorActionPreference = 'Stop'

$remoteConfig = '~/ghq/github.com/piplupflipper/dotfiles/windows/herdr-app'
$remoteMod = '~/.local/share/vi-imitation/current/herdr-app-mod'

$dest = Join-Path $env:USERPROFILE '.config\herdr-app'
$state = Join-Path $env:LOCALAPPDATA 'herdr-app-update'
$hostFile = Join-Path $state 'host.txt'
$backup = Join-Path $state ('backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
$work = Join-Path ([IO.Path]::GetTempPath()) ('herdr-app-update-' + [Guid]::NewGuid().ToString('N'))

function Get-RemoteHost {
    $name = "$env:HERDR_UPDATE_HOST".Trim()
    if (-not $name -and (Test-Path -LiteralPath $hostFile)) {
        $name = [IO.File]::ReadAllText($hostFile).Trim()
    }
    if (-not $name) {
        $name = "$(Read-Host 'Linux サーバの ssh の接続先')".Trim()
    }
    if ($name -notmatch '^[A-Za-z0-9_][A-Za-z0-9_.@-]*$') {
        throw "接続先の名前が正しくありません: '$name'"
    }
    return $name
}

# 置くファイルの一覧。Source は取り出したファイル、Path は設定フォルダからの相対パス。
function Get-UpdateFiles {
    $config = Join-Path $work 'herdr-app'
    $files = @()
    foreach ($path in 'keys.json', 'settings.json', 'layouts\translucent.json') {
        $files += [pscustomobject]@{ Source = (Join-Path $config $path); Path = $path }
    }
    $mods = @(Get-ChildItem -LiteralPath (Join-Path $config 'mods') -Directory |
            ForEach-Object { [pscustomobject]@{ Name = $_.Name; Dir = $_.FullName } })
    $mods += [pscustomobject]@{ Name = 'vi-imitation'; Dir = (Join-Path $work 'herdr-app-mod') }
    foreach ($mod in $mods) {
        # gpui-kit.d.ts と jsconfig.json は、herdr-app が mod のフォルダに自動で作る補完用のファイル
        $found = @(Get-ChildItem -LiteralPath $mod.Dir -Recurse -File |
                Where-Object { $_.Name -notin 'gpui-kit.d.ts', 'jsconfig.json' })
        if (-not ($found | Where-Object { $_.Name -eq 'mod.json' })) {
            throw "取り出した mod $($mod.Name) に mod.json がありません"
        }
        foreach ($file in $found) {
            $path = "mods\$($mod.Name)" + $file.FullName.Substring($mod.Dir.Length)
            $files += [pscustomobject]@{ Source = $file.FullName; Path = $path }
        }
    }
    foreach ($file in $files) {
        if (-not (Test-Path -LiteralPath $file.Source -PathType Leaf)) {
            throw "取り出したファイルに $($file.Path) がありません"
        }
    }
    return $files
}

function Test-SameFile($a, $b) {
    if (-not (Test-Path -LiteralPath $b -PathType Leaf)) { return $false }
    return [Convert]::ToBase64String([IO.File]::ReadAllBytes($a)) -ceq [Convert]::ToBase64String([IO.File]::ReadAllBytes($b))
}

function Copy-WithParent($from, $to) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
    [IO.File]::Copy($from, $to, $true)
}

# herdr-app check が通らなかった mod の名前を返す。
function Get-BrokenMods($names) {
    if (-not (Get-Command herdr-app -ErrorAction SilentlyContinue)) {
        Write-Host 'herdr-app コマンドが見つからないため、mod の検査を省きました。' -ForegroundColor Yellow
        return
    }
    foreach ($name in $names) {
        # Windows PowerShell は、2>&1 で受けた標準エラー出力を Stop のときに例外にする
        $ErrorActionPreference = 'Continue'
        $output = (& herdr-app check (Join-Path $dest "mods\$name") 2>&1 | Out-String).Trim()
        $ErrorActionPreference = 'Stop'
        if ($output -notmatch 'check passed') {
            Write-Host "mod $name の検査が通りませんでした:" -ForegroundColor Red
            Write-Host $output
            $name
        }
    }
}

function Update-HerdrApp {
    if (-not (Test-Path -LiteralPath $dest -PathType Container)) {
        throw "herdr-app の設定フォルダがありません: $dest`nherdr-app を一度起動してから、もう一度実行してください。"
    }
    $name = Get-RemoteHost

    Write-Host "$name から取り出しています..."
    [void][IO.Directory]::CreateDirectory($work)
    & scp -r "${name}:$remoteConfig" "${name}:$remoteMod" $work
    if ($LASTEXITCODE -ne 0) {
        throw "scp が失敗しました (終了コード $LASTEXITCODE)。何も変更していません。"
    }
    $files = @(Get-UpdateFiles)

    [void][IO.Directory]::CreateDirectory($state)
    [IO.File]::WriteAllText($hostFile, $name)

    $changed = @($files | Where-Object { -not (Test-SameFile $_.Source (Join-Path $dest $_.Path)) })
    Write-Host ''
    if ($changed.Count -eq 0) {
        Write-Host "既に最新です。更新はありません ($($files.Count) ファイルを確認)。" -ForegroundColor Green
        return
    }

    # 書き込みを始める前に、上書きするファイルをすべて退避する
    $overwrite = @($changed | Where-Object { Test-Path -LiteralPath (Join-Path $dest $_.Path) })
    foreach ($file in $overwrite) {
        Copy-WithParent (Join-Path $dest $file.Path) (Join-Path $backup $file.Path)
    }
    foreach ($file in $changed) {
        Copy-WithParent $file.Source (Join-Path $dest $file.Path)
        $label = if ($overwrite -contains $file) { '更新' } else { '追加' }
        Write-Host "  ${label}: $($file.Path)"
    }
    if ($overwrite.Count -gt 0) {
        Write-Host "更新前のファイル: $backup"
    }

    $mods = @($changed | Where-Object { $_.Path -like 'mods\*' } | ForEach-Object { $_.Path.Split('\')[1] } | Select-Object -Unique)
    $broken = @(Get-BrokenMods $mods)
    Write-Host ''
    if ($broken.Count -gt 0) {
        throw "$($changed.Count) ファイルを更新しましたが、検査の通らない mod があります: $($broken -join ', ')"
    }
    Write-Host "$($changed.Count) ファイルを更新しました。herdr-app を再起動してください。" -ForegroundColor Yellow
}

$code = 0
try {
    Update-HerdrApp
} catch {
    Write-Host ''
    Write-Host "エラー: $($_.Exception.Message)" -ForegroundColor Red
    $code = 1
} finally {
    if (Test-Path -LiteralPath $work) {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
exit $code
