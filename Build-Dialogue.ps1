#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
# Developer-only DLL build. The Windows release already includes this file.
[CmdletBinding()]
param(
    [switch]$Test,
    [string]$Bank,
    [switch]$Offline
)
$ErrorActionPreference = 'Stop'
if ($Bank) { $Bank = (Get-Item -LiteralPath $Bank).FullName }
$prevFlags = $env:CARGO_ENCODED_RUSTFLAGS
$prevBank = $env:VICKI_TEST_BANK
$cache = if ($env:CARGO_HOME) { $env:CARGO_HOME } else { Join-Path $HOME '.cargo' }
$buildDir = Join-Path $PSScriptRoot 'target'
$bin = Join-Path $PSScriptRoot 'bin'
$options = @('--release', '--locked', '--target', 'x86_64-pc-windows-msvc', '--target-dir', $buildDir)
if ($Offline) { $options += '--offline' }
Push-Location -LiteralPath "$PSScriptRoot\dialogue"
try {
    $env:CARGO_ENCODED_RUSTFLAGS = @(
        "--remap-path-prefix=$PSScriptRoot=/vicki",
        "--remap-path-prefix=$HOME=/home/builder",
        "--remap-path-prefix=$cache=/cargo",
        '-C','link-arg=/Brepro','-C','link-arg=/PDBALTPATH:%_PDB%'
    ) -join [char]31
    cargo build @options
    if ($LASTEXITCODE) { throw 'Dialogue build failed.' }
    if ($Test -or $Bank) {
        $tests = @('--nocapture')
        if ($Bank) {
            $env:VICKI_TEST_BANK = $Bank
            $tests += '--include-ignored'
        }
        cargo test @options -- @tests
        if ($LASTEXITCODE) { throw 'Dialogue tests failed.' }
    }
    [IO.Directory]::CreateDirectory($bin) | Out-Null
    $file = "$bin\VickiDialogue-1.1.dll"
    Copy-Item -LiteralPath "$buildDir\x86_64-pc-windows-msvc\release\vicki_dialogue.dll" -Destination $file -Force
    $digest = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Host "$digest  $file"
} finally {
    $env:CARGO_ENCODED_RUSTFLAGS = $prevFlags
    $env:VICKI_TEST_BANK = $prevBank
    Pop-Location
}
