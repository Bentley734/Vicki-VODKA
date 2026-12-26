# VickiVoice for stock Vodka-Continued 1.1.1

Use Vicki's voice with the original Windows x64 runner. This update adds one VISE plugin to an existing Vicki Love installation. It replaces recognized mono dialogue while Vicki is selected. Stereo audio and uncertain matches keep their original sound.

**[Download the Windows x64 plugin](https://github.com/Bentley734/Vicki-VODKA/releases/download/v1.2.0/VickiVoice-Continued-1.1.1-Windows-x64.zip)** · [Build and test from source](BUILD.md)

## What you need

- Stock **Vodka Continued 1.1.1**, game build **1.0.2.1** and **VISE 0.9.8** with hook support enabled.
- The original [Vicki Love 1.3.1 release by Apolinario](https://git.gtahub.st/Apolinario/vicki-love/releases/tag/v1.3.1). Vicki Love 1.3.2 uses the same visual DLL and dialogue bank. If you already have both, keep them.

All paths below are relative to the folder containing the active `vodka-continued.exe`. The usual location is `%LOCALAPPDATA%\vodka-continued`.

## If you used a custom runner

Close the game and launcher. Back up your working setup outside the active mod folders. Select the original 1.1.1 runner, or restore it from a clean 1.1.1 installation if the custom build used the original filename. The plugin checks the executable itself and stays inactive on custom builds.

Keep your Vicki Love DLL, dialogue bank and wardrobe settings. The older `vodka-vicki*.exe`, `VickiDialogue-1.1.dll` and switches that reinstall a custom runner are unnecessary here. If you also use a GameDeVIce build that relied on the modified core, install its stock-compatible update separately. VickiVoice works independently.

Users staying on VODKA 0.9.1 or 0.9.2 should keep the [legacy v1.1.0 package](https://github.com/Bentley734/Vicki-VODKA/releases/tag/v1.1.0).

## Install

1. Close the game. Check the two original files below. If either is missing, extract just that file from the original Vicki Love ZIP. Keep your existing settings.

   | Original ZIP entry | Destination |
   | --- | --- |
   | `Vicki-Love/vicki-love.dll` | `mods\vicki-love.dll` |
   | `Vicki-Love/audio/dialogue.bin` | `Vicki-Love\audio\dialogue.bin` |

2. Copy **`plugins\VickiVoice.asi`** from this update to the **`plugins`** folder alongside the runner. Keep one copy. The visual DLL belongs in `mods`, the ASI in `plugins`.
3. Enable native mods, `vicki-love.dll` and VISE in the active profile. Launch normally. Press **RB + D-pad Right** or **F5** to open the wardrobe. Turn on the swap and select **Vicki** for Lucia. The wardrobe stores these choices in `mods\protagonist-swap.ini`.
4. Allow a few seconds for the first load. The original voices play until the bank is ready. Selecting Lucia or turning off the swap restores original speech within about a second.

## Check the result

Open `vise.log` beside the runner and look for `VickiVoice: bank ready, Vicki selected`. A rising `delivered` count means the plugin handed the game replacement audio packets. A packet is only part of a line. Some dialogue keeps the original voice.

| What you see | What to check |
| --- | --- |
| No VickiVoice entry | Confirm VISE 0.9.8 loads plugins from the active runner's `plugins` folder. |
| Waiting for the visual mod | Enable `mods\vicki-love.dll`. Look for `menu ready` in `mods\protagonist-swap.log`. |
| Original voices selected | Check the wardrobe choices. The INI should contain `mod = on` and `lucia = vicki`. |
| Bank failed verification | Restore the original 624,839,336-byte `dialogue.bin` and restart. |
| Inactive or callbacks unavailable | Check the original 1.1.1 runner, title build 1.0.2.1, VISE hooks and conflicting audio mods. |

The older `Vicki-Love\dialogue.log` belongs to the previous voice integration. This update uses `vise.log`.

## Remove the voice plugin

Close the game and move `plugins\VickiVoice.asi` outside the plugin folder. The character and wardrobe remain installed. To revert to your previous setup, restore the matching runner and plugins together from your backup.

## Credits and source

VickiVoice 0.1.0 by Bentley734. Dialogue integration by Apolinario. Visual work by Sweet-Victory, Cosatal and The Vicki Mod. Wardrobe contributions by **KLVS and Z-ROX**. VISE SDK by letilav0.

The plugin uses the shared [speech matcher](../pengvin/src/key.rs). See the [license](../LICENSE), [wardrobe attribution](../NOTICE-Z-ROX.md) and [VISE SDK license](LICENSE-VISE). The separate plugin download contains no game files, runner, character DLL, speech bank or saves.
