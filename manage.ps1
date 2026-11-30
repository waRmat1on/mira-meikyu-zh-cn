param([string]$GameDir, [switch]$Remove)
$ErrorActionPreference = 'Stop'
$expectedTitle = '淫呪の迷宮 ～ミラと遊蕩の主～'
if (-not $GameDir) {
    foreach ($folder in @($PSScriptRoot, [IO.Path]::GetDirectoryName($PSScriptRoot))) {
        if (-not $folder) { continue }
        $nearbyData = Join-Path $folder 'data\System.json'
        if ((Test-Path -LiteralPath (Join-Path $folder 'Game.exe') -PathType Leaf) -and (Test-Path -LiteralPath $nearbyData -PathType Leaf)) {
            try { $nearbyTitle = (ConvertFrom-Json ([IO.File]::ReadAllText($nearbyData))).gameTitle } catch { continue }
            if ($nearbyTitle -eq $expectedTitle) { $GameDir = $folder; break }
        }
    }
}
if (-not $GameDir) {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = New-Object System.Windows.Forms.OpenFileDialog
    try {
        $picker.Title = "选择《$expectedTitle》游戏目录里的 Game.exe"
        $picker.Filter = '游戏启动程序 (Game.exe)|Game.exe'
        $picker.RestoreDirectory = $true
        if ($picker.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            Write-Output '已取消。'
            exit 0
        }
        $GameDir = $picker.FileName
    } finally { $picker.Dispose() }
}
if ([IO.File]::Exists($GameDir)) {
    if ([IO.Path]::GetFileName($GameDir) -ne 'Game.exe') { throw '请选择游戏目录中的 Game.exe。' }
    $GameDir = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($GameDir))
}
$GameDir = (Resolve-Path -LiteralPath $GameDir).Path
foreach ($entry in @('Game.exe','data\System.json','js\plugins.js','js\plugins')) {
    if (-not (Test-Path -LiteralPath (Join-Path $GameDir $entry))) { throw '游戏目录不完整。请选择解压好的游戏本体中的 Game.exe。' }
}

$config = Join-Path $GameDir 'js\plugins.js'
$scriptFile = Join-Path $GameDir 'js\plugins\MiraLocalHans.js'
$systemFile = Join-Path $GameDir 'data\System.json'
$utf8 = [Text.UTF8Encoding]::new($false)
$gameInfo = ConvertFrom-Json ([IO.File]::ReadAllText($systemFile,$utf8))
if ($gameInfo.gameTitle -ne $expectedTitle) { throw '此目录与补丁适用的游戏不符。' }
$marker = '/* MiraLocalHans registration */'
$registration = $marker + '$plugins.push({name:"MiraLocalHans",status:true,description:"Simplified Chinese",parameters:{}});'
$old = [IO.File]::ReadAllText($config,$utf8)
$added = [string]::Concat([char]13,[char]10,$registration,[char]13,[char]10)
$backup = $config + '.before-MiraLocalHans'
$banner = '/* Offline Simplified Chinese text for RPG Maker MZ. */'
if ((Test-Path -LiteralPath $scriptFile) -and -not [IO.File]::ReadAllText($scriptFile,$utf8).StartsWith($banner)) { throw '同名插件已存在，为避免覆盖已停止。' }
function Write-Atomic([string]$target,[byte[]]$bytes) {
    $temp = "$target.$([guid]::NewGuid()).tmp"
    [IO.File]::WriteAllBytes($temp,$bytes)
    try {
        if ([IO.File]::Exists($target)) {
            $tmpBackup = "$temp.bak"
            [IO.File]::Replace($temp,$target,$tmpBackup)
            [IO.File]::Delete($tmpBackup)
        } else { [IO.File]::Move($temp,$target) }
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}
if ($Remove) {
    if ($old.Contains($marker) -and -not $old.Contains($registration)) { throw '补丁注册行有手动改动，请先检查 js\plugins.js。' }
    if ($old.Contains($registration)) {
        $restored = $old.Replace($added,'').Replace($registration,'')
        if ([IO.File]::Exists($backup) -and [IO.File]::ReadAllText($backup,$utf8) -ceq $restored) {
            Write-Atomic $config ([IO.File]::ReadAllBytes($backup))
        } else {
            $bytes = [IO.File]::ReadAllBytes($config)
            $restoredBytes = $utf8.GetBytes($restored)
            if ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) {
                $restoredBytes = [byte[]](@(239,187,191) + $restoredBytes)
            }
            Write-Atomic $config $restoredBytes
        }
    }
    if ([IO.File]::Exists($scriptFile)) { [IO.File]::Delete($scriptFile) }
    Write-Output '已移除简体中文补丁。'
    exit 0
}
if ($old.Contains($marker) -and -not $old.Contains($registration)) { throw '补丁注册行有手动改动，请先检查 js\plugins.js。' }
if (-not $old.Contains($registration) -and $old.Contains('MiraLocalHans')) { throw '发现同名插件记录，请先检查 js\plugins.js。' }
$source = Join-Path $PSScriptRoot 'MiraLocalHans.js'
$patchBytes = [IO.File]::ReadAllBytes($source)
if (-not $utf8.GetString($patchBytes).StartsWith($banner)) { throw '补丁文件无效。' }
if (-not [IO.File]::Exists($backup)) { [IO.File]::Copy($config,$backup,$false) }
Write-Atomic $scriptFile $patchBytes
if (-not $old.Contains($registration)) {
    $base = [IO.File]::ReadAllBytes($config)
    Write-Atomic $config ([byte[]]($base + $utf8.GetBytes($added)))
}
Write-Output '汉化已安装，启动 Game.exe 即可。'
