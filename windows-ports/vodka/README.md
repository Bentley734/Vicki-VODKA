# Vicki Love for VODKA on Windows

**Using Vodka-Continued 1.1.1?** Follow the [stock runner guide](../continued/README.md). The installer below is for legacy VODKA.

Use Vicki Love 1.3.1 with **VODKA 0.9.1 or 0.9.2 for Windows x64** and game build **1.0.2.1**. Vicki takes Lucia’s place and Jason stays himself. The character and wardrobe run on the stock core. Vicki’s voice requires a separate dialogue adapter.

## Get the original ZIP

1. Close the game and back up your save. Move other protagonist swap mods outside the active mod folders.
2. In a copy of this repository, run [Download-Windows.cmd](../victory/Download-Windows.cmd) in the `victory` folder. It downloads and verifies the seven parts of the [1.3.1 release](https://git.gtahub.st/Apolinario/vicki-love/releases/tag/v1.3.1). Leave the assembled ZIP there. You can skip this step if you have the complete ZIP.
3. Open PowerShell at the `windows-ports` directory. Choose one of the two install commands below. Both accept `-VickiZip 'D:\Downloads\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'` for an existing ZIP and `-VodkaDir 'D:\Apps\VODKA'` for a portable installation. The default folder is `%LOCALAPPDATA%\VODKA`.

Add `-CheckOnly` to either command to verify the inputs and destination without writing files. The installer works offline and leaves the launcher settings, saves and game archives alone.

## Character and wardrobe

```powershell
.\vodka\Install-Windows.ps1
```

This installs only `mods\vicki-love.dll` from the verified ZIP. Keep `vodka.exe` selected in the launcher for the original voices. You can add dialogue later.

## Character, wardrobe and dialogue

Download the [Vicki-VODKA v1.1.0 Windows package](https://github.com/Bentley734/Vicki-VODKA/releases/download/v1.1.0/Vicki-VODKA-Windows-x64.zip) and extract it to a separate folder. Point `-DialogueDir` at the extracted folder containing `Install-Vicki.ps1`.

```powershell
.\vodka\Install-Windows.ps1 -DialogueDir 'D:\Downloads\Vicki-VODKA'
```

This option verifies the two PowerShell scripts and dialogue DLL against their v1.1.0 SHA-256 hashes, then runs the [separate installer](https://github.com/Bentley734/Vicki-VODKA/tree/v1.1.0) with the original ZIP. It requires an exact match for a supported stock `vodka.exe`. It installs the same character DLL, `Vicki-Love\audio\dialogue.bin` and `VickiDialogue-1.1.dll`, and makes a versioned copy of the core for dialogue. The original executable stays in place. No compiler is needed.

In **Settings → Launcher → Folders → VODKA core**, select `vodka-vicki-0.9.1.exe` or `vodka-vicki-0.9.2.exe` to match your installation. Leave `LARP_OPUS` unset so VODKA uses the default libopus decoder.

## Start and check

Enable **Native mods** and **vicki-love.dll** in the active VODKA mod profile. Launch the game normally. Press **RB + D-pad Right** or **F5** to open the wardrobe.

| File under the VODKA folder | What to look for |
| --- | --- |
| `mods\protagonist-swap.log` | `menu ready` confirms the wardrobe initialized. |
| `Vicki-Love\dialogue.log` | `Vicki dialogue bank ready` appears after the bank loads. `Vicki replacements` counts matched audio frames. |

The original voices play while the bank loads and for unknown or ambiguous matches. If a file conflicts, back it up and move it outside the mod folders before retrying. The installer keeps identical files.

## Remove or update

Before removing the character swap, set `mod = off` in `mods\protagonist-swap.ini`, save to a separate slot and load that save once. Close the game. Select the original `vodka.exe` before updating VODKA or removing the dialogue files.

Disable `vicki-love.dll` and move it outside `mods`. If you installed dialogue, move the versioned Vicki core, `VickiDialogue-1.1.dll` and `Vicki-Love\audio\dialogue.bin` out of VODKA. Keep your settings and saves.

The [VIctory release](../victory/README.md) supplies the original character DLL and voice bank. Bentley734 maintains the optional [VODKA adapter and its build instructions](https://github.com/Bentley734/Vicki-VODKA/blob/v1.1.0/BUILDING.md).

Wardrobe credits go to **KLVS and Z-ROX**. See the [attribution notice](../NOTICE-Z-ROX.md).
