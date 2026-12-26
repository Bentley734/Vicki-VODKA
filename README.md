# Vicki-VODKA

Play as Vicki in Lucia’s place, keep Jason as himself, and open Vicki’s wardrobe with **RB + D-pad Right** or **F5**. The optional dialogue integration replaces recognized lines with Vicki’s voice.

## Vodka-Continued 1.1.1 · Windows x64

**[Download VickiVoice for the stock runner](https://github.com/Bentley734/Vicki-VODKA/releases/download/v1.2.0/VickiVoice-Continued-1.1.1-Windows-x64.zip)** · [Install or upgrade](windows-ports/continued/README.md) · [Source and tests](windows-ports/continued/BUILD.md)

Vicki-VODKA v1.2.0 adds a VISE plugin for the original Vodka-Continued 1.1.1 executable. Keep the Vicki Love character DLL and dialogue bank, then copy `VickiVoice.asi` to `plugins`. The plugin follows the wardrobe selection. Switching back to Lucia restores the original voices.

Requires game **1.0.2.1**, **VISE 0.9.8** and the [original Vicki Love files](https://git.gtahub.st/Apolinario/vicki-love/releases/tag/v1.3.1). A launcher-only update can keep working if the runner stays identical. A different runner build needs a compatibility check.

## Legacy VODKA 0.9.1 and 0.9.2

**[Download the legacy Windows installer](https://github.com/Bentley734/Vicki-VODKA/releases/download/v1.1.0/Vicki-VODKA-Windows-x64.zip)** · [All releases](https://github.com/Bentley734/Vicki-VODKA/releases) · [Developer guide](BUILDING.md)

**Full dialogue is ready to install in v1.1.0.** No compilation, VODKA source ZIP or developer tools are required. Start with a working copy of **VODKA 0.9.1 or 0.9.2 for Windows x64**, its original `vodka.exe` and game build 1.0.2.1. This is an unofficial integration for Vicki Love 1.3.1.

For the separate **LarpMoreBetter 0.8.1** integration, see the [LMB source and setup guide](windows-ports/lmb/README.md). The [Windows build notes](windows-ports/BUILD.md) also cover the upstream installer wrappers and offline tests.

## Choose an install

| Choose in `Install.cmd` | What you get | Core to select in VODKA |
| --- | --- | --- |
| **1 · Character and wardrobe** | Vicki’s appearance and outfits with the original voices | `vodka.exe` |
| **2 · Full dialogue** | Character, wardrobe and Vicki’s voice for recognized dialogue | `vodka-vicki-0.9.1.exe` or `vodka-vicki-0.9.2.exe`, matching your installed version |

Both options fetch the original **562 MB** [Vicki Love release from Apolinario](https://git.gtahub.st/Apolinario/vicki-love/releases/tag/v1.3.1). Setup verifies all seven parts and the combined ZIP against the [author’s checksums](https://git.gtahub.st/Apolinario/vicki-love/releases/download/v1.3.1/SHA256SUMS.txt). It extracts only the files needed for your choice. It never runs the VIctory launcher. You can also [use a ZIP you already have](#use-an-existing-download).

## Install on Windows

1. Close the game. Back up your save and move other protagonist-swap mods out of the active mod folders.
2. Download **[Vicki-VODKA-Windows-x64.zip](https://github.com/Bentley734/Vicki-VODKA/releases/download/v1.1.0/Vicki-VODKA-Windows-x64.zip)** and extract the entire ZIP into a separate, writable folder. GitHub’s automatic **Source code** archives omit the prebuilt dialogue DLL.
3. Open **Install.cmd** and choose **2** for full dialogue or **1** for visuals only. Setup uses `%LOCALAPPDATA%\VODKA` by default. For a portable installation, use the [folder option below](#other-install-locations).
4. Open **Settings → Launcher → Folders → VODKA core** and select the core in the table above. **Upgrading from v1.0.0?** For full dialogue, switch from `vodka-vicki.exe` to the new versioned core.
5. In your active VODKA profile, open **Mods → Refresh**. Turn on **Native mods** and **vicki-love.dll**. Keep one copy in `mods`. No VISE plugin or separate ViceHook installation is required.
6. Launch the game from VODKA. Try the mod in a separate save slot first.

Option 2 verifies the [stock executable’s SHA-256](BUILDING.md#supported-stock-cores), creates a separate core beside it and places `VickiDialogue-1.1.dll` there. Setup installs the voice bank in `Vicki-Love\audio\dialogue.bin`. It leaves the original executable, launcher settings and saves intact and refuses to overwrite files with different content.

The scripts and dialogue DLL are unsigned. To check your download, compare `Get-FileHash .\Vicki-VODKA-Windows-x64.zip` in PowerShell with `SHA256SUMS.txt` on the [release page](https://github.com/Bentley734/Vicki-VODKA/releases/latest). If Windows blocks a downloaded script, review the extracted files and follow your PC’s script policy.

If setup reports a conflict, back up the file it names and move that copy outside the mod folders before retrying. This includes `mods\vicki-love.dll.disabled` left by a previous installation.

## Controls and first launch

Hold **RB** and tap **D-pad Right** to open the wardrobe. **F5** also works, but it can toggle VODKA’s temporary on-foot control mode.

| What to check | Where to look |
| --- | --- |
| Appearance and wardrobe | Look for `menu ready` in `mods\protagonist-swap.log` after loading into the game. |
| Audio initialization | The bank starts loading on first audio. You’ll hear original voices until `Vicki dialogue bank ready` appears in `Vicki-Love\dialogue.log`. |
| Voice matching | `Vicki replacements` in the same log counts matched audio frames. Unrecognized or ambiguous lines keep their original audio. |

If you only hear original voices after choosing option 2, check the selected core, active profile and dialogue log. Use VODKA’s default **libopus** decoder. If you set `LARP_OPUS` to `pure`, `opus-pure` or `0`, clear that override and restart the launcher.

## Other install locations

Open PowerShell in the extracted installer folder. Replace the example paths with your own. These commands are alternatives to **Install.cmd**.

```powershell
# Character and wardrobe in a portable VODKA folder
.\Install-Vicki.ps1 -VisualOnly -VodkaDir 'D:\Apps\VODKA'

# Full dialogue in the same portable folder
.\Install-Vicki.ps1 -VodkaDir 'D:\Apps\VODKA'
```

## Use an existing download

To skip the Vicki download, pass the **complete** original Vicki Love VIctory 1.3.1 ZIP. If you have individual numbered parts, let the installer download and assemble the archive.

```powershell
$zip = 'D:\Downloads\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'
.\Install-Vicki.ps1 -VickiZip $zip
```

This installs full dialogue. Add `-VisualOnly` for the character and wardrobe alone or `-CheckOnly` to verify the files and destination without installing.

## Remove or update

1. Before removing the character swap, follow the original mod’s advice. Set `mod = off` in `mods\protagonist-swap.ini`, save in a separate slot, and load that save once.
2. Close the game. Select the original `vodka.exe` in the launcher before removing the mod, updating VODKA or rolling back to an earlier version.
3. To uninstall, disable `vicki-love.dll` in Mods and move `mods\vicki-love.dll` (possibly renamed `vicki-love.dll.disabled`) out of the VODKA folder. For full dialogue, also move the versioned Vicki core, `VickiDialogue-1.1.dll` and `Vicki-Love\audio\dialogue.bin`. Keep your settings and logs if you want them.
4. After changing VODKA versions, check compatibility and run setup again. Select the core matching the new version.

## Credits and license

Integration and installer by Bentley734. Vicki Love dialogue integration by **Apolinario**, with visual work by **Sweet-Victory, Cosatal and The Vicki Mod**. Wardrobe contributions by **KLVS and Z-ROX**. Thanks to skuza and the VODKA contributors, PengVIn and VIctory.

The integration is available under [GPL-3.0-or-later](LICENSE). See the [upstream notices](notices/NOTICE.md), [KLVS and Z-ROX attribution](notices/NOTICE-Z-ROX.md) and [third-party licenses](notices/). Original media, game files and runner binaries are excluded from this repository and release.
