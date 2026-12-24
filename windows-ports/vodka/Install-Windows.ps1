#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Install Vicki Love 1.3.1 into an existing VODKA installation on Windows.
.PARAMETER DialogueDir
Opt in to the separate Vicki-VODKA v1.1.0 installer. Supply the extracted
directory containing Install-Vicki.ps1. No files are downloaded.
.PARAMETER CheckOnly
Check the supplied release and destination without installing anything.
#>
[CmdletBinding()]
param(
    [string]$VodkaDir = (Join-Path $env:LOCALAPPDATA 'VODKA'),
    [string]$VickiZip = (Join-Path $PSScriptRoot '..\victory\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'),
    [ValidateNotNullOrEmpty()][string]$DialogueDir,
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT' -or ![Environment]::Is64BitOperatingSystem) {
    throw 'VODKA support requires Windows x64.'
}

function Assert-GameClosed {
    if (Get-Process -Name 'vodka','vodka-vicki','vodka-vicki-*','game_scarlett_master' -ErrorAction SilentlyContinue) {
        throw 'Close the game before installing.'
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

if (!$CheckOnly) { Assert-GameClosed }
$root = (Get-Item -LiteralPath $VodkaDir -Force).FullName
Assert-PlainPath $root $true
$stock = Join-Path $root 'vodka.exe'
Assert-PlainPath $stock $false
if (![IO.File]::Exists($stock)) { throw 'Point -VodkaDir at the folder containing vodka.exe.' }
if (!(Test-Path -LiteralPath $VickiZip -PathType Leaf)) {
    throw 'Run victory\Download-Windows.cmd or supply the complete 1.3.1 ZIP with -VickiZip.'
}
$archive = (Get-Item -LiteralPath $VickiZip -Force).FullName

# The visual DLL already loads as a native mod. Only the dialogue path
# needs the separate installer. Keep it opt-in and pin each file it uses.
if ($PSBoundParameters.ContainsKey('DialogueDir')) {
    $adapter = (Get-Item -LiteralPath $DialogueDir -Force).FullName
    Assert-PlainPath $adapter $true
    Assert-PlainPath (Join-Path $adapter 'bin') $true
    $pins = @{
        'Install-Vicki.ps1' = 'fff0d52a306b6a7fb4424c0733d17b143591802c8c028e7218b939283672429d'
        'New-VickiCore.ps1' = '8821ce0503770bf34ee681cef975cdc88d533f7fc5c68e5a42b5efdb6dd6ecf8'
        'bin\VickiDialogue-1.1.dll' = 'c1ec187c921d0eb7479a89a2380a59b24b36e55ade374bd7290e65b9f7cbfcdb'
    }
    $handles = @()
    try {
        foreach ($file in $pins.Keys) {
            $path = Join-Path $adapter $file
            Assert-PlainPath $path $false
            if (![IO.File]::Exists($path)) { throw "Missing $file in the Vicki-VODKA v1.1.0 package." }
            $stream = [IO.File]::OpenRead($path)
            $handles += $stream
            if ((Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -ne $pins[$file]) {
                throw "Unexpected $file. Use the unmodified Vicki-VODKA v1.1.0 Windows package."
            }
        }
        # The pinned installer checks the original ZIP, voice bank, stock
        # core and destinations and creates a separate versioned core.
        & (Join-Path $adapter 'Install-Vicki.ps1') -VodkaDir $root -VickiZip $archive -CheckOnly:$CheckOnly
    } finally {
        foreach ($handle in $handles) { $handle.Dispose() }
    }
    return
}

$mods = Join-Path $root 'mods'
$target = Join-Path $mods 'vicki-love.dll'
Assert-PlainPath $mods $true
Assert-PlainPath $target $false
foreach ($other in 'mods\vicki-love.dll.disabled','mods\protagonist-swap.dll',
                    'mods\protagonist_swap.dll','mods\vicki-love.asi','plugins\vicki-love.asi') {
    if (Test-Path -LiteralPath (Join-Path $root $other)) {
        throw "Move the existing copy of $other outside the mod folders first."
    }
}

Add-Type -AssemblyName System.IO.Compression
$dllHash = 'e066b119b15d2ebb23e5e8e6655c26ebaf60da19047952810119db8b9e4ffddb'
$inputFile = [IO.File]::OpenRead($archive)
try {
    if ((Get-FileHash -InputStream $inputFile -Algorithm SHA256).Hash -ne
        '8d79bde85079ac71351958f49fc4b3ef0e8b5e10d67c01db6c7ef4ca3af36880') {
        throw 'Expected the complete Vicki Love VIctory 1.3.1 ZIP. Check the download and version.'
    }
    $inputFile.Position = 0
    $zip = [IO.Compression.ZipArchive]::new($inputFile, [IO.Compression.ZipArchiveMode]::Read)
    try {
        $entry = $zip.GetEntry('Vicki-Love/vicki-love.dll')
        if (!$entry) { throw 'The release is missing Vicki-Love/vicki-love.dll.' }
        if ([IO.File]::Exists($target)) {
            if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $dllHash) {
                throw "A different DLL already exists at $target. Back it up and move it aside first."
            }
            Write-Host 'Vicki Love 1.3.1 is already installed.'
            return
        }
        if ($CheckOnly) {
            Write-Host "Verified the archive. Ready to install $target"
            return
        }

        Assert-GameClosed
        Assert-PlainPath $root $true
        Assert-PlainPath $mods $true
        [void][IO.Directory]::CreateDirectory($mods)
        $tmp = Join-Path $mods ([guid]::NewGuid().ToString('N') + '.partial')
        $outputFile = [IO.File]::Open($tmp, 'CreateNew', 'Write')
        try {
            try {
                $source = $entry.Open()
                try { $source.CopyTo($outputFile) } finally { $source.Dispose() }
            } finally { $outputFile.Dispose() }
            if ((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ne $dllHash) {
                throw 'Character DLL verification failed.'
            }
            Assert-GameClosed
            [IO.File]::Move($tmp, $target)
        } finally {
            if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
        }
        Write-Host 'Enable Native mods and vicki-love.dll in VODKA. Select vodka.exe for original voices.'
    } finally { $zip.Dispose() }
} finally { $inputFile.Dispose() }
