#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
# Offline tests use copies in a temporary directory. The game is never started.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$LmbDir,
    [Parameter(Mandatory)][string]$VickiZip,
    [string]$DialoguePlugin
)
$ErrorActionPreference = 'Stop'
$installer = Join-Path $PSScriptRoot 'Install-Windows.ps1'
$source = Join-Path (Get-Item -LiteralPath $LmbDir).FullName 'bin'
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$leaf = 'vicki-lmb-test-' + [guid]::NewGuid().ToString('N')
$work = Join-Path $temp $leaf
[void](New-Item -ItemType Directory -Path $work)

function Assert-Hash([string]$File, [string]$Expected) {
    if ((Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -ne $Expected) {
        throw "Unexpected content in $File"
    }
}
function Assert-Rejected([scriptblock]$Action, [string]$Pattern) {
    try { & $Action }
    catch {
        if ($_.Exception.Message -notlike $Pattern) { throw }
        return
    }
    throw "Expected rejection matching $Pattern"
}

try {
    $root = Join-Path $work 'LMB [portable]'
    $bin = Join-Path $root 'bin'
    [void][IO.Directory]::CreateDirectory($bin)
    $options = @{ LmbDir = $root; VickiZip = $VickiZip }
    $dll = Join-Path $bin 'mods\vicki-love.dll'
    $ini = Join-Path $bin 'mods\protagonist-swap.ini'
    $bank = Join-Path $bin 'Vicki-Love\audio\dialogue.bin'
    $plugin = Join-Path $bin 'plugins\Vicki-LMB.asi'
    $dllHash = 'e066b119b15d2ebb23e5e8e6655c26ebaf60da19047952810119db8b9e4ffddb'
    $bankHash = 'cb2bccdca5445914456003d41b98fd1f8142dfdbdb5f259d39615facb4cbe290'
    $originals = @{}
    Assert-Rejected { & $installer @options } 'Point -LmbDir*'
    foreach ($name in 'larp.exe','larp-znver5.exe') {
        if (![IO.File]::Exists("$source\$name")) { continue }
        [IO.File]::Copy("$source\$name","$bin\$name")
        $originals[$name] = (Get-FileHash -LiteralPath "$source\$name").Hash
    }
    $badZip = Join-Path $work 'bad.zip'
    [IO.File]::WriteAllText($badZip, 'incomplete')
    Assert-Rejected { & $installer -LmbDir $root -VickiZip $badZip } 'Expected the complete*'
    & $installer @options -CheckOnly
    if (Test-Path -LiteralPath "$bin\mods") { throw 'Check created a mod folder.' }
    [void][IO.Directory]::CreateDirectory("$root\mods")
    [IO.File]::WriteAllText("$root\mods\vicki-love.dll", 'duplicate')
    Assert-Rejected { & $installer @options } 'Move the existing copy*'
    [IO.File]::Move("$root\mods\vicki-love.dll","$work\duplicate.dll")
    & $installer @options
    Assert-Hash $dll $dllHash
    if (@(Get-ChildItem -LiteralPath $bin -File -Recurse -Force).Count -ne ($originals.Count + 1)) {
        throw 'Visual install added extra files.'
    }
    [IO.File]::WriteAllText($ini, 'mod = off')
    $iniHash = (Get-FileHash -LiteralPath $ini).Hash
    & $installer @options
    [IO.File]::Move($dll, "$dll.disabled")
    Assert-Rejected { & $installer @options } 'Move the existing copy*'
    [IO.File]::Move("$dll.disabled", "$work\original.dll")
    [IO.File]::WriteAllText($dll, 'unrelated')
    Assert-Rejected { & $installer @options } 'A different file*'
    if ([IO.File]::ReadAllText($dll) -ne 'unrelated') { throw 'Replaced conflicting DLL.' }
    [IO.File]::Move($dll, "$work\conflict.dll")
    [IO.File]::Move("$work\original.dll", $dll)

    if ($DialoguePlugin) {
        $options.DialoguePlugin = $DialoguePlugin
        Assert-Rejected { & $installer @options } 'Install and enable VISE*'
        foreach ($name in 'vise_core.dll','xinput1_4.dll','vise-bundle.json') {
            [IO.File]::Copy("$source\$name","$bin\$name")
            $originals[$name] = (Get-FileHash -LiteralPath "$source\$name").Hash
        }
        foreach ($name in 'larp.exe','larp-znver5.exe') {
            if (!$originals.ContainsKey($name)) { continue }
            [IO.File]::AppendAllText("$bin\$name",'changed')
            Assert-Rejected { & $installer @options } 'Dialogue requires the stock*'
            [IO.File]::Copy("$source\$name","$bin\$name",$true)
        }
        Assert-Rejected { & $installer -LmbDir $root -VickiZip $VickiZip -DialoguePlugin $dll } 'Expected a Windows x64*'
        [void][IO.Directory]::CreateDirectory("$bin\plugins\.disabled")
        [IO.File]::WriteAllText("$bin\plugins\.disabled\Vicki-LMB.asi",'disabled')
        Assert-Rejected { & $installer @options } 'Move the existing copy*'
        [IO.File]::Move("$bin\plugins\.disabled\Vicki-LMB.asi","$work\disabled.asi")
        & $installer @options -CheckOnly
        if ([IO.File]::Exists($plugin) -or [IO.Directory]::Exists("$bin\Vicki-Love")) {
            throw 'Check installed dialogue files.'
        }
        & $installer @options
        & $installer @options
        Assert-Hash $bank $bankHash
        Assert-Hash $plugin (Get-FileHash -LiteralPath $DialoguePlugin).Hash
        [IO.File]::WriteAllText($bank,'different bank')
        Assert-Rejected { & $installer @options } 'A different file*'
        if ([IO.File]::ReadAllText($bank) -ne 'different bank') { throw 'Replaced conflicting bank.' }
    }
    foreach ($name in $originals.Keys) { Assert-Hash "$bin\$name" $originals[$name] }
    Assert-Hash $ini $iniHash
    Assert-Hash $dll $dllHash
    Write-Host 'LMB installation checks passed.'
} finally {
    $resolved = (Resolve-Path -LiteralPath $work).ProviderPath
    if ($resolved -eq (Join-Path $temp $leaf) -and $leaf -match '^vicki-lmb-test-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
