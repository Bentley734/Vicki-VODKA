#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
<#
.SYNOPSIS
Installs Vicki Love 1.3.1 alongside VODKA 0.9.1 on Windows x64.
.DESCRIPTION
Full installation uses the custom core in out or runs Build.ps1 to prepare it.
Both modes download the original Vicki archive unless -VickiZip is supplied.
The installer leaves existing VODKA files and launcher settings untouched.
.PARAMETER VodkaDir
Folder containing the stock vodka.exe. Defaults to %LOCALAPPDATA%\VODKA.
.PARAMETER SourceZip
Original VODKA 0.9.1 source ZIP to pass to Build.ps1 if the custom core is missing.
.PARAMETER VisualOnly
Install only the character and wardrobe DLL. No custom core or dialogue bank needed.
.PARAMETER VickiZip
Path to the complete original Vicki Love VIctory 1.3.1 archive. Use with
-VisualOnly or an already built core for a fully offline installation.
.PARAMETER CheckOnly
Verify inputs and destinations without building or installing. Full checks need
an existing build in out. Omit -VickiZip to also test the temporary download.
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
    [switch]$VisualOnly,
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT' -or ![Environment]::Is64BitOperatingSystem) {
    throw 'This release requires Windows x64.'
}
Add-Type -AssemblyName System.IO.Compression

function Assert-GameClosed {
    if (Get-Process -Name 'vodka','vodka-vicki','game_scarlett_master' -ErrorAction SilentlyContinue) {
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
    throw "No vodka.exe in $root. Use -VodkaDir to specify the VODKA 0.9.1 installation folder."
}
Assert-PlainPath $stock $false
$stockHash = 'b9df5fb8354f0c940c2549e86c330996f026f0b571927f3e58c8b7a2148aa346'
if ((Get-FileHash -LiteralPath $stock -Algorithm SHA256).Hash -ne $stockHash) {
    $changelog = Join-Path $root 'CHANGELOG.md'
    $version = if (Test-Path -LiteralPath $changelog -PathType Leaf) {
        Get-Content -LiteralPath $changelog -TotalCount 30 |
            Where-Object { $_ -match '^##\s+' } | Select-Object -First 1
    }
    if ($version -notmatch '^##\s+v?0\.9\.1(?:\s|$)') {
        throw 'Cannot verify VODKA 0.9.1. Select the matching installation with -VodkaDir.'
    }
    Write-Warning 'The changelog indicates VODKA 0.9.1, but the core differs from the tested build.'
}

foreach ($conflict in 'plugins\vicki-love.asi','mods\vicki-love.asi','mods\vicki-love.dll.disabled',
                      'mods\protagonist-swap.dll','mods\protagonist_swap.dll') {
    if (Test-Path -LiteralPath (Join-Path $root $conflict)) {
        throw "Found $conflict. Back up and move that copy outside the mod folders before installing."
    }
}

$plan = @()
if (!$VisualOnly) {
    $core = Join-Path $PSScriptRoot 'out\vodka-vicki.exe'
    $sums = Join-Path $PSScriptRoot 'out\SHA256SUMS.txt'
    if (![IO.File]::Exists($core) -or ![IO.File]::Exists($sums)) {
        if ($CheckOnly) {
            throw 'Full checks require out\vodka-vicki.exe and out\SHA256SUMS.txt. Run .\Build.ps1 -SourceZip "D:\Downloads\vodka-0.9.1.zip" with your source path, omit -SourceZip for an existing source tree, or check the DLL alone with -VisualOnly -CheckOnly.'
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
    $plan += @{ File = 'Vicki-Love\audio\dialogue.bin'; Entry = 'Vicki-Love/audio/dialogue.bin'
                Hash = 'cb2bccdca5445914456003d41b98fd1f8142dfdbdb5f259d39615facb4cbe290' }
    $plan += @{ File = 'vodka-vicki.exe'; Entry = $null; Hash = $coreHash }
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
    foreach ($part in $plan) {
        if ($part.Present) { continue }
        $dir = [IO.Path]::GetDirectoryName($part.Destination)
        [IO.Directory]::CreateDirectory($dir) | Out-Null
        $tmp = Join-Path $dir ([guid]::NewGuid().ToString('N') + '.partial')
        $outFile = [IO.File]::Open($tmp, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        try {
            try {
                $source = if ($part.Entry) { $archive.GetEntry($part.Entry).Open() } else { [IO.File]::OpenRead($core) }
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
        Write-Host "In Settings > Launcher > Folders > VODKA core, select $root\vodka-vicki.exe"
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
