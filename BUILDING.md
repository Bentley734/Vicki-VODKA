# Vicki-VODKA developer guide

**Installing full dialogue?** Download the [Windows release ZIP](https://github.com/Bentley734/Vicki-VODKA/releases/latest/download/Vicki-VODKA-Windows-x64.zip) and choose **2** in `Install.cmd`. It includes the compiled dialogue DLL. Follow the [install guide](README.md#install-on-windows) for launcher settings.

## Supported stock cores

For full dialogue, [Install-Vicki.ps1](Install-Vicki.ps1) uses [New-VickiCore.ps1](New-VickiCore.ps1) to create a versioned copy of the user’s Windows x64 core with support for `VickiDialogue-1.1.dll`. Setup requires an exact match for one of these stock executables and leaves `vodka.exe` intact.

| VODKA | Stock `vodka.exe` SHA-256 | Local output |
| --- | --- | --- |
| 0.9.1 | `b9df5fb8354f0c940c2549e86c330996f026f0b571927f3e58c8b7a2148aa346` | `vodka-vicki-0.9.1.exe` |
| 0.9.2 | `286fd48de30c2ee1638cfd88cf37002e3e44a0b69317090cfb2f46845283426d` | `vodka-vicki-0.9.2.exe` |

To check a default installation in PowerShell, run

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath "$env:LOCALAPPDATA\VODKA\vodka.exe"
```

If the hash differs, check the selected installation and the original executable. Full dialogue uses the default libopus decoder. Leave `LARP_OPUS` unset. The DLL loads the bank on first audio and records initialization and matches in `Vicki-Love\dialogue.log`.

## Build just the dialogue DLL

GitHub’s automatic source archives contain the [Rust project](dialogue/Cargo.toml). To build and test it, install [Rust via rustup](https://rustup.rs/) for `x86_64-pc-windows-msvc` and the [MSVC build tools](https://visualstudio.microsoft.com/downloads/) with the x64 linker and Windows SDK. Run [Build-Dialogue.ps1](Build-Dialogue.ps1) from the repository root in PowerShell.

```powershell
.\Build-Dialogue.ps1 -Test
```

This builds `bin\VickiDialogue-1.1.dll` independently of VODKA. Cargo needs internet access for any dependencies missing from its cache. Add `-Offline` to use a populated cache. Add `-Bank 'D:\VODKA\Vicki-Love\audio\dialogue.bin'` to verify the original bank and decode 4,096 frames. The other tests use synthetic audio.

The release installer pins the shipped DLL digest. A local rebuild with different tools can produce a different digest. For your own reviewed build, compare the SHA-256 printed by the build script with the `$dllHash` value in your local `Install-Vicki.ps1` and update that value if needed. Keep the original stock executable and bank hashes unchanged.

## How the Windows release works

[New-VickiCore.ps1](New-VickiCore.ps1) checks the input hash, prepares a separate copy in memory and checks its output hash. It links the two libopus float decode calls to the dialogue DLL and exports the existing decoder for that DLL. The DLL calls the original decoder first and only substitutes matching 48 kHz mono frames. The stock executable stays on disk, and the installer leaves the launcher’s core selection to the player.

| Version | Generated core SHA-256 |
| --- | --- |
| 0.9.1 | `b10ceee12a81dc0292f0a656e82e7543efdb1adefda19f1d9f8b16855098c79e` |
| 0.9.2 | `7b7b7da00c0c6b980193596774c20a81ea43d83befab45a1243f9141e3692d36` |

The [dialogue adapter](dialogue/lib.rs) relies on the libopus layout in these specific Windows builds. Adding another release requires validating the decoder layout, call sites and generated file before publishing a new installer.

## Optional legacy build for VODKA 0.9.1

The original source integration is still available for developers who want to compile a complete core. It requires a working VODKA 0.9.1 installation, the MSVC tools above, Rust 1.98.1, the DirectX Shader Compiler (`dxc.exe`) and several GB of working space. Set `DXC` to the compiler’s full path if auto-detection fails.

Supply your own original **VODKA 0.9.1 source ZIP** containing `vodka/Cargo.toml`. The build verifies the archive against this SHA-256 before extraction.

```text
b02c0efb26a5dcbdfb31e4a00b5b210f41729559ce5d197c7f51d90c705fa7c6
```

Use `-SourceZip` to select the legacy build and supply the source archive in one step. Use `-FromSource` to select this mode with an existing local build.

```powershell
.\Install-Vicki.ps1 -SourceZip 'D:\Sources\vodka-0.9.1.zip'
```

The build uses a separate `vodka\` source folder and writes the core and checksum under `out\`. For this legacy installation only, select **vodka-vicki.exe** in **Settings → Launcher → Folders → VODKA core**. Enable **Native mods** and **vicki-love.dll** in the active profile. Look for `Vicki dialogue bank ready` and `Vicki replacements` in the **VODKA launcher log**.

### Test the legacy core separately

Run this command from a fresh checkout or extracted release to build and test without installing anything into VODKA.

```powershell
.\Build.ps1 -SourceZip 'D:\Sources\vodka-0.9.1.zip' -Test
```

After the first build, omit `-SourceZip` to reuse the local source tree. Use a fresh directory to reapply the patch from scratch. Use `-Offline` with `Build.ps1` only after caching the toolchain and crates.

`-Test` runs VODKA’s loader and audio processing tests. To run two additional checks, copy your verified bank to `out\Vicki-Love\audio\dialogue.bin` and run `.\Build.ps1 -Test` again. These checks load the bank, verify fallback for silence and unsupported frames, and decode 4,096 frames without starting the game.

To check the legacy installation against an existing Vicki download after building, run

```powershell
.\Install-Vicki.ps1 -FromSource -CheckOnly -VickiZip 'D:\Downloads\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'
```

## Source and integrity

- [port/vicki.patch](port/vicki.patch) contains the legacy loader and decoder changes plus dependency pins. It applies only to the verified local source archive.
- [port/vicki.rs](port/vicki.rs) and [port/key.rs](port/key.rs) are based on [Apolinario’s published Vicki Love 1.3.1 source](https://git.gtahub.st/Apolinario/vicki-love/releases/download/v1.3.1/Vicki-Love-VIctory-1.3.1-Source.zip).
- The decoder retains the original audio for unrecognized and ambiguous matches. The bank must contain 624,839,336 bytes and pass SHA-256 validation.
- [Get-VickiArchive.ps1](Get-VickiArchive.ps1) uses the original author’s HTTPS release URLs. [Install-Vicki.ps1](Install-Vicki.ps1) checks the assembled ZIP and extracted contents.
- Keep local builds, game data, logs, installation paths and original archives out of commits. See [credits and license](README.md#credits-and-license).
