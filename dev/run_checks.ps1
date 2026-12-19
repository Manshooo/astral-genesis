<#
.SYNOPSIS
    Прогоняет headless sanity-check'и Astral Genesis и печатает единый вердикт.

.DESCRIPTION
    Набор All находит все dev/*_check.tscn. Smoke запускает короткий набор CI.
    Каждая сцена работает в отдельном процессе. См. вики «Проверки».

.PARAMETER GodotPath
    Путь к Godot-исполняемому файлу. По умолчанию — переменная окружения GODOT
    (так его передаёт CI), иначе известный путь на машине разработчика
    (console-сборка: обычная detach'ится и не печатает в консоль), иначе
    `godot` из PATH.

.PARAMETER Check
    Какую проверку прогнать: "All" (по умолчанию, всё), "Smoke" (короткий
    набор CI) либо имя файла любого dev/*_check.tscn без расширения.

.PARAMETER ListChecks
    Только напечатать, какие dev/*_check.tscn найдены, и выйти — без запуска
    Godot. Полезно после того как в dev/ добавился новый сценарий.

.PARAMETER SkipSubmoduleCheck
    Не проверять/не инициализировать addons/gecs. Использовать, если уже
    заведомо инициализирован — проверка дешёвая, но пропустить можно.

.EXAMPLE
    ./dev/run_checks.ps1
    Прогоняет все найденные dev/*_check.tscn известным Godot.

.EXAMPLE
    ./dev/run_checks.ps1 -Check abilities_check -GodotPath "D:\Godot\Godot_v4.8-stable_win64_console.exe"

.EXAMPLE
    ./dev/run_checks.ps1 -ListChecks
    Показывает, что сейчас будет прогнано под "-Check All", без запуска.
#>
param(
    [string]$GodotPath = $(if ($env:GODOT) { $env:GODOT } else { "C:\Program Files\Godot Engine\4.8\Godot_v4.8-stable_win64_console.exe" }),
    [string]$Check = "All",
    [switch]$ListChecks,
    [switch]$SkipSubmoduleCheck
)

$ErrorActionPreference = "Stop"

function Find-RepoRoot {
    $dir = Split-Path -Parent $PSScriptRoot
    if (-not (Test-Path (Join-Path $dir "project.godot"))) {
        throw "Не найден project.godot в $dir — раннер должен лежать в dev/ репозитория."
    }
    return $dir
}

$RepoRoot = Find-RepoRoot

function Get-GenericChecks {
    Get-ChildItem (Join-Path $RepoRoot "dev") -Filter "*_check.tscn" -ErrorAction SilentlyContinue |
        Sort-Object Name |
        ForEach-Object { $_.BaseName }
}

if ($ListChecks) {
    Get-GenericChecks | ForEach-Object { Write-Host $_ }
    exit 0
}

Write-Host "Репозиторий: $RepoRoot"

if (-not (Test-Path $GodotPath)) {
    # Известный путь не подошёл — поищем любую console-сборку Godot 4, а на
    # Linux/macOS — godot из PATH.
    $fallback = Get-ChildItem "C:\Program Files\Godot Engine\" -Filter "*_console.exe" -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName
    if (-not $fallback) {
        $fallback = Get-Command godot -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
    }
    if ($fallback) {
        Write-Host "Godot по умолчанию не найден, использую: $fallback"
        $GodotPath = $fallback
    } else {
        throw "Godot не найден ни по '$GodotPath', ни в 'C:\Program Files\Godot Engine\', ни в PATH. Передайте -GodotPath или GODOT."
    }
}

if (-not $SkipSubmoduleCheck) {
    Push-Location $RepoRoot
    try {
        $status = git submodule status addons/gecs 2>$null
        if ($status -match "^-") {
            Write-Host "addons/gecs не инициализирован — запускаю 'git submodule update --init addons/gecs'."
            git submodule update --init addons/gecs
        }
    } finally {
        Pop-Location
    }
}

$overallFail = $false

function Invoke-SceneCheck([string]$Name) {
    Write-Host "`n=== $Name ==="
    # Вывод в поток успеха превратил бы $false в непустой массив, который PowerShell считает истинным.
    $output = & $GodotPath --headless --path $RepoRoot "res://dev/$Name.tscn" --quit-after 6000 2>&1
    $code = $LASTEXITCODE
    $output | ForEach-Object { Write-Host $_ }
    if ($code -ne 0) {
        Write-Host "FAIL: $Name вышел с кодом $code (см. вывод выше — строки 'FAIL')" -ForegroundColor Red
        return $false
    }
    # --quit-after возвращает 0 даже при обрыве. Смена сцены тоже может затереть код выхода.
    $summaries = @($output | Select-String -Pattern "=== ИТОГ:" -SimpleMatch)
    if ($summaries.Count -ne 1 -or $summaries[0].Line -notmatch '^=== ИТОГ: ок=(\d+), провалов=(\d+) ===$') {
        Write-Host "FAIL: $Name — ожидалась одна полная итоговая строка" -ForegroundColor Red
        return $false
    }
    if ([int]$Matches[1] -eq 0 -or [int]$Matches[2] -ne 0) {
        Write-Host "FAIL: $Name — $($summaries[0].Line)" -ForegroundColor Red
        return $false
    }
    Write-Host "OK: $Name — все ассерты прошли." -ForegroundColor Green
    return $true
}

$genericChecks = @(Get-GenericChecks)
if ($genericChecks.Count -eq 0) { throw "В dev/ нет проверок." }

if ($Check -eq "All") {
    $checksToRun = $genericChecks
} elseif ($Check -eq "Smoke") {
    $checksToRun = @(
        "abilities_check"
        "byprod_check"
        "enemy_ai_check"
        "stat_modifiers_check"
        "system_order_check"
    )
    $missing = @($checksToRun | Where-Object { $_ -notin $genericChecks })
    if ($missing.Count -gt 0) {
        throw "Не найдены сценарии набора Smoke: $($missing -join ', ')"
    }
} elseif ($genericChecks -contains $Check) {
    $checksToRun = @($Check)
} else {
    Write-Host "Неизвестное значение -Check: '$Check'." -ForegroundColor Red
    Write-Host "Доступно: All, Smoke, $([string]::Join(', ', $genericChecks))"
    exit 2
}

foreach ($name in $checksToRun) {
    if (-not (Invoke-SceneCheck $name)) { $overallFail = $true }
}

Write-Host ""
if ($overallFail) {
    Write-Host "=== ИТОГ: ЕСТЬ ПРОВАЛЫ ===" -ForegroundColor Red
    exit 1
} else {
    Write-Host "=== ИТОГ: ВСЁ ОК ===" -ForegroundColor Green
    exit 0
}
