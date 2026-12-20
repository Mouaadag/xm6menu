# XM6Menu

*[Version française](README.fr.md)*

A small macOS menu bar app to control Sony WH-1000XM6 headphones from a Mac. Sony only ships its companion app (Sound Connect) for phones; XM6Menu brings the essentials to the Mac.

This is an independent project, not affiliated with Sony. See [Disclaimer](#disclaimer).

<p align="center">
  <img src="docs/images/panel-light.png" width="300" alt="The XM6Menu panel in light appearance: noise control, listening mode, equalizer, devices, Bluetooth connection">
  <img src="docs/images/panel-dark.png" width="300" alt="The XM6Menu panel in dark appearance, with ambient sound and a custom equalizer curve">
</p>

<p align="center"><em>The panel, shown with sample data.</em></p>

## What it does

A headphones icon in the menu bar opens a panel where you can:

- switch between noise cancelling, ambient sound and off, and set the ambient sound level;
- choose the listening mode;
- choose an equalizer preset and adjust the bands of the custom presets;
- see the devices linked to the headphones, switch playback between them, connect one;
- choose the Bluetooth connection priority (sound quality or stable connection);
- power the headphones off;
- see the battery level.

The panel shows the real state of the headphones: a change made on the headphones or from the phone appears within about a second.

## Requirements

- macOS 27 on Apple Silicon (the panel uses Liquid Glass controls);
- Xcode with the Swift command line tools;
- CMake.

Only the WH-1000XM6 has been tested. Other Sony models may advertise the same control service.

## Install with Homebrew

```bash
brew install mouaadag/tap/xm6menu
```

```bash
xm6menu
```

The first command downloads the sources and builds the app on your Mac: it needs Xcode and takes a couple of minutes. The second copies `XM6Menu.app` to `/Applications` and starts it. On first launch, macOS asks for Bluetooth access.

To update, run `brew upgrade xm6menu`, then `xm6menu` again. macOS asks for Bluetooth access again after each update, because an app built this way has no stable signature.

## Build and install

There is no prebuilt download. Homebrew, above, builds the app from source for you; the steps below do the same by hand.

```bash
git clone --recurse-submodules https://github.com/Mouaadag/xm6menu.git
```

```bash
cd xm6menu
```

```bash
scripts/build-libmdr.sh
```

```bash
scripts/install.sh
```

`scripts/install.sh` builds the app, stops a running copy if there is one, copies `XM6Menu.app` to `/Applications` and starts it. Pass another folder as argument to install elsewhere. On first launch, macOS asks for Bluetooth access.

To build without installing, run `scripts/bundle-app.sh XM6Menu XM6Menu`; the result is `build/XM6Menu.app`. Tests run with `swift test`, after `scripts/build-libmdr.sh`.

### Renamed headphones

XM6Menu saves the Bluetooth address in local preferences so it can find the headphones after a rename. If you renamed them before first launch or several devices have the same model name, use `Choose headphones` to identify your WH-1000XM6. The last digits of each address distinguish devices with identical names.

The menu uses the Bluetooth services already known to macOS. If your renamed headphones are missing, connect them in the Mac's Bluetooth settings and reopen the panel. Selecting headphones does not initiate an audio connection.

### Checking the live panel

Quit XM6Menu, then run `/Applications/XM6Menu.app/Contents/MacOS/XM6Menu --check-live` in Terminal. The app reports the current headset state and minimum panel size. Click the headphones icon to log the actual panel and settings viewport sizes. The diagnostic does not change headset settings.

### Keeping the Bluetooth permission across rebuilds

Without a signing certificate the app gets an ad hoc signature that changes on every build, and macOS asks for Bluetooth access again each time. To avoid it, create a local code signing certificate once:

1. Open Keychain Access, menu Keychain Access > Certificate Assistant > Create a Certificate.
2. Name: `XM6Menu Local Signing`. Identity type: Self-Signed Root. Certificate type: **Code Signing** (the default, S/MIME, cannot sign an app).
3. Confirm. The certificate lands in the login keychain.

The build scripts use it as soon as it exists and say so in their output. On the first signature macOS asks for your login password so that `codesign` may use the key: choose "Always Allow".

## Limits

- **The headphones cannot be turned on from the Mac.** Powered off, they listen to nothing.
- **One controller at a time.** The headphones accept a single control app, and the last one to connect wins. When Sony's phone app takes over, XM6Menu yields and does not take control back by itself: it reconnects when you open its panel, which takes a few seconds, and stays out across the Mac's sleep. It does reconnect when the app starts and when the headphones come back after having been disconnected from the Mac (powered off, out of range). Conversely, opening the panel disconnects Sony's phone app if it is in use.
- **The app never pulls the headphones to the Mac on its own.** If they are not linked to the Mac, the panel says so and offers `Connect to this Mac`.
- **The protocol is not official.** It was reverse engineered by the open source project SonyHeadphonesClient; a headphones firmware update may change it.

## Looking at the panel without headphones

`XM6Menu --preview <scenario> [--dark]` opens the panel in a real window with sample data. Try `connected`, `ambient-custom-eq`, `alert`, `yielded`, `not-connected`, `choose-headset` or `crowded`. The last scenario shows eight devices and an alert. When space is tight the settings scroll while the alert and footer remain visible. `XM6Menu --check-layout` checks section widths and four panel heights. Adding `--save <file.png>` to `--preview` writes a picture of the panel and quits; the pictures at the top of this page were made that way.

## Diagnostics

`XM6Probe` talks to the headphones the way the app does and writes a text report.

```bash
scripts/bundle-app.sh XM6Probe XM6Probe
```

```bash
open -W build/XM6Probe.app --args --out "$PWD/build/probe.txt"
```

The report contains the names and Bluetooth addresses of your devices: read it before sharing it. Options are described at the top of `Sources/XM6Probe/Probe.swift`.

## Code layout

- `vendor/SonyHeadphonesClient`: the `libmdr` library (Sony protocol), a Git submodule pinned to one commit.
- `Sources/CMDR`: exposes the library's C interface to Swift.
- `Sources/MDRBridge`: the only Swift code that talks to the library and to Bluetooth.
- `Sources/HeadphoneKit`: model, link logic and the state observed by the interface, with no hardware dependency.
- `Sources/XM6Menu`: the app.
- `docs/`: design document, plan and manual checks (in French).

## License

MIT, see [LICENSE](LICENSE). XM6Menu builds on [SonyHeadphonesClient](https://github.com/mos9527/SonyHeadphonesClient) and on fmt, both MIT licensed; their texts are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

## Disclaimer

XM6Menu is an independent project. It is not affiliated with, endorsed by or supported by Sony. "Sony", "WH-1000XM6" and "Sound Connect" are trademarks of their respective owners. The protocol it uses is not documented by Sony: the software is provided as is, without warranty, and you use it at your own risk.
