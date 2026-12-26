# Windows integration sources

These are Bentley734's LMB and VODKA contributions to [Apolinario's Vicki Love](https://git.gtahub.st/Apolinario/vicki-love), preserved from [the Windows branch](https://git.gtahub.st/LSDMTHC/vicki-love/commit/0eb0a6517fd8e438d5307d80f9c6cec2745f4adf). Credit for the wardrobe goes to **KLVS and Z-ROX**. See [the notice](NOTICE-Z-ROX.md) and [license](LICENSE). The main [VODKA build](../BUILDING.md) and the released installer remain independent.

Use this directory (`windows-ports`) as the working directory for the commands below. Keep the included shared `pengvin/src/key.rs` next to the port trees. For the optional LMB plugin, Rust must support edition 2024. The character, dialogue bank and stock runtimes are external inputs. Binary output and installation state are excluded.

## Vodka-Continued 1.1.1 on Windows x64

Follow the [VickiVoice build and offline tests](continued/BUILD.md) for the stock runner.

## LarpMoreBetter 0.8.1 on Windows x64

The [LMB installer](lmb/README.md) uses the 1.3.1 character DLL directly. The optional dialogue plugin runs through VISE. Building the plugin needs Git, stable Rust with the Windows x64 MSVC target and Visual Studio Build Tools with Desktop development with C++ and a Windows SDK.

From this directory in PowerShell, run the following command.

```powershell
.\lmb\Build.cmd
```

The first build fetches the locked Cargo dependencies and [MinHook 1.3.4](https://github.com/TsudaKageyu/minhook/tree/c3fcafdc10146beb5919319d0683e44e3c30d537). The build checks the MinHook commit and rejects edits to tracked source files. Set `$env:CARGO_NET_OFFLINE = 'true'` after caching dependencies to work offline. The output is `lmb\build\Vicki-LMB.asi`. The default tests use synthetic audio and a mock decoder, so you can build before installing LMB or downloading the original release.

To check the two stock executables and the original voice bank, set one or both optional variables to existing local files and rebuild. The core tests read both `larp.exe` and `larp-znver5.exe` from the specified folder and check the decoder layout. The bank test checks the SHA-256 and decodes 4,096 frames. The installer tests use temporary copies of LMB and VISE. None of these tests launches the game.

```powershell
$lmb = Join-Path $env:LOCALAPPDATA 'larp-more-better'
$env:LMB_TEST_BIN = Join-Path $lmb 'bin'
$env:VICKI_TEST_BANK = Join-Path $lmb 'bin\Vicki-Love\audio\dialogue.bin'
.\lmb\Build.cmd
.\lmb\Test-Install.ps1 -LmbDir $lmb -VickiZip '.\victory\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip' -DialoguePlugin '.\lmb\build\Vicki-LMB.asi'
```

Omit `-DialoguePlugin` for the visual-only installer tests. For a new LMB release, verify the native Opus ABI, decoder state layout, entry bytes and both call sites before updating any version checks. The plugin and installer each check the supported core hashes.

## VODKA on Windows x64

The [VODKA installer](vodka/README.md) uses the unmodified Windows DLL from the [1.3.1 release](victory/README.md). The optional dialogue adapter is built [separately](https://github.com/Bentley734/Vicki-VODKA/blob/v1.1.0/BUILDING.md). Use the packaged v1.1.0 files for the installer checks.

To test offline, close the game and run the following command from this directory in PowerShell 5.1 or later. Supply local releases and repeat for each supported stock core. Omit `-DialogueDir` to run only the character installation tests.

```powershell
.\vodka\Test-Install.ps1 -StockExe 'D:\Apps\VODKA\vodka.exe' -VickiZip '.\victory\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip' -DialogueDir 'D:\Downloads\Vicki-VODKA'
```

The tests copy the executable into a temporary folder. They check rejected inputs, dry runs, conflicts, repeat installation, file hashes and preservation of existing settings. They never start the game.
