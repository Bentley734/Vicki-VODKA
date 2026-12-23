# Full dialogue build

The stock runner loads the character DLL. It has no input for Vicki's speech bank. The patch adds a small step to its mono decoder so that matched frames can be replaced before mixing. Compilation takes place on your PC. To skip compilation and keep the original voices, use `Install.cmd` option 1.

## Windows x64 prerequisites

- A working VODKA 0.9.1 installation and your own unmodified **VODKA 0.9.1 source ZIP**. The source ZIP contains `vodka/Cargo.toml`. A Windows runtime ZIP containing only binaries cannot be used for a build.
- [Rust via rustup](https://rustup.rs/) with the MSVC target. The source tree pins Rust 1.98.1. If you use rustup, it can download the pinned toolchain on the first build.
- [Visual Studio Build Tools](https://visualstudio.microsoft.com/downloads/) with Desktop development with C++, the x64 MSVC tools and a recent Windows SDK. Include the DirectX Shader Compiler (`dxc.exe`). Set the `DXC` environment variable to its full path if auto-detection fails.
- A writable working directory outside your game and installed VODKA folders. Keep the path short and allow several GB for build outputs. Internet access is needed for uncached Rust dependencies and the original Vicki archive.

The exact upstream source ZIP used during testing has SHA-256

```text
b02c0efb26a5dcbdfb31e4a00b5b210f41729559ce5d197c7f51d90c705fa7c6
```

The installer verifies this before extraction. Different source revisions or repacked archives stop the build.

## Install with dialogue

Place your source ZIP beside `Install.cmd` as `vodka-0.9.1.zip` and choose option 2. Alternatively, open PowerShell in the extracted release folder and pass the ZIP path directly.

```powershell
.\Install-Vicki.ps1 -SourceZip 'D:\Sources\vodka-0.9.1.zip'
```

The build uses a separate `vodka\` source folder and writes a new core plus its checksum under `out\`. Installation then downloads the original Vicki archive and adds three files to the selected VODKA installation.

```text
vodka-vicki.exe
mods\vicki-love.dll
Vicki-Love\audio\dialogue.bin
```

In **Settings → Launcher → Folders → VODKA core**, select `vodka-vicki.exe`. Keep **Native mods** and **vicki-love.dll** enabled. The core activates the speech bank after the visual DLL loads. Disabling the DLL in the launcher switches both parts off on the next launch.

## Build and test separately

These commands are for a fresh checkout or extracted release. The build script alone never installs files into VODKA.

```powershell
.\Build.ps1 -SourceZip 'D:\Sources\vodka-0.9.1.zip' -Test
```

After the first build, omit `-SourceZip` to reuse the local source tree. Use a fresh directory if you want to reapply the patch from scratch. Use `-Offline` with `Build.ps1` only after caching the toolchain and crates.

`-Test` runs VODKA's loader and audio processing tests. To run the two additional checks, copy your verified bank into `out\Vicki-Love\audio\dialogue.bin` and run `.\Build.ps1 -Test` again. The checks load the bank, verify fallback for silence and unsupported frames, and decode 4,096 frames. They do not start the game or test every spoken line.

To check before installing from an existing Vicki download, run the following after building.

```powershell
.\Install-Vicki.ps1 -CheckOnly -VickiZip 'D:\Downloads\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'
```

## Source and integrity

- [port/vicki.patch](port/vicki.patch) contains the loader and decoder changes plus dependency pins. It applies only to the verified local source archive.
- [port/vicki.rs](port/vicki.rs) and [port/key.rs](port/key.rs) are based on [Apolinario's published Vicki Love 1.3.1 source](https://git.gtahub.st/Apolinario/vicki-love/releases/download/v1.3.1/Vicki-Love-VIctory-1.3.1-Source.zip). The integration was adapted on 2026-12-23 to initialize on VODKA's successful native DLL load.
- The decoder retains the original audio for unrecognized and ambiguous matches. The original bank must contain 624,839,336 bytes and pass SHA-256 validation.
- [Get-VickiArchive.ps1](Get-VickiArchive.ps1) uses the original author's HTTPS release URLs. [Install-Vicki.ps1](Install-Vicki.ps1) checks the assembled ZIP and extracted contents. The build uses the locked Cargo dependency set.
- Keep local builds, game data, logs, installation paths and original archives out of commits. Only publish the standalone integration. See [credits and license](README.md#credits-and-license).
