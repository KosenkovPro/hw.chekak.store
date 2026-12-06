<#
.SYNOPSIS
    Сборка установщика MCPad для Windows (NSIS).

.DESCRIPTION
    Собирает `MCPad-<версия>-Setup.exe`: per-user установка в
    %LOCALAPPDATA%\Programs\MCPad, ярлык в меню «Пуск», запись в «Программах и
    компонентах», деинсталлятор.

    NSIS скачивается как портативный архив и кладётся в кэш — ничего не
    ставится в систему. Контрольная сумма архива сверяется, чтобы молчаливая
    подмена не прошла.

.EXAMPLE
    pwsh -File scripts/build-installer.ps1
    pwsh -File scripts/build-installer.ps1 -Version 0.2.0 -BuildDir target\release
#>
[CmdletBinding()]
param(
    # Версия: если не задана, берётся из [workspace.package] в Cargo.toml.
    [string]$Version = '',

    # Каталог с собранными бинарями (mcpad.exe, mcpad-gui.exe, themes\).
    [string]$BuildDir = '',

    # Куда положить готовый установщик.
    [string]$OutDir = '',

    # Где хранить скачанный NSIS.
    [string]$CacheDir = '',

    # Версия NSIS и её контрольная сумма.
    [string]$NsisVersion = '3.11',
    [string]$NsisSha256 = 'c7d27f780ddb6cffb4730138cd1591e841f4b7edb155856901cdf5f214394fa1'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path -Parent $PSScriptRoot

if (-not $BuildDir) { $BuildDir = Join-Path $root 'target\release' }
if (-not $OutDir) { $OutDir = Join-Path $root 'dist' }
if (-not $CacheDir) { $CacheDir = Join-Path $env:TEMP 'mcpad-nsis-cache' }

# Пути приводим к абсолютным. makensis разрешает относительные пути
# относительно каталога .nsi-скрипта, а не рабочего каталога, поэтому
# «dist\installer-payload» он искал бы в mcpad\scripts\ и не нашёл бы.
$BuildDir = [System.IO.Path]::GetFullPath($BuildDir)
$OutDir = [System.IO.Path]::GetFullPath($OutDir)
$CacheDir = [System.IO.Path]::GetFullPath($CacheDir)

if (-not $Version) {
    $manifest = Get-Content (Join-Path $root 'Cargo.toml') -Raw
    $match = [regex]::Match($manifest, '(?m)^\s*version\s*=\s*"([^"]+)"')
    if (-not $match.Success) {
        throw 'Не удалось прочитать версию из Cargo.toml'
    }
    $Version = $match.Groups[1].Value
}

# NSIS: скачать при первом запуске, распаковать, сверить сумму.
$nsisRoot = Join-Path $CacheDir "nsis-$NsisVersion"

function Find-Makensis([string]$Directory) {
    if (-not (Test-Path $Directory)) { return $null }
    Get-ChildItem $Directory -Recurse -Filter 'makensis.exe' -ErrorAction SilentlyContinue |
        Where-Object { $_.DirectoryName -notlike '*\Bin' } |
        Select-Object -First 1
}

# В архиве NSIS макензис лежит во вложенной папке nsis-<версия>\, поэтому ищем
# его по всему дереву — иначе кэш никогда не использовался бы и NSIS
# перекачивался при каждой сборке.
$found = Find-Makensis $nsisRoot
$makensis = if ($found) { $found.FullName } else { $null }

if (-not $makensis) {
    New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
    $archive = Join-Path $CacheDir "nsis-$NsisVersion-bin.zip"
    # Зеркала SourceForge периодически рвут соединение, поэтому у каждого
    # адреса есть повторы, а самих адресов два.
    $urls = @(
        "https://downloads.sourceforge.net/project/nsis/NSIS%203/$NsisVersion/nsis-$NsisVersion.zip",
        "https://sourceforge.net/projects/nsis/files/NSIS%203/$NsisVersion/nsis-$NsisVersion.zip/download"
    )
    Write-Host "NSIS $NsisVersion скачивается: $($urls -join ', ')"

    # SourceForge подсовывает страницу-обёртку, если запрос делает не curl:
    # поэтому сначала curl с переходами, а Invoke-WebRequest — запасной путь.
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    $downloaded = $false

    if ($curl) {
        foreach ($url in $urls) {
            & curl.exe -L --fail --silent --show-error --max-time 600 `
                --retry 5 --retry-delay 3 --retry-all-errors -o $archive $url
            if ($LASTEXITCODE -eq 0) {
                $downloaded = $true
                break
            }
            Write-Host "Загрузка с $url не удалась (код $LASTEXITCODE), пробуем следующий адрес"
        }
    }

    if (-not $downloaded) {
        foreach ($url in $urls) {
            try {
                Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing -TimeoutSec 600
                $downloaded = $true
                break
            } catch {
                Write-Host "Invoke-WebRequest с $url не удался: $($_.Exception.Message)"
            }
        }
    }

    if (-not $downloaded) {
        throw "Не удалось скачать NSIS $NsisVersion"
    }

    $actual = (Get-FileHash $archive -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $NsisSha256.ToLower()) {
        throw "Контрольная сумма NSIS не совпала: ожидалось $NsisSha256, получено $actual"
    }

    New-Item -ItemType Directory -Force -Path $nsisRoot | Out-Null
    Expand-Archive -Path $archive -DestinationPath $nsisRoot -Force
    # В архиве NSIS лежит папка nsis-<версия>\ с макензисом внутри, поэтому
    # ищем его по всему распакованному дереву.
    $found = Get-ChildItem $nsisRoot -Recurse -Filter 'makensis.exe' |
        Where-Object { $_.DirectoryName -notlike '*\Bin' } |
        Select-Object -First 1
    if (-not $found) {
        throw "makensis не найден в $nsisRoot"
    }
    $makensis = $found.FullName
}

# Полезная нагрузка: бинари, темы и лицензия.
$payload = Join-Path $OutDir 'installer-payload'
New-Item -ItemType Directory -Force -Path $payload | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $payload 'themes') | Out-Null

foreach ($binary in @('mcpad.exe', 'mcpad-gui.exe')) {
    $source = Join-Path $BuildDir $binary
    if (-not (Test-Path $source)) {
        throw "Нет собранного бинаря: $source"
    }
    Copy-Item $source (Join-Path $payload $binary) -Force
}

$themes = Join-Path $root 'crates\mcpad-gui\themes'
Get-ChildItem $themes -Filter '*.json' | ForEach-Object {
    Copy-Item $_.FullName (Join-Path $payload 'themes') -Force
}

$license = Join-Path (Split-Path -Parent $root) 'LICENSE'
if (Test-Path $license) {
    Copy-Item $license (Join-Path $payload 'LICENSE') -Force
}

# Сборка.
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$outFile = Join-Path $OutDir "MCPad-$Version-Setup.exe"
$script = Join-Path $PSScriptRoot 'mcpad.nsi'

& $makensis "-DAPP_VERSION=$Version" "-DBUILD_DIR=$payload" "-DOUT_FILE=$outFile" $script
if ($LASTEXITCODE -ne 0) {
    throw "makensis завершился с кодом $LASTEXITCODE"
}

$hash = (Get-FileHash $outFile -Algorithm SHA256).Hash.ToLower()
Write-Host "Установщик собран: $outFile"
Write-Host "SHA-256: $hash"
Write-Host "Размер: $((Get-Item $outFile).Length) байт"
