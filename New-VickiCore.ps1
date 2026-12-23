#Requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-or-later
# Offline audio linking for two exact, unsigned Windows releases. Work on
# bytes in memory only. Install-Vicki verifies and saves a second file.
function New-VickiCore {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$StockPath)

    $ErrorActionPreference = 'Stop'
    $stock = [IO.File]::ReadAllBytes($StockPath)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $id = [BitConverter]::ToString($sha.ComputeHash($stock)).Replace('-','') }
    finally { $sha.Dispose() }
    switch ($id) {
        'B9DF5FB8354F0C940C2549E86C330996F026F0B571927F3E58C8B7A2148AA346' {
            $opus = 0x3bfe60
            $calls = 0x7e7b69, 0xfcc867
            $expected = 'B10CEEE12A81DC0292F0A656E82E7543EFDB1ADEFDA19F1D9F8B16855098C79E'
        }
        '286FD48DE30C2EE1638CFD88CF37002E3E44A0B69317090CFB2F46845283426D' {
            $opus = 0x39e870
            $calls = 0x1208f45, 0x12125f7
            $expected = '7B7B7DA00C0C6B980193596774C20A81EA43D83BEFAB45A1243F9141E3692D36'
        }
        default { throw 'Full dialogue needs the original Windows x64 VODKA 0.9.1 or 0.9.2 executable.' }
    }

    # Both builds have identical header layouts and 36 ordinary imports.
    # All addresses below are file offsets except the explicitly named RVAs.
    $opt = 0x128
    $text = $opt + 240
    $rdata = $text + 40
    $newHeader = $text + 5 * 40
    $raw = $stock.Length
    $image = [byte[]]::new($raw + 0x600)
    [Buffer]::BlockCopy($stock,0,$image,0,$raw)
    function Read-U32([int]$At) { [BitConverter]::ToUInt32($image,$At) }
    function Write-U32([int]$At,[uint32]$Number) {
        [BitConverter]::GetBytes($Number).CopyTo($image,$At)
    }
    function Write-Name([int]$At,[string]$Name) {
        [Text.Encoding]::ASCII.GetBytes($Name).CopyTo($image,$At)
    }
    $baseRva = Read-U32 ($opt+56)
    $textDelta = (Read-U32 ($text+12)) - (Read-U32 ($text+20))
    $dataDelta = (Read-U32 ($rdata+12)) - (Read-U32 ($rdata+20))
    $oldExports = (Read-U32 ($opt+112)) - $dataDelta
    $oldImports = (Read-U32 ($opt+120)) - $dataDelta
    if ((Read-U32 60) -ne 0x110 -or $image[0x116] -ne 5 -or
        (Read-U32 ($opt+144)) -ne 0 -or (Read-U32 ($opt+124)) -ne 740 -or
        (Read-U32 ($oldExports+20)) -ne 2 -or (Read-U32 ($oldExports+24)) -ne 2) {
        throw 'Unexpected VODKA image layout.'
    }

    # Keep the new import and export directories read-only and put the
    # loader's writeable address slot on a separate, non-executable page.
    $image[0x116] = 7
    Write-Name $newHeader '.vicki'
    Write-U32 ($newHeader+8) 0x400
    Write-U32 ($newHeader+12) $baseRva
    Write-U32 ($newHeader+16) 0x400
    Write-U32 ($newHeader+20) $raw
    Write-U32 ($newHeader+36) 0x40000040
    $addressRva = $baseRva+0x1000
    $iatHeader = $newHeader+40
    Write-Name $iatHeader '.vckiat'
    Write-U32 ($iatHeader+8) 16
    Write-U32 ($iatHeader+12) $addressRva
    Write-U32 ($iatHeader+16) 0x200
    Write-U32 ($iatHeader+20) ($raw+0x400)
    Write-U32 ($iatHeader+36) 3221225536
    Write-U32 ($opt+8) ((Read-U32 ($opt+8))+0x600)
    Write-U32 ($opt+56) ($baseRva+0x2000)

    # Preserve the original import descriptors and their IATs verbatim.
    # The final descriptor has its own lookup and address tables.
    [Buffer]::BlockCopy($stock,$oldImports,$image,$raw,720)
    Write-U32 ($opt+120) $baseRva
    Write-U32 ($opt+124) 760
    Write-U32 ($raw+720) ($baseRva+0x300)
    Write-U32 ($raw+732) ($baseRva+0x320)
    Write-U32 ($raw+736) $addressRva
    Write-U32 ($raw+0x300) ($baseRva+0x340)
    Write-U32 ($raw+0x400) ($baseRva+0x340)
    Write-Name ($raw+0x320) 'VickiDialogue-1.1.dll'
    Write-Name ($raw+0x342) 'VickiDecodeFloat'

    # Keep both D3D12 exports. Publish the unmodified libopus function as
    # the third named export so the dialogue DLL can call it normally.
    $exports = $raw+0x360
    $exportsRva = $baseRva+0x360
    Write-U32 ($opt+112) $exportsRva
    Write-U32 ($opt+116) 0x88
    [Buffer]::BlockCopy($stock,$oldExports,$image,$exports,20)
    # Export names must live in the same section as their directory.
    [Buffer]::BlockCopy($stock,($oldExports+60),$image,($exports+96),40)
    Write-U32 ($exports+12) ($exportsRva+96)
    Write-U32 ($exports+20) 3
    Write-U32 ($exports+24) 3
    Write-U32 ($exports+28) ($exportsRva+40)
    Write-U32 ($exports+32) ($exportsRva+52)
    Write-U32 ($exports+36) ($exportsRva+64)
    [Buffer]::BlockCopy($stock,($oldExports+40),$image,($exports+40),8)
    Write-U32 ($exports+52) ($exportsRva+106)
    Write-U32 ($exports+56) ($exportsRva+119)
    [Buffer]::BlockCopy($stock,($oldExports+56),$image,($exports+64),4)
    Write-U32 ($exports+48) $opus
    Write-U32 ($exports+60) ($exportsRva+72)
    $image[$exports+68] = 2
    Write-Name ($exports+72) 'VickiOpusDecodeFloat'

    # Standard AMD64 DLL import thunk at the aligned end of .text. Both
    # synchronous and worker paths retain the original libopus C ABI.
    $thunkOffset = ((Read-U32 ($text+8))+15) -band (-16)
    if ($thunkOffset+6 -gt (Read-U32 ($text+16))) { throw 'No room for audio import.' }
    $thunkRva = (Read-U32 ($text+12))+$thunkOffset
    $thunk = $thunkRva - $textDelta
    Write-U32 ($text+8) ($thunkOffset+6)
    $image[$thunk] = 0xff
    $image[$thunk+1] = 0x25
    Write-U32 ($thunk+2) ($addressRva-($thunkRva+6))
    foreach ($call in $calls) {
        $pos = $call - $textDelta
        if ($image[$pos] -ne 0xe8 -or ($call+5+[BitConverter]::ToInt32($stock,($pos+1))) -ne $opus) {
            throw 'Unexpected Opus call in VODKA.'
        }
        Write-U32 ($pos+1) ($thunkRva-($call+5))
    }

    $sha = [Security.Cryptography.SHA256]::Create()
    try { $result = [BitConverter]::ToString($sha.ComputeHash($image)).Replace('-','') }
    finally { $sha.Dispose() }
    if ($result -ne $expected) { throw "Dialogue core verification failed ($result)." }
    return ,$image
}
