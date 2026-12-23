# Build Vicki-VODKA locally against a user-supplied VODKA 0.9.1 checkout.
#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
[CmdletBinding()]
param(
    [string] $SourceZip,
    [switch] $Offline,
    [switch] $Test
)
$ErrorActionPreference = 'Stop'
$base = $PSScriptRoot
$tree = Join-Path $base 'vodka'
$output = Join-Path $base 'out'
$expected = 'b02c0efb26a5dcbdfb31e4a00b5b210f41729559ce5d197c7f51d90c705fa7c6'
function Add-VickiIntegration([string]$Folder) {
    # Apply the four fixed, zero-context source edits without requiring Git.
    $files = @('apps/larp/src/mods.rs','crates/larp-hle/src/modules/apu.rs','crates/larp-hle/Cargo.toml','Cargo.lock')
    $utf8 = [Text.UTF8Encoding]::new($false)
    $patch = [IO.File]::ReadAllLines("$base\port\vicki.patch")
    $idx = 0
    foreach ($name in $files) {
        if ($patch[$idx] -cne "--- a/$name" -or $patch[$idx+1] -cne "+++ b/$name") { throw "Invalid header for $name" }
        $idx += 2
        $path = Join-Path $Folder $name
        $lines = [Collections.Generic.List[string]]::new()
        $lines.AddRange([IO.File]::ReadAllLines($path))
        while ($idx -lt $patch.Length -and $patch[$idx] -match '^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@$') {
            $at = [int]$Matches[1] - 1
            $idx++
            while ($idx -lt $patch.Length -and $patch[$idx] -notmatch '^(--- a/|@@ )') {
                $row = $patch[$idx]
                if ($row.StartsWith('+')) {
                    $lines.Insert($at, $row.Substring(1))
                    $at++
                } elseif ($row.StartsWith('-') -and $lines[$at] -ceq $row.Substring(1)) {
                    $lines.RemoveAt($at)
                } else { throw "Patch mismatch in $name at patch line $($idx+1)" }
                $idx++
            }
        }
        [IO.File]::WriteAllText($path, ($lines -join [char]10) + [char]10, $utf8)
    }
    if ($idx -ne $patch.Length) { throw 'Unexpected extra patch data' }
    Copy-Item -LiteralPath "$base\port\key.rs","$base\port\vicki.rs" -Destination "$Folder\crates\larp-hle\src\modules\apu"
}
if (-not (Test-Path -LiteralPath $tree)) {
    if (!$SourceZip) { $SourceZip = Join-Path $base 'vodka-0.9.1.zip' }
    if (!(Test-Path -LiteralPath $SourceZip -PathType Leaf)) {
        throw 'Full dialogue needs your VODKA 0.9.1 source ZIP. See BUILDING.md or use -VisualOnly with Install-Vicki.ps1.'
    }
    if ((Get-FileHash -LiteralPath $SourceZip -Algorithm SHA256).Hash -ne $expected) {
        throw 'Unexpected VODKA source hash. Use the complete Vicki-VODKA source release.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path -LiteralPath $SourceZip).Path, $base)
    Add-VickiIntegration $tree
}
if (-not (Test-Path -LiteralPath "$tree\crates\larp-hle\src\modules\apu\vicki.rs")) {
    throw 'The Vicki audio module is missing from the source tree.'
}
[IO.Directory]::CreateDirectory($output) | Out-Null
Push-Location -LiteralPath $tree
try {
    $cargoHome = if ($env:CARGO_HOME) { $env:CARGO_HOME } else { Join-Path $HOME '.cargo' }
    $flags = @('-C', 'target-cpu=x86-64-v3',
        "--remap-path-prefix=$base=/src",
        "--remap-path-prefix=$HOME=/home/builder",
        "--remap-path-prefix=$cargoHome=/cargo")
    $env:CARGO_ENCODED_RUSTFLAGS = $flags -join [char]31
    $env:CARGO_PROFILE_RELEASE_DEBUG = '0'
    $env:CARGO_PROFILE_RELEASE_LTO = 'off'
    $env:CARGO_PROFILE_RELEASE_CODEGEN_UNITS = '16'
    $env:VODKA_BUILD_ID = 'dev'
    $env:CARGO_TARGET_DIR = Join-Path $tree 'target'
    $options = @('--locked', '--release')
    if ($Offline) { $options += '--offline' }
    $libraries = @{}
    cargo build @options -p larp --bin vodka --message-format=json-render-diagnostics |
        ForEach-Object {
            $obj = $_ | ConvertFrom-Json
            if ($obj.reason -eq 'compiler-artifact' -and $obj.target.name -in 'kodecs_opus','sha2','tracing') {
                $libraries[$obj.target.name] = $obj.filenames | Where-Object { $_.EndsWith('.rlib') } | Select-Object -First 1
            }
        }
    if ($LASTEXITCODE) { throw 'VODKA build failed' }
    Copy-Item -LiteralPath "$tree\target\release\vodka.exe" -Destination "$output\vodka-vicki.exe" -Force
    $h = (Get-FileHash -LiteralPath "$output\vodka-vicki.exe").Hash.ToLowerInvariant()
    "$h  vodka-vicki.exe" | Set-Content -LiteralPath "$output\SHA256SUMS.txt" -Encoding ASCII
    if ($Test) {
        cargo test @options -p larp --bin vodka 'mods::tests'
        if ($LASTEXITCODE) { throw 'Loader tests failed' }
        cargo test @options -p larp-hle --lib 'modules::apu::'
        if ($LASTEXITCODE) { throw 'Audio processing tests failed' }
        $deps = "$tree\target\release\deps"
        $extern = @()
        foreach ($name in 'kodecs_opus','sha2','tracing') {
            if (!$libraries[$name]) { throw "Missing $name library from cargo build" }
            $extern += @('--extern', "$name=$($libraries[$name])")
        }
        rustc --edition 2024 --test -C opt-level=3 -C target-cpu=x86-64-v3 -L "dependency=$deps" @extern "$base\audio-check.rs" -o "$output\audio-check.exe"
        if ($LASTEXITCODE) { throw 'Audio test compilation failed' }
        if (Test-Path -LiteralPath "$output\Vicki-Love\audio\dialogue.bin") {
            & "$output\audio-check.exe" --nocapture
            if ($LASTEXITCODE) { throw 'Dialogue tests failed' }
        } else {
            Write-Warning 'Two dialogue tests skipped. See BUILDING.md for the original bank location.'
        }
    }
    Write-Host "Built $output\vodka-vicki.exe"
} finally {
    Pop-Location
}
