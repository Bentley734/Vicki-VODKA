# Vicki Love for LarpMoreBetter on Windows

This port targets **LMB 0.8.1 for Windows x64** and game build **1.0.2.1**. Vicki takes Lucia’s place and Jason stays himself. The character and wardrobe use LMB’s native mod loader. Vicki’s voice is optional and requires VISE and a local build of the dialogue plugin. Both options keep the stock LMB executables.

## Get the original release

1. Close the game and back up your save. Move other protagonist swap mods outside the active mod folders.
2. Use [Download-Windows.cmd](../victory/Download-Windows.cmd) to assemble and verify the seven parts of the [VIctory 1.3.1 release](https://git.gtahub.st/Apolinario/vicki-love/releases/tag/v1.3.1). Leave the ZIP in `victory`. If you already have it, pass `-VickiZip 'D:\Downloads\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'` to the installer.
3. Open PowerShell in the `windows-ports` directory. Choose an option below. The default install folder is `%LOCALAPPDATA%\larp-more-better`. For a portable install, add `-LmbDir 'D:\Apps\LMB'` and point it at the folder **containing** `bin`.

Add `-CheckOnly` to either installer command to validate the files and destination without installing anything. The installer keeps matching files and stops on conflicts. It leaves your saves, settings and game archives alone.

## Character and wardrobe

```powershell
.\lmb\Install-Windows.ps1
```

This installs `bin\mods\vicki-love.dll` from the verified ZIP. The game keeps its original voices. You can add dialogue later.

## Character, wardrobe and dialogue

1. In LMB’s **Mods** tab, install and enable VISE. This port was tested with VISE 0.9.8. Leave the native Opus decoder enabled. Its default setting works.
2. Follow the [Windows build instructions](../BUILD.md#larpmorebetter-081-on-windows-x64) to build `Vicki-LMB.asi`. You only need to compile the plugin once. The installer checks the ASI format, so use a build you trust.
3. Run the following command.

```powershell
.\lmb\Install-Windows.ps1 -DialoguePlugin '.\lmb\build\Vicki-LMB.asi'
```

The installer adds the same character DLL, `bin\plugins\Vicki-LMB.asi` and `bin\Vicki-Love\audio\dialogue.bin`. The voice bank comes from the original ZIP. At runtime the plugin checks the LMB executable and native Opus decoder before it connects. Unsupported builds retain the original voices. Keep LMB’s executable verification enabled.

## Check the first session

Leave **Clean Session** off. Enable **vicki-love.dll** and, for dialogue, **Vicki-LMB.asi**. In gameplay press **F5** or hold **RB** and tap **D-pad Right** to open the wardrobe.

| Log under `bin` | Expected result |
| --- | --- |
| `mods\protagonist-swap.log` | `menu ready` confirms the wardrobe initialized. |
| `vise.log` | `[Vicki-LMB] 0.8.1 native Opus ready` confirms the plugin recognized the audio decoder. |
| `Vicki-Love\dialogue.log` | `Vicki dialogue bank ready` appears after the voice bank loads. `Vicki replacements` counts matched audio frames. |

Original voices play while the bank loads and for unknown or ambiguous speech. The Windows x64 test session logged wardrobe initialization, a successful bank load and a matched frame. Listening tests are still needed.

## Disable or remove

For original voices, disable **Vicki-LMB.asi** with the game closed and restart. The character INI controls the visual swap independently of the dialogue plugin.

Before removing the character, set `mod = off` in `bin\mods\protagonist-swap.ini`. Save to a separate slot and load that save once. Close the game and move the character DLL, optional ASI and optional voice bank outside their mod folders. Keep your wardrobe settings and saves.

## Credits

The adapter uses Apolinario’s 1.3.1 speech matching code via [Vicki-VODKA](https://github.com/Bentley734/Vicki-VODKA), the shared [fingerprint function](../pengvin/src/key.rs) and the [VISE C ABI](sdk/vise.h) under its [MIT license](sdk/VISE-LICENSE.txt). MinHook and HDE notices are in [LICENSE.txt](https://github.com/TsudaKageyu/minhook/blob/c3fcafdc10146beb5919319d0683e44e3c30d537/LICENSE.txt) and in the dependency checkout at `build\minhook\LICENSE.txt`. Include those notices with binary distributions along with the [project license](../LICENSE) and [upstream credits](../NOTICE-Z-ROX.md).

Wardrobe credits go to **KLVS and Z-ROX**. See the [attribution notice](../NOTICE-Z-ROX.md).
