# Keygrain

Keygrain adds mechanical-keyboard sounds as you type. It runs offline and uses physical key positions to select sounds. The typing test checks each character against a prompt in memory and keeps only its score and correctness marks for that round.

## Install

Download the build for your operating system from this repository’s Releases page.

| Platform | Download | Playback |
| --- | --- | --- |
| macOS 14+ (Apple silicon and Intel) | macOS universal ZIP | Across apps after granting Input Monitoring |
| Windows x64 | Windows setup EXE | Across apps with **Sounds in other apps** enabled |
| Windows 10, 32-bit (x86) | Windows x86 setup EXE | Across apps with **Sounds in other apps** enabled |
| Linux x64 and ARM64 | Linux AppImage | Across apps on X11 with **Sounds in other apps** enabled. On Wayland, playback works inside Keygrain. |

On macOS, extract the ZIP and move Keygrain to Applications. On Windows, run the setup EXE. On Linux, open the AppImage’s Properties in your file manager, allow it to run as a program, then double-click it. Docker and developer tools are unnecessary for these downloads. Public macOS and Windows builds are currently packaged without platform notarization or a Windows signing certificate. Mac users can also build locally with their own signing identity.

The Windows and Linux editions include the bundled sound packs, volume and stereo controls, key-release playback for packs with release clips, and a tray menu. Custom sound pack import is available on macOS.

The Windows x86 edition uses Electron 43, the final Electron series with 32-bit Windows builds. Upstream support for that series is scheduled to end in January 2027. [Electron release schedule](https://releases.electronjs.org/schedule)

## Typing Test

Open **Typing Test** from the mixer or tray menu. Pick a 15-, 30-, or 60-second round and type the prompted English words. The timer starts with your first character. Three rows stay visible as the prompt advances, and a results screen appears when time is up. Correct characters count toward WPM, and incorrect attempts count against accuracy even after you correct them. Click **×** in the top right to leave the test.

## macOS controls

Extract `dist/Keygrain.zip` to Downloads or another local folder and open `Keygrain.app`. Keygrain runs on macOS 14 and later, on both Apple silicon and Intel. Use the keyboard icon in the menu bar to reopen the mixer, change volume, choose a profile, pause playback, or quit.

The mixer plays sounds as you type in its window. For playback in other apps, click **Enable everywhere** and turn on **Keygrain** in **System Settings → Privacy & Security → Input Monitoring**. If Keygrain is missing from the list, add the `.app` using the `+` button. Reopen Keygrain if macOS asks. macOS can silence keyboard events in secure input fields such as password prompts.

Keygrain follows the output selected in **System Settings → Sound → Output**, including wired and Bluetooth headphones. You can switch outputs while Keygrain is running. Click **Preview sound** to check playback through the selected device.

Turn on **Start at login** in the mixer to have macOS open Keygrain in the menu bar when you sign in. Use **Approve in System Settings** if macOS asks for approval. The play button on each sound profile lets you audition it while keeping your current selection.

## Sound packs

Choose a Mechvibes recording from **Sound packs** in the mixer or the menu bar's profile picker. To add a pack, click **Import pack…** and select a ZIP or a folder containing `config.json` and its audio. The importer supports keyboard V1 and V2 packs with sprite timing or individual audio files. The original files stay where they are. Keygrain stores the imported audio and mappings in `~/Library/Application Support/Keygrain/Sound Packs`.

Keygrain bundles **Sound 1** (Aula F75 Max by SL4RZX, CC0), **Sound 2** (Gateron Ink Black by Thomas Lai, MIT), and **Sound 3** (Wallhack K-001 by enxircy, recorded by Euphrao’s stuff, CC BY 4.0). Sound 2 includes separate press and release clips. Licenses and attribution are in `Support/SoundPacks`. [Aula](https://mechvibes.com/sound-packs/aula-f75-max-leobog-reaper-switch-2) · [Ink Black](https://github.com/kamillobinski/thock-soundpacks/tree/main/keyboard/gateron/tplai/ink_black) · [Wallhack](https://mechvibes.com/sound-packs/wallhack-k-001)

Download and import **Rainy 75 Pro** and **Wooting 60HE V2 Lekker Tikken** separately on macOS under their personal-use terms. [Rainy 75 Pro](https://mechvibes.com/sound-packs/that-is-the-creamiest-i-ever-do-wtf-wob-rainy-75-pro-fr4-kailh-cocoa-by) · [Wooting](https://mechvibes.com/sound-packs/wooting-60he-v2-lekker-tikken)

### Mechvibes source analysis

At revision `ff1a4b3`, the repository contains eleven bundled keyboard packs and four mouse packs. The keyboard directory has seven Cherry MX ABS and PBT profiles, Everglide Crystal Purple, two Everglide Oreo profiles, and Topre Purple Hybrid PBT. All eleven keyboard packs have 104 physical-key entries. Oreo Classic has one press segment per key. Each of the other ten has distinct press and release segments. The `author` fields identify Mechvibes and the repository includes the MIT license. [Keyboard assets](https://github.com/hainguyents13/mechvibes/tree/ff1a4b3077f937fa5fc0fc4bd64f6e7637767660/soundpacks/keyboard) · [License](https://github.com/hainguyents13/mechvibes/blob/main/LICENSE)

V2 entries use physical `KeyboardEvent.code` names such as `Space` and `KeyA`, with `[start_ms, end_ms]` ranges in an audio file. V1 uses numeric IOHook codes and stores `[start_ms, duration_ms]` for sprite clips. Multiple audio files can also be referenced. [Sound pack configuration](https://github.com/hainguyents13/mechvibes/blob/main/docs/soundpack-config-v2.md)

Mechvibes decodes with Symphonia, resamples for the selected device, and plays the timed clips through Rodio. Keygrain compiles the same mappings to 48 kHz mono PCM during import and preloads the selected pack. A warm `AVAudioEngine` reuses a bounded pool of voices and mixes each clip at the selected stereo position. The app bundles the original recording notices and the MIT notice for its offline Vorbis decoder. [Mechvibes audio engine](https://github.com/hainguyents13/mechvibes/blob/main/src/libs/audio/engine.rs) · [Audio loader](https://github.com/hainguyents13/mechvibes/blob/main/src/libs/audio/soundpack_loader.rs) · [stb_vorbis](https://github.com/nothings/stb/blob/master/stb_vorbis.c)

## Build from source

Run `./build.sh` on a Mac with Xcode or the Command Line Tools installed. It packages a universal app in `dist/Keygrain.zip`. For Windows, run `npm ci` and `npm run package` from an x64 Visual Studio Developer Command Prompt with Node.js 24 and the C++ build tools. On Linux, use the same npm commands with Node.js 24, a C compiler, and the X11 and Xtst development libraries. Run `npm test` for the typing test and key mapping checks.

GitHub Actions builds all installers when a `v*` tag is pushed and publishes the artifacts after the builds succeed. A manual workflow run produces build artifacts for review.

For a local installation that retains Input Monitoring across updates, run `bash Support/SignLocally.sh --init` once. Subsequent builds reuse the dedicated signing identity stored in `~/Library/Application Support/Keygrain/Signing`. Keep that folder private and reuse the identity for future updates. macOS requires one approval when moving from the old ad hoc build to the new signing identity. This identity signs local builds. An Apple-issued code-signing identity can also be selected through `KEYGRAIN_SIGN_IDENTITY` and used consistently across updates. [Apple’s code-signing requirements](https://developer.apple.com/documentation/Technotes/tn3127-inside-code-signing-requirements?changes=_3)
