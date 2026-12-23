#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
# The caller owns a new, empty temporary directory and cleans it up on exit.
function Get-VickiArchive {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$DestinationDirectory)

    $ErrorActionPreference = 'Stop'
    $dir = Get-Item -LiteralPath $DestinationDirectory -Force
    if (!$dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        (Get-ChildItem -LiteralPath $dir.FullName -Force | Select-Object -First 1)) {
        throw 'The download folder must be an empty, regular directory.'
    }
    $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
    if (!(Test-Path -LiteralPath $curl -PathType Leaf)) {
        throw 'Windows curl.exe is unavailable. Supply the original archive with -VickiZip.'
    }
    $url = 'https://git.gtahub.st/Apolinario/vicki-love/releases/download/v1.3.1'
    $name = 'Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'
    # Pinned to Apolinario's SHA256SUMS.txt for the original seven volumes.
    $parts = @(
        '298c8fd39306ab282aefb4f0626309e5c2b12ac61b9f7cf66a3427ec95fea72a'
        '7a78c5b60d212625f82b1c0948bf122b4594440e468a3378adeadded9475e2b6'
        '7196ed37e61e52e380db93c889b817c3150cccc07ec8d5e2b9964dd0a65b3589'
        '861870fd50d9dff9ab87ffaae35be0bee4dda20ed8d1f3cb298016ae25c5a875'
        'b636eb2f581d444acc15cca2ccbf9c24522881d14b03f81b269af9857ecd65d2'
        '02436cdaf8ccf82789b34698771ec1f96ecbe6affd9db651f29d4c5198f29295'
        '46eef3bc9bea00aa6a808c6ad6e07d6fea1c79dc39c34c556bcef32197e909b9'
    )
    $zip = Join-Path $dir.FullName $name
    $output = [IO.File]::Open($zip, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
    try {
        for ($i = 0; $i -lt $parts.Count; $i++) {
            $suffix = '{0:D3}' -f ($i + 1)
            $part = Join-Path $dir.FullName $suffix
            $size = if ($i -eq 6) { 21975918 } else { 90000000 }
            Write-Host "Downloading original Vicki Love from git.gtahub.st ($($i+1)/7)"
            & $curl --disable --proto '=https' --proto-redir '=https' --fail --silent --show-error --location --retry 3 --connect-timeout 30 --speed-time 90 --speed-limit 1024 --max-filesize $size --output $part "$url/$name.$suffix"
            if ($LASTEXITCODE -ne 0) {
                throw "The original server could not supply part $suffix. Retry later or use -VickiZip."
            }
            $stream = [IO.File]::OpenRead($part)
            try {
                if ($stream.Length -ne $size -or (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -ne $parts[$i]) {
                    throw "Original Vicki Love part $suffix failed verification. Installation stopped."
                }
                $stream.Position = 0
                $stream.CopyTo($output)
            } finally { $stream.Dispose() }
            Remove-Item -LiteralPath $part
        }
    } finally { $output.Dispose() }
    # Install-Vicki verifies the combined ZIP before opening it.
    return $zip
}
