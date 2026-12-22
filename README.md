| **Project status:** DRIV3R for iOS has been developed and only tested on an iPhone 14 Pro Max; other devices have not been verified yet. |
|:--|

<div align="center">

An unofficial iPhone and iPad port of **DRIV3R** (PC), with touch controls that switch between driving and on foot, a full-screen city map and a native-feeling front end. It plays from your own game disc.

<a href="https://en.wikipedia.org/wiki/Driver_3">
  <img src="https://upload.wikimedia.org/wikipedia/en/6/68/Driver_3_cover.jpg" alt="DRIV3R cover art" width="260">
</a>

[![Latest release](https://img.shields.io/github/v/release/b4ttycre4se/wipport?label=release&color=brightgreen)](https://github.com/b4ttycre4se/wipport/releases/latest)
[![iOS 18+](https://img.shields.io/badge/platform-iOS%2018%2B%20(arm64)-000000?logo=apple&logoColor=white)](https://github.com/b4ttycre4se/wipport/releases)
[![Built with BCD](https://img.shields.io/badge/built%20with-BCD-orange)](#credits)
[![Open issues](https://img.shields.io/github/issues/b4ttycre4se/wipport?label=issues)](https://github.com/b4ttycre4se/wipport/issues)
[![Pull requests](https://img.shields.io/github/issues-pr/b4ttycre4se/wipport?label=pull%20requests)](https://github.com/b4ttycre4se/wipport/pulls)

[Download latest release](https://github.com/b4ttycre4se/wipport/releases/latest) · [Report an issue](https://github.com/b4ttycre4se/wipport/issues) · [Contribute](https://github.com/b4ttycre4se/wipport/pulls)

</div>

---

## About

**DRIV3R for iOS** is made to feel like a native port. You open it, it starts the game, and the controls change as you do: walking, driving, menus and map. You are not poking at a Windows desktop or juggling a keyboard overlay.

It is not a native port, and it doesn't pretend to be. Underneath, the original Windows game runs through **BCD**, built on Wine (see Credits). The difference is everything wrapped around it: a simple installer, touch controls designed for this one game, its own pause screen and map, graphics presets, and fixes for the things that gave away that it was a PC game.

A true native port can take months or years of hard work, if it happens at all. This approach gets much of that feel far sooner, using your own copy of the game. It was built and tuned on an **iPhone 14 Pro Max**, where it runs very stably in my testing. How well it runs on other devices depends on the hardware.

No game files are included. You supply a disc image (ISO) of your own PC copy, and the app downloads the Definitive Edition for you.

## What's next

If people like this, I'd love to give more games the same treatment, to enjoy until proper, official, stable ports come along. Let me know through [issues](https://github.com/b4ttycre4se/wipport/issues).

## Screenshots

All taken on an iPhone 14 Pro Max.

![On foot in Miami](screenshots/on-foot.jpg)
![Driving past the Miami Beach Convention Center](screenshots/driving.jpg)
![On foot at night in the rain](screenshots/night.jpg)

## What game files you need

**Recommended: a disc image (ISO) of the European PC release of DRIV3R (the patched re-release).**

The app looks for these files at the top level of the disc:

`setup.exe` · `data1.hdr` · `data1.cab` to `data7.cab` · `layout.bin`

Other regions and releases have not been tested. A disc with a different layout will be rejected with a list of what is missing. Console versions (PS2, Xbox, GBA) will not work.

**Or: an existing game folder.** It must be the PC game **with the Definitive Edition already added** (it contains `Driv3r Definitive Edition.exe` and `dinput8.dll`). The automatic control switching was made for this version of the game and depends on the loader it ships with. A plain retail install is not supported.

## Automatic Definitive Edition download

You don't need to find, unpack or merge the mod yourself. After the app recognises your disc, tap **Install game (downloads the Definitive Edition, 2.7 GB)** and it will:

1. Download the Definitive Edition from ModDB (about 2.67 GB).
2. Check and unpack it.
3. Add the remaining files it needs from your disc.
4. Start the game.

It takes a while and needs about **9 GB of free storage**. Use Wi-Fi, keep the phone charged and keep the app open. If the download fails, get the Definitive Edition files yourself, unpack them and use **Add Definitive Edition files** once the disc game is installed.

<img src="screenshots/installing.jpg" alt="Downloading the Definitive Edition" width="260">

> The **Install from disc only** button skips the mod. The automatic touch layouts need the Definitive Edition, so use the full install.

## Requirements

- An iPhone or iPad on **iOS 18 or later**. Only the iPhone 14 Pro Max has been tested.
- **JIT enabled.** The app does not enable it for you. If you use StikDebug inside LiveContainer, turn on **Use LiveContainer's Bundle ID**.
- The game files described above.
- If you’re using LiveContainer and can’t select your ISO folder, hold down the IPA in LiveContainer, enable Fix File Picker, then try selecting the ISO again.
- About **9 GB of free storage** and an internet connection for the first install.

## Installing

1. Sign and install the IPA with your usual sideloading tool.
2. Copy your ISO somewhere the Files app can see it.
3. Open the app with JIT enabled and tap **Choose disc image (ISO)**.
4. When it says the disc was found, tap **Install game**.
5. After that, opening the app starts the game.

A new install begins with a fresh save. Any save folder that came with the game files is renamed and kept, not deleted.

## Touch controls

The layout changes by itself as you move between menus, walking and driving. The buttons are placed around the game's own health bars, weapon display and minimap.

| On foot | Driving |
|:--|:--|
| Move stick | Steer left and right |
| Drag right side to look | Swipe left, right or down to look |
| Shoot, draw or holster | Accelerate |
| Reload, next weapon | Brake and reverse |
| Jump, crouch or roll | Handbrake |
| Enter vehicle, action | Exit vehicle, horn |
| Camera view | Camera view |

**Menus and cutscenes** have arrows, OK and Back, a keyboard button for typing names, a mouse button for anything that needs a pointer, and a skip button on in-game screens.

## City map

The map button replaces the game's pause map with a full-screen one, drawn from the game's own map files so it stays sharp at any zoom. Drag to move, pinch to zoom, and choose the city.

| Miami | Nice | Istanbul |
|:--:|:--:|:--:|
| ![Miami](screenshots/map-miami.jpg) | ![Nice](screenshots/map-nice.jpg) | ![Istanbul](screenshots/map-istanbul.jpg) |

## Pause menu and settings

![Pause menu](screenshots/pause-menu.jpg)

- **Graphics quality:** presets up to the level that suits your device. They change resolution, frame rate and the game's graphics options. High on the 14 Pro Max is 720 lines at up to 60 FPS.
- **Camera speed:** 25% to 100%.
- **Quit game** and **Licences** are here too.

## What makes it feel native

- Opens straight into the game, with no desktop or launcher to get through.
- Intro logo films are skipped and Auto-Aiming is on.
- Start prompts tell you to tap the tick instead of pressing Enter (English text).
- Includes the widescreen and rain droplet fixes that come with the Definitive Edition.

## Good to know

- Graphics options and the keys used by the touch controls are written again at every start, so changes made in the game's own Options do not stay.
- A new graphics preset applies the next time the game starts.
- **Quit game** closes the app at once. Unsaved progress is lost.
- The map has no player marker, and it opens on the last city you picked.
- Occasional frame drops can happen.

## Credits

- Includes work from [BCD](https://github.com/thebcd69/bcd-games) by thebcd69, which is built on [Madeira](https://github.com/willfaust/Madeira) by Will Faust and on Wine.
- The **DRIV3R Definitive Edition** mod and its authors, including the community fixes it ships with.
- [Unshield](https://github.com/twogood/unshield), used to unpack the disc's installer.
- **iOS port** by b4ttycre4se.

## Licence

Free software under the **GNU General Public License version 3**, with the additional terms of BCD's section 7. See `LICENSE`.

*DRIV3R*, *Driver* and their trademarks belong to their owners. This is an unofficial fan project and is not affiliated with or endorsed by them.
