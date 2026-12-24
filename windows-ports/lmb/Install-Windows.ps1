#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Install Vicki Love 1.3.1 in LarpMoreBetter on Windows x64.
.PARAMETER LmbDir
LMB installation root, the folder containing bin.
.PARAMETER DialoguePlugin
Opt in to dialogue with a trusted local build of Vicki-LMB.asi.
The installer checks the file format, not its provenance.
.PARAMETER CheckOnly
Validate the installation plan without writing any files.
#>
[CmdletBinding()]
param(
    [string]$LmbDir = (Join-Path $env:LOCALAPPDATA 'larp-more-better'),
    [string]$VickiZip = (Join-Path $PSScriptRoot '..\victory\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'),
    [ValidateNotNullOrEmpty()][string]$DialoguePlugin,
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT' -or ![Environment]::Is64BitOperatingSystem) {
    throw 'LMB support requires Windows x64.'
}

function Assert-GameClosed {
    foreach ($process in Get-Process -Name 'larp','larp-znver5' -ErrorAction SilentlyContinue) {
        if (!$process.Path -or [IO.Path]::GetDirectoryName($process.Path) -eq $bin) {
            throw 'Close the game before installing.'
        }
    }
}

function Assert-PlainPath([string]$Path, [bool]$Directory) {
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path -Force
        if ($item.PSIsContainer -ne $Directory -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Unexpected file type or link at $Path"
        }
    }
}

function Get-Digest([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function Assert-DialoguePlugin([string]$Path) {
    # Catch an accidental selection of the VODKA adapter or another ASI.
    # Never load or execute a plugin to inspect it.
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 64 -and [BitConverter]::ToUInt16($bytes,0) -eq 0x5a4d) {
        $pe = [BitConverter]::ToUInt32($bytes,60)
        if ($pe -le ($bytes.Length - 26) -and [BitConverter]::ToUInt32($bytes,$pe) -eq 0x4550 -and
            [BitConverter]::ToUInt16($bytes,$pe+4) -eq 0x8664 -and
            ([BitConverter]::ToUInt16($bytes,$pe+22) -band 0x2000) -and
            [BitConverter]::ToUInt16($bytes,$pe+24) -eq 0x20b) {
            $text = [Text.Encoding]::ASCII.GetString($bytes)
            if ($text.Contains('Vicki-LMB') -and $text.Contains('vise_plugin_init') -and
                $text.Contains('vise_plugin_shutdown')) { return }
        }
    }
    throw 'Expected a Windows x64 Vicki-LMB.asi build with VISE entry points.'
}

$root = (Get-Item -LiteralPath $LmbDir -Force).FullName
$bin = Join-Path $root 'bin'
if (!$CheckOnly) { Assert-GameClosed }
Assert-PlainPath $root $true
Assert-PlainPath $bin $true
$dialogue = $PSBoundParameters.ContainsKey('DialoguePlugin')
$cores = @{
    'larp.exe' = 'b5c223483973cadf346830588501bda7d236e008aa8fbc70b55db7ea39efda3d'
    'larp-znver5.exe' = 'cde07a26fa27976267251d26699509898adb6dcdcd6ea228aff314637f8909b7'
}
$found = $false
foreach ($name in $cores.Keys) {
    $path = Join-Path $bin $name
    if (![IO.File]::Exists($path)) { continue }
    $found = $true
    if ($dialogue -and (Get-Digest $path) -ne $cores[$name]) {
        throw "Dialogue requires the stock LMB 0.8.1 core. Unexpected $name."
    }
}
if (!$found) { throw 'Point -LmbDir at the LMB folder containing bin\larp.exe or bin\larp-znver5.exe.' }

$dll = Join-Path $bin 'mods\vicki-love.dll'
$plugin = Join-Path $bin 'plugins\Vicki-LMB.asi'
$bank = Join-Path $bin 'Vicki-Love\audio\dialogue.bin'
$files = @(
    @{ Target = $dll; Entry = 'Vicki-Love/vicki-love.dll'
       Hash = 'e066b119b15d2ebb23e5e8e6655c26ebaf60da19047952810119db8b9e4ffddb' }
)
if ($dialogue) {
    foreach ($file in 'vise_core.dll','xinput1_4.dll','vise-bundle.json') {
        if (![IO.File]::Exists((Join-Path $bin $file))) {
            throw "Install and enable VISE in LMB before adding dialogue. Missing bin\$file."
        }
    }
    $sourcePlugin = (Get-Item -LiteralPath $DialoguePlugin -Force).FullName
    Assert-PlainPath $sourcePlugin $false
    Assert-DialoguePlugin $sourcePlugin
    $files += @(
        @{ Target = $bank; Entry = 'Vicki-Love/audio/dialogue.bin'
           Hash = 'cb2bccdca5445914456003d41b98fd1f8142dfdbdb5f259d39615facb4cbe290' }
        @{ Target = $plugin; Hash = (Get-Digest $sourcePlugin) }
    )
}

# LMB searches three native mod folders and VISE has its own plugins folder.
$folders = @((Join-Path $root 'mods'), (Join-Path $bin 'mods'), (Join-Path $env:LOCALAPPDATA 'larp\mods'),
             (Join-Path $bin 'plugins'), (Join-Path $bin 'plugins\.disabled'))
foreach ($folder in $folders) {
    Assert-PlainPath $folder $true
    if (![IO.Directory]::Exists($folder)) { continue }
    foreach ($item in Get-ChildItem -LiteralPath $folder -Force) {
        if ($item.FullName -eq $dll -or $item.FullName -eq $plugin) { continue }
        if ($item.Name -match '^(vicki-love|protagonist[-_]swap)\.(dll|asi)(\.disabled)?$' -or
            ($dialogue -and $item.Name -match '^Vicki-LMB\.(dll|asi)(\.disabled)?$')) {
            throw "Move the existing copy outside the mod folders first: $($item.FullName)"
        }
    }
}
if ($dialogue) {
    Assert-PlainPath (Join-Path $bin 'Vicki-Love') $true
    Assert-PlainPath (Join-Path $bin 'Vicki-Love\audio') $true
}
foreach ($file in $files) {
    Assert-PlainPath $file.Target $false
    if ([IO.File]::Exists($file.Target)) {
        if ((Get-Digest $file.Target) -ne $file.Hash) {
            throw "A different file already exists at $($file.Target). Back it up and move it aside first."
        }
        $file.Skip = $true
    }
}
if (!(Test-Path -LiteralPath $VickiZip -PathType Leaf)) {
    throw 'Run victory\Download-Windows.cmd or supply the complete 1.3.1 ZIP with -VickiZip.'
}
Add-Type -AssemblyName System.IO.Compression
$zip = $null
$inputFile = [IO.File]::OpenRead((Get-Item -LiteralPath $VickiZip -Force).FullName)
try {
    if ((Get-FileHash -InputStream $inputFile -Algorithm SHA256).Hash -ne
        '8d79bde85079ac71351958f49fc4b3ef0e8b5e10d67c01db6c7ef4ca3af36880') {
        throw 'Expected the complete Vicki Love VIctory 1.3.1 ZIP. Check the download and version.'
    }
    $inputFile.Position = 0
    $zip = [IO.Compression.ZipArchive]::new($inputFile, [IO.Compression.ZipArchiveMode]::Read)
    foreach ($file in $files) {
        if ($file.Entry -and !$zip.GetEntry($file.Entry)) { throw "Missing $($file.Entry)." }
        if ($file.Skip) { Write-Host "Already installed $($file.Target)" }
        else { Write-Host "Ready to install $($file.Target)" }
    }
    if ($CheckOnly) { return }

    # Stage everything before enabling anything. Move never replaces an existing file.
    foreach ($file in $files) {
        if ($file.Skip) { continue }
        $dir = [IO.Path]::GetDirectoryName($file.Target)
        [void][IO.Directory]::CreateDirectory($dir)
        $tmp = Join-Path $dir ([guid]::NewGuid().ToString('N') + '.partial')
        $outputFile = [IO.File]::Open($tmp, 'CreateNew', 'Write')
        $file.Temp = $tmp
        try {
            if ($file.Entry) { $source = $zip.GetEntry($file.Entry).Open() }
            else { $source = [IO.File]::OpenRead($sourcePlugin) }
            try { $source.CopyTo($outputFile) } finally { $source.Dispose() }
        } finally { $outputFile.Dispose() }
        if ((Get-Digest $tmp) -ne $file.Hash) { throw "Verification failed for $($file.Target)." }
    }
    Assert-GameClosed
    foreach ($file in $files) {
        if (!$file.Skip) { [IO.File]::Move($file.Temp, $file.Target) }
    }
    Write-Host 'Vicki Love is installed. Leave Clean Session off in LMB.'
} finally {
    if ($zip) { $zip.Dispose() }
    $inputFile.Dispose()
    foreach ($file in $files) {
        if ($file.Temp -and [IO.File]::Exists($file.Temp)) { [IO.File]::Delete($file.Temp) }
    }
}
