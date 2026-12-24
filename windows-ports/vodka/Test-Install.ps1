#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
# Offline integration tests using local copies of the original releases.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$StockExe,
    [Parameter(Mandatory)][string]$VickiZip,
    [string]$DialogueDir
)
$ErrorActionPreference = 'Stop'
$installer = Join-Path $PSScriptRoot 'Install-Windows.ps1'
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$leaf = 'vicki-test-' + [guid]::NewGuid().ToString('N')
$work = Join-Path $temp $leaf
[void](New-Item -ItemType Directory -Path $work)

function Assert-Hash([string]$File, [string]$Expected) {
    if ((Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -ne $Expected) {
        throw "Unexpected content in $File"
    }
}
function Assert-Rejected([scriptblock]$Action, [string]$Message) {
    try { & $Action }
    catch {
        if ($_.Exception.Message -notlike $Message) { throw }
        return
    }
    throw "Expected rejection matching $Message"
}

try {
    $root = Join-Path $work 'VODKA test [portable]'
    [void][IO.Directory]::CreateDirectory($root)
    $stock = Join-Path $root 'vodka.exe'
    $original = (Get-FileHash -LiteralPath $StockExe -Algorithm SHA256).Hash
    Copy-Item -LiteralPath $StockExe -Destination $stock
    $options = @{ VodkaDir = $root; VickiZip = $VickiZip }
    $dll = Join-Path $root 'mods\vicki-love.dll'
    $visualHash = 'e066b119b15d2ebb23e5e8e6655c26ebaf60da19047952810119db8b9e4ffddb'

    $badZip = Join-Path $work 'bad.zip'
    [IO.File]::WriteAllText($badZip, 'incomplete')
    Assert-Rejected { & $installer -VodkaDir $root -VickiZip $badZip } 'Expected the complete*'
    $invalid = Join-Path $work 'invalid-adapter'
    [void][IO.Directory]::CreateDirectory("$invalid\bin")
    foreach ($name in 'Install-Vicki.ps1','New-VickiCore.ps1','bin\VickiDialogue-1.1.dll') {
        [IO.File]::WriteAllText((Join-Path $invalid $name), 'throw "Unexpected execution"')
    }
    Assert-Rejected { & $installer @options -DialogueDir $invalid } 'Unexpected *Use the unmodified*'
    & $installer @options -CheckOnly
    if (Test-Path -LiteralPath "$root\mods") { throw 'Check created a mod folder.' }

    & $installer @options
    Assert-Hash $dll $visualHash
    if ((Get-ChildItem -LiteralPath $root -File -Recurse -Force).Count -ne 2) {
        throw 'Visual install added extra files.'
    }
    $ini = Join-Path $root 'mods\protagonist-swap.ini'
    [IO.File]::WriteAllText($ini, 'mod = off')
    $iniHash = (Get-FileHash -LiteralPath $ini).Hash
    & $installer @options
    [IO.File]::Move($dll, "$dll.disabled")
    Assert-Rejected { & $installer @options } 'Move the existing copy*'
    [IO.File]::WriteAllText($dll, 'unrelated')
    [IO.File]::Move("$dll.disabled", (Join-Path $work 'original.dll'))
    Assert-Rejected { & $installer @options } 'A different DLL*'
    if ([IO.File]::ReadAllText($dll) -ne 'unrelated') { throw 'Replaced conflicting DLL.' }
    [IO.File]::Move($dll, (Join-Path $work 'conflict.dll'))
    [IO.File]::Move((Join-Path $work 'original.dll'), $dll)

    if ($DialogueDir) {
        $options.DialogueDir = $DialogueDir
        & $installer @options -CheckOnly
        if (Test-Path -LiteralPath "$root\Vicki-Love") { throw 'Check installed the voice bank.' }
        & $installer @options
        & $installer @options
        Assert-Hash "$root\Vicki-Love\audio\dialogue.bin" 'cb2bccdca5445914456003d41b98fd1f8142dfdbdb5f259d39615facb4cbe290'
        Assert-Hash "$root\VickiDialogue-1.1.dll" 'c1ec187c921d0eb7479a89a2380a59b24b36e55ade374bd7290e65b9f7cbfcdb'
        $cores = @(Get-ChildItem -LiteralPath $root -File -Filter 'vodka-vicki-*.exe')
        if ($cores.Count -ne 1) { throw 'Expected one versioned dialogue core.' }
        switch ($cores[0].Name) {
            'vodka-vicki-0.9.1.exe' { Assert-Hash $cores[0].FullName 'b10ceee12a81dc0292f0a656e82e7543efdb1adefda19f1d9f8b16855098c79e' }
            'vodka-vicki-0.9.2.exe' { Assert-Hash $cores[0].FullName '7b7b7da00c0c6b980193596774c20a81ea43d83befab45a1243f9141e3692d36' }
            default { throw 'Unexpected core version.' }
        }
    }
    Assert-Hash $stock $original
    Assert-Hash $ini $iniHash
    Assert-Hash $dll $visualHash
    Write-Host 'VODKA installation checks passed.'
} finally {
    $resolved = (Resolve-Path -LiteralPath $work).ProviderPath
    if ($resolved -eq (Join-Path $temp $leaf) -and $leaf -match '^vicki-test-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
