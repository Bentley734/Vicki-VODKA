# Vicki-VODKA

Play as Vicki in Lucia’s place, keep Jason as himself, and open Vicki’s wardrobe with **RB + D-pad Right** or **F5**. The optional dialogue integration replaces recognized lines with Vicki’s voice.

**[Download the Windows installer](https://github.com/Bentley734/Vicki-VODKA/releases/latest/download/Vicki-VODKA-Windows-x64.zip)** · [All releases](https://github.com/Bentley734/Vicki-VODKA/releases) · [Full build guide](BUILDING.md)

This is an unofficial integration for **Vicki Love 1.3.1** and **VODKA 0.9.1** on Windows x64. It assumes an existing, working VODKA installation and a compatible game build (1.0.2.1). The release contains an installer and a source patch. You supply your own runtime and game.

## Choose an install

| Option | What you get | What you need |
| --- | --- | --- |
| **1 · Character and wardrobe** | Vicki’s appearance and outfits with the original voices | Stock VODKA 0.9.1 |
| **2 · Full dialogue** | Character, wardrobe and converted speech | VODKA 0.9.1 plus its matching source ZIP and the [Windows build tools](BUILDING.md) |

Both options fetch the original **562 MB** [Vicki Love release from Apolinario](https://git.gtahub.st/Apolinario/vicki-love/releases/tag/v1.3.1). Setup verifies all seven parts and the combined ZIP against the [author’s checksums](https://git.gtahub.st/Apolinario/vicki-love/releases/download/v1.3.1/SHA256SUMS.txt). It extracts only the files needed for your choice. It never runs the VIctory launcher. You can also [use a ZIP you already have](#use-an-existing-download).

## Install on Windows

1. Close the game. Back up your save and move other protagonist-swap mods out of the active mod folders.
2. Download the installer above and **extract the entire ZIP** into a separate, writable folder such as `C:\Mods\Vicki`. Keep the scripts and the `port` folder together.
3. For full dialogue, [prepare the source ZIP and tools](BUILDING.md) first. Otherwise, skip this step.
4. Open **Install.cmd**. Choose **1** or **2**. A full build can take several minutes. Setup uses `%LOCALAPPDATA%\VODKA` by default. For a portable installation, use the [folder option below](#other-install-locations).
5. In VODKA, open **Mods → Refresh**. Turn on **Native mods** and **vicki-love.dll**. Use just one copy, in `mods`. No VISE plugin or separate ViceHook installation is required.
6. **Full dialogue only** — open **Settings → Launcher → Folders → VODKA core** and select `vodka-vicki.exe` beside the original `vodka.exe`. Use the stock core for option 1.
7. Start normally from VODKA. Try the mod in a separate save slot first.

The installer leaves the original executable, launcher settings, saves, cache and any existing VISE installation in place. It refuses to overwrite files with different content.

## Controls and first launch

Hold **RB** and tap **D-pad Right** to open the wardrobe. **F5** also works, but it can toggle VODKA’s temporary on-foot control mode.

| What to check | Where to look |
| --- | --- |
| Appearance and wardrobe | Look for `menu ready` in `mods\protagonist-swap.log` after loading into the game. |
| Audio initialization | Look for `Vicki dialogue bank ready` in the VODKA launcher log. |
| Voice matching | `Vicki replacements` counts matched audio frames. Some lines, including ambiguous matches, keep their original audio. |

If you see Vicki but only hear the original voices, check that you chose option 2, selected the custom core and have `Vicki-Love\audio\dialogue.bin` in your VODKA folder. Option 1 intentionally keeps the original voices.

## Other install locations

Open PowerShell in the extracted installer folder. Replace the example paths with your own. These commands are alternatives to **Install.cmd**.

```powershell
# Character and wardrobe in a portable VODKA folder
.\Install-Vicki.ps1 -VisualOnly -VodkaDir 'D:\Apps\VODKA'

# Full installation using your VODKA source archive
.\Install-Vicki.ps1 -VodkaDir 'D:\Apps\VODKA' -SourceZip 'D:\Sources\vodka-0.9.1.zip'
```

## Use an existing download

Pass the **complete** original Vicki Love VIctory 1.3.1 archive, not a numbered part. This skips the Vicki download. Full builds may still need Cargo dependencies.

```powershell
$zip = 'D:\Downloads\Vicki-Love-VIctory-1.3.1-Linux-Windows-x64.zip'
.\Install-Vicki.ps1 -VisualOnly -VickiZip $zip
```

For full dialogue, omit `-VisualOnly` and follow [BUILDING.md](BUILDING.md). Add `-CheckOnly` to check the archive and destination without installing. A full check needs an existing local build. If the original server is down or a checksum fails, setup stops. Use a verified original ZIP or retry later.

## Remove or update

1. Before removing the character swap, follow the original mod’s advice. Set `mod = off` in `mods\protagonist-swap.ini`, save in a separate slot, and load that save once.
2. Close the game. Select the original `vodka.exe` in the launcher **before updating or rolling back VODKA**. Disable `vicki-love.dll` in Mods.
3. To uninstall, move the mod’s DLL (possibly renamed `vicki-love.dll.disabled`), `vodka-vicki.exe` and `Vicki-Love\audio\dialogue.bin` out of the VODKA folder. Keep your settings and logs if you want them. Character-only installs add just the DLL.

The custom core targets 0.9.1. Recheck compatibility before using it with a different release.

## Credits and license

Integration and installer by Bentley734. Vicki Love dialogue integration by **Apolinario**, with visual work by **Sweet-Victory, Cosatal and The Vicki Mod**. Wardrobe contributions by **KLVS and Z-ROX**. Thanks to skuza and the VODKA contributors, PengVIn and VIctory.

The integration is available under [GPL-3.0-or-later](LICENSE). See the [upstream notices](notices/NOTICE.md), [KLVS and Z-ROX attribution](notices/NOTICE-Z-ROX.md) and [third-party licenses](notices/). Original media, game files and runner binaries are excluded from this repository and release.
