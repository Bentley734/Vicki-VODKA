# VickiVoice 0.1.0

VISE plugin for stock Vodka-Continued 1.1.1, game build 1.0.2.1. Requires the existing Vicki Love visual mod, protagonist-swap.ini and its separate dialogue.bin. Run the normal loader with native mods enabled.

## Build

Use Windows x64, Visual Studio C++ Build Tools with a Windows SDK, and Rust for x86_64-pc-windows-msvc (tested with 1.98.1). Keep the shared PengVIn key module in the repository. From this directory, run `cargo fetch --manifest-path matcher\Cargo.toml --locked` once if the crates are not cached. Then run `build.cmd` for `target\VickiVoice.asi`.

For the offline suite, set `VICKI_TEST_BANK` to the absolute path to the existing dialogue.bin. Run `build.cmd test "<original 1.1.1 exe>" "target\check.exe" "<game_scarlett_master.exe>" "<protagonist-swap.ini>"`. The second executable checks rejection of an unsupported host. You can substitute an earlier custom runner for it. The game image is opened as non-executable data. The packet test uses an isolated memory arena with two generated Opus packets. Its separate Rust build enables the test-fixture feature. The production ASI uses the default features and accepts only the original bank.

## Runtime

The plugin verifies the runner digest, title metadata and four game audio routines before using VISE's supported function callbacks on two game methods. It never changes the runner. Audio data stays local. A background thread reads the wardrobe config, verifies and indexes the voice data. It never calls VISE. Only the tick reports status and counters. The game continues to own its decoder, 128 packet slots, and original sound buffers. Only a uniquely matched, validated mono result is changed. If the original mod is absent, the selected character is Lucia, or a bank check fails, original audio passes through.

The in-game callbacks do some extra decoding and matching on the thread that handles completed results. A stock 1.1.1 session logged successful packet delivery. A packet is part of a line and the counter does not measure overall dialogue coverage. A changed title, changed runner, conflicting VISE hooks or modified voice bank require revalidation.

## Credits

Adapted from the local Vicki-VODKA and Vicki Love 1.3.2 dialogue implementation by Apolinario with the original 1.3.1 format. Thanks to Sweet-Victory, Cosatal, The Vicki Mod, KLVS, Z-ROX and project contributors. See the [license](../LICENSE) and [credits](../NOTICE-Z-ROX.md). VISE SDK header by letilav0, distributed under LICENSE-VISE. See matcher/Cargo.lock for Rust dependencies. No game files or recorded speech are included.
