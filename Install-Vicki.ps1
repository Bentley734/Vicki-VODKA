#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Installs Vicki Love 1.3.1 alongside VODKA 0.9.1 or 0.9.2 on Windows x64.
.DESCRIPTION
Full installation creates a separate core from your verified vodka.exe and
installs the included Vicki dialogue library. No compiler is needed.
Both modes download the original Vicki archive unless -VickiZip is supplied.
The installer leaves existing VODKA files and launcher settings untouched.
.PARAMETER VodkaDir
Folder containing the stock vodka.exe. Defaults to %LOCALAPPDATA%\VODKA.
.PARAMETER SourceZip
Select the optional source build and provide the original VODKA 0.9.1 source ZIP.
.PARAMETER FromSource
Install the legacy 0.9.1 core from out, running Build.ps1 if it is missing.
.PARAMETER VisualOnly
Install only the character and wardrobe DLL. No custom core or dialogue bank needed.
.PARAMETER VickiZip
Path to the complete original Vicki Love VIctory 1.3.1 archive for offline setup.
.PARAMETER CheckOnly
Verify inputs and destinations without building or installing. When explicitly
using -FromSource, this requires an existing build in out.
.EXAMPLE
.\Install-Vicki.ps1
.EXAMPLE
.\Install-Vicki.ps1 -VisualOnly
.EXAMPLE
.\Install-Vicki.ps1 -SourceZip 'D:\Downloads\vodka-0.9.1.zip'
.EXAMPLE
.\Install-Vicki.ps1 -CheckOnly
.EXAMPLE
.\Install-Vicki.ps1 -VodkaDir 'D:\VODKA' -VickiZip 'D:\Downloads\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'
#>
[CmdletBinding()]
param(
    [string]$VodkaDir = (Join-Path $env:LOCALAPPDATA 'VODKA'),
    [string]$VickiZip,
    [string]$SourceZip,
    [switch]$FromSource,
    [switch]$VisualOnly,
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT' -or ![Environment]::Is64BitOperatingSystem) {
    throw 'This release requires Windows x64.'
}
if ($SourceZip) { $FromSource = $true }
if ($VisualOnly -and $FromSource) {
    throw 'Use -VisualOnly by itself or omit it for a full source build.'
}
Add-Type -AssemblyName System.IO.Compression

function Assert-GameClosed {
    if (Get-Process -Name 'vodka','vodka-vicki','vodka-vicki-*','game_scarlett_master' -ErrorAction SilentlyContinue) {
        throw 'Close the game before installing. You can leave the launcher open.'
    }
}

function Assert-PlainPath([string]$Path, [bool]$Directory) {
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path -Force
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $item.PSIsContainer -ne $Directory) {
            throw "Expected a regular path without links at $Path"
        }
    }
}

if (!$CheckOnly) { Assert-GameClosed }
$root = (Get-Item -LiteralPath $VodkaDir -Force).FullName
Assert-PlainPath $root $true
Assert-PlainPath "$root\mods" $true
if (!$VisualOnly) {
    Assert-PlainPath "$root\Vicki-Love" $true
    Assert-PlainPath "$root\Vicki-Love\audio" $true
}
$stock = Join-Path $root 'vodka.exe'
if (![IO.File]::Exists($stock)) {
    throw "No vodka.exe in $root. Use -VodkaDir to specify the VODKA 0.9.1 or 0.9.2 installation folder."
}
Assert-PlainPath $stock $false
$stockHash = (Get-FileHash -LiteralPath $stock -Algorithm SHA256).Hash
$stockVersion = switch ($stockHash) {
    'b9df5fb8354f0c940c2549e86c330996f026f0b571927f3e58c8b7a2148aa346' { '0.9.1' }
    '286fd48de30c2ee1638cfd88cf37002e3e44a0b69317090cfb2f46845283426d' { '0.9.2' }
}
if (!$stockVersion) {
    if (!$VisualOnly) {
        throw 'Full dialogue needs an exact match for stock vodka.exe 0.9.1 or 0.9.2. Check -VodkaDir or choose character and wardrobe only.'
    }
    $changelog = Join-Path $root 'CHANGELOG.md'
    $version = if (Test-Path -LiteralPath $changelog -PathType Leaf) {
        Get-Content -LiteralPath $changelog -TotalCount 30 |
            Where-Object { $_ -match '^##\s+' } | Select-Object -First 1
    }
    if ($version -notmatch '^##\s+v?0\.9\.[12](?:\s|$)') {
        throw 'Cannot verify VODKA 0.9.1 or 0.9.2. Select the matching installation with -VodkaDir.'
    }
    Write-Warning 'The changelog indicates a supported release, but the core differs from the tested build. Installing visuals only.'
} else {
    Write-Host "Verified stock VODKA $stockVersion"
}
if ($FromSource -and $stockVersion -ne '0.9.1') {
    throw 'Source builds require VODKA 0.9.1. Omit -FromSource and -SourceZip to install full dialogue with VODKA 0.9.2.'
}

foreach ($conflict in 'plugins\vicki-love.asi','mods\vicki-love.asi','mods\vicki-love.dll.disabled',
                      'mods\protagonist-swap.dll','mods\protagonist_swap.dll') {
    if (Test-Path -LiteralPath (Join-Path $root $conflict)) {
        throw "Found $conflict. Back up and move that copy outside the mod folders before installing."
    }
}

$plan = @()
if (!$VisualOnly) {
    $plan += @{ File = 'Vicki-Love\audio\dialogue.bin'; Entry = 'Vicki-Love/audio/dialogue.bin'
                Hash = 'cb2bccdca5445914456003d41b98fd1f8142dfdbdb5f259d39615facb4cbe290' }
}
if ($FromSource) {
    $coreName = 'vodka-vicki.exe'
    $core = Join-Path $PSScriptRoot 'out\vodka-vicki.exe'
    $sums = Join-Path $PSScriptRoot 'out\SHA256SUMS.txt'
    if (![IO.File]::Exists($core) -or ![IO.File]::Exists($sums)) {
        if ($CheckOnly) {
            throw 'A source build check requires out\vodka-vicki.exe and out\SHA256SUMS.txt. Run .\Build.ps1 first or omit -SourceZip and -FromSource for normal setup.'
        }
        Write-Host 'Building the custom VODKA core locally...'
        & "$PSScriptRoot\Build.ps1" -SourceZip $SourceZip
        if (![IO.File]::Exists($core) -or ![IO.File]::Exists($sums)) {
            throw 'Build output is incomplete. Check the build log and retry, or use -VisualOnly.'
        }
    }
    $lines = @(Get-Content -LiteralPath $sums | Where-Object { $_ -match '^[a-f0-9]{64}  vodka-vicki\.exe$' })
    if ($lines.Count -ne 1) { throw 'Expected one vodka-vicki.exe entry in out\SHA256SUMS.txt. Rebuild with .\Build.ps1.' }
    $coreHash = $lines[0].Substring(0,64)
    if ((Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash -ne $coreHash) {
        throw 'Custom core verification failed. Rebuild with .\Build.ps1 and retry.'
    }
    $plan += @{ File = $coreName; Entry = $null; Source = $core; Hash = $coreHash }
} elseif (!$VisualOnly) {
    $dllName = 'VickiDialogue-1.1.dll'
    $dll = Join-Path $PSScriptRoot "bin\$dllName"
    $dllHash = 'c1ec187c921d0eb7479a89a2380a59b24b36e55ade374bd7290e65b9f7cbfcdb'
    $helper = Join-Path $PSScriptRoot 'New-VickiCore.ps1'
    if (![IO.File]::Exists($dll) -or ![IO.File]::Exists($helper)) {
        throw 'Full dialogue needs the packaged Windows release. Download and extract the complete ZIP from https://github.com/Bentley734/Vicki-VODKA/releases/latest/download/Vicki-VODKA-Windows-x64.zip then run Install.cmd.'
    }
    Assert-PlainPath "$PSScriptRoot\bin" $true
    Assert-PlainPath $dll $false
    Assert-PlainPath $helper $false
    if ((Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash -ne $dllHash) {
        throw "Verification failed for bin\$dllName. Download a fresh copy of the Windows release."
    }
    . $helper
    $coreBytes = New-VickiCore -StockPath $stock
    if ($coreBytes -isnot [byte[]] -or !$coreBytes.Length) {
        throw 'Unable to prepare the Vicki core. Restore the complete Windows release and try again.'
    }
    $coreStream = [IO.MemoryStream]::new($coreBytes, $false)
    try { $coreHash = (Get-FileHash -InputStream $coreStream -Algorithm SHA256).Hash }
    finally { $coreStream.Dispose() }
    $coreName = "vodka-vicki-$stockVersion.exe"
    $plan += @{ File = $dllName; Entry = $null; Source = $dll; Hash = $dllHash }
    $plan += @{ File = $coreName; Entry = $null; Bytes = $coreBytes; Hash = $coreHash }
}
# Install the visual DLL last so a full install has the dialogue files in place first.
$plan += @{ File = 'mods\vicki-love.dll'; Entry = 'Vicki-Love/vicki-love.dll'
            Hash = 'e066b119b15d2ebb23e5e8e6655c26ebaf60da19047952810119db8b9e4ffddb' }
foreach ($part in $plan) {
    $part.Destination = Join-Path $root $part.File
    Assert-PlainPath $part.Destination $false
    $part.Present = [IO.File]::Exists($part.Destination)
    if ($part.Present) {
        if ((Get-FileHash -LiteralPath $part.Destination -Algorithm SHA256).Hash -ne $part.Hash) {
            throw "Different file at $($part.Destination). Back it up and move it aside first."
        }
        Write-Host "Already verified  $($part.File)"
    } else {
        Write-Host "Ready to add      $($part.File)"
    }
}

$scratch = $null
$zipFile = $null
$archive = $null
try {
    if (!$VickiZip) {
        . (Join-Path $PSScriptRoot 'Get-VickiArchive.ps1')
        $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
        $leaf = 'Vicki-VODKA-' + [guid]::NewGuid().ToString('N')
        $scratch = (New-Item -ItemType Directory -Path (Join-Path $tempRoot $leaf)).FullName
        $VickiZip = Get-VickiArchive -DestinationDirectory $scratch
    }
    $zipPath = (Get-Item -LiteralPath $VickiZip -Force).FullName
    $zipFile = [IO.File]::OpenRead($zipPath)
    $zipHash = '8d79bde85079ac71351958f49fc4b3ef0e8b5e10d67c01db6c7ef4ca3af36880'
    if ((Get-FileHash -InputStream $zipFile -Algorithm SHA256).Hash -ne $zipHash) {
        throw 'Expected the complete original Vicki Love VIctory 1.3.1 ZIP. Check for an incomplete download or an individual split part.'
    }
    $zipFile.Position = 0
    $archive = [IO.Compression.ZipArchive]::new($zipFile, [IO.Compression.ZipArchiveMode]::Read)
    foreach ($part in $plan) {
        if ($part.Entry -and !$archive.GetEntry($part.Entry)) { throw "Missing $($part.Entry) in archive." }
    }
    if ($CheckOnly) {
        Write-Host 'Verified the requested files, original archive and destination paths. No files installed.'
        return
    }

    Assert-GameClosed
    # The launcher can update the core while the original archive downloads.
    Assert-PlainPath $root $true
    Assert-PlainPath $stock $false
    if ((Get-FileHash -LiteralPath $stock -Algorithm SHA256).Hash -ne $stockHash) {
        throw 'vodka.exe changed during setup. Restart the installer to check the new version.'
    }
    Assert-PlainPath "$root\mods" $true
    if (!$VisualOnly) {
        Assert-PlainPath "$root\Vicki-Love" $true
        Assert-PlainPath "$root\Vicki-Love\audio" $true
    }
    foreach ($part in $plan) {
        if ($part.Present) { continue }
        $dir = [IO.Path]::GetDirectoryName($part.Destination)
        [IO.Directory]::CreateDirectory($dir) | Out-Null
        $tmp = Join-Path $dir ([guid]::NewGuid().ToString('N') + '.partial')
        $outFile = [IO.File]::Open($tmp, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        try {
            try {
                if ($part.Entry) {
                    $source = $archive.GetEntry($part.Entry).Open()
                } elseif ($part.ContainsKey('Bytes')) {
                    $source = [IO.MemoryStream]::new($part.Bytes, $false)
                } else {
                    $source = [IO.File]::OpenRead($part.Source)
                }
                try { $source.CopyTo($outFile) } finally { $source.Dispose() }
            } finally { $outFile.Dispose() }
            if ((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash -ne $part.Hash) {
                throw "Verification failed for $($part.File)."
            }
            Assert-GameClosed
            [IO.File]::Move($tmp, $part.Destination)
            Write-Host "Installed         $($part.File)"
        } finally {
            if ([IO.File]::Exists($tmp)) { Remove-Item -LiteralPath $tmp -Force }
        }
    }
    if ($VisualOnly) {
        Write-Host 'Character and wardrobe installed. The original game voices remain on the stock core.'
    } else {
        Write-Host "In Settings > Launcher > Folders > VODKA core, select $root\$coreName"
        Write-Host 'Keep vodka.exe for updates.'
    }
    Write-Host 'Enable Native mods and vicki-love.dll in Mods.'
} finally {
    if ($archive) { $archive.Dispose() }
    if ($zipFile) { $zipFile.Dispose() }
    if ($scratch -and (Test-Path -LiteralPath $scratch -PathType Container)) {
        $resolved = (Resolve-Path -LiteralPath $scratch).ProviderPath
        if ($resolved -eq (Join-Path $tempRoot $leaf) -and $leaf -match '^Vicki-VODKA-[a-f0-9]{32}$') {
            Assert-PlainPath $resolved $true
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
