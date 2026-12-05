<p align="center"><img src="Docs/Images/icon.png" alt="" width="96"></p>

<h1 align="center">Sony XM5 Manager</h1>

<p align="center">Control your WH-1000XM5 from the macOS menu bar.</p>

<p align="center">
  <a href="https://github.com/heyaaakash/sonyxm5-manager/releases/latest">Download for Mac</a> ·
  <a href="Docs/CLI.md">CLI guide</a> ·
  <a href="Docs/COMPATIBILITY.md">Compatibility</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/listen-dark.png">
    <img src="Docs/Images/listen-light.png" width="382" alt="Listen tab with headset battery, noise cancelling, ambient mode, and playback controls">
  </picture>
</p>

## Install

1. Download `SonyXM5Manager-1.0.0-universal.dmg` from the [latest release](https://github.com/heyaaakash/sonyxm5-manager/releases/latest). It runs on macOS 13 Ventura or later and includes Apple Silicon and Intel builds.
2. Open the DMG, drag **Sony XM5 Manager** into Applications, and launch it. Allow Bluetooth access when prompted. This release uses ad-hoc signing and ships without notarization. If macOS blocks the first launch, follow Apple’s [Open Anyway instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac).
3. Pair and connect your headphones in macOS Bluetooth settings. Click the headphones icon in the menu bar.

The app uses the headset’s Bluetooth settings channel and works locally without an account. Available controls depend on what the headset reports. [Privacy and removal](Docs/PRIVACY.md)

## Controls

| Tab | What you can do |
| --- | --- |
| **Listen** | Switch between noise cancelling, ambient sound, and Off. Adjust ambient level, Focus on Voice, and headphone volume. Play, pause, or skip tracks. |
| **Sound** | Choose an EQ preset, adjust the five bands and Clear Bass, or toggle DSEE Extreme. |
| **Device** | Switch audio between connected hosts, toggle multipoint, and change connection priority, Speak-to-Chat, touch input, voice guidance, wear detection, auto power off, and the NC/AMB button cycle. |

<table>
  <tr><th>Sound</th><th>Device</th></tr>
  <tr>
    <td><img src="Docs/Images/sound-dark.png" width="300" alt="Sound tab showing preset, equalizer bands, Clear Bass, and DSEE Extreme"></td>
    <td><img src="Docs/Images/device-light.png" width="300" alt="Device tab showing two audio hosts, Switch Audio, and Bluetooth settings"></td>
  </tr>
</table>

The screenshots use the app’s demo headset. See [all six screenshots](Docs/SCREENSHOTS.md).

## Headset support

The WH-1000XM5 is the primary model. Live tests on firmware 2.4.1 confirmed noise mode, EQ presets, touch lock, multipoint, source switching, connection priority, and playback. The app also recognizes the WH-1000XM5SA. That variant still needs hardware testing. The [compatibility matrix](Docs/COMPATIBILITY.md) records what passed on hardware and what still needs verification.

## Build from source

You’ll need a Mac with the Swift 6 toolchain and Apple command-line tools.

```sh
git clone https://github.com/heyaaakash/sonyxm5-manager.git
cd sonyxm5-manager
./test.sh
./run.sh --demo
./build_app.sh
```

The last command produces the app, DMG, and checksum in `dist/1.0.0/`. See [Contributing](CONTRIBUTING.md), the [release guide](Docs/RELEASING.md), and the [changelog](CHANGELOG.md).

Sony XM5 Manager is an independent project. Sony’s Sound Connect app remains the place to install headset firmware updates. Source is available under the [MIT License](LICENSE).

[Report a bug](https://github.com/heyaaakash/sonyxm5-manager/issues/new/choose) · [Security reporting](SECURITY.md) · [Protocol references and credits](Docs/RESEARCH.md)
