<p align="center"><img src="icon/AppIcon-1024.png" width="160" alt="LidAwake icon"></p>

# LidAwake ☕

A tiny macOS menu bar app with one toggle: **keep your Mac running with the lid closed** — no external display needed.

Under the hood it flips `pmset -a disablesleep 1/0`.

⭐ **If LidAwake is useful to you, please [star this repo](https://github.com/yeshrajawat/LidAwake)!** It helps other people find it.

<p align="center"><img src="docs/screenshot.png" width="400" alt="LidAwake menu with the switch on and a timer counting down"></p>

## Install

### Easiest: ask Claude

If you use [Claude Code](https://claude.com/claude-code), just paste this:

> Install LidAwake from https://github.com/yeshrajawat/LidAwake

Claude follows the steps here: it runs the installer below and tells you how to use the app.

### One command in Terminal

```sh
curl -fsSL https://raw.githubusercontent.com/yeshrajawat/LidAwake/main/install.sh | bash
```

This downloads the latest release into `/Applications`, clears the "unidentified developer" block and opens the app. Run it again any time to update.

### Manual download

1. Download `LidAwake.zip` from [Releases](../../releases), unzip, and move `LidAwake.app` to `/Applications`.
2. The app isn't notarized, so the first launch is blocked. Either:
   - Right-click the app → **Open** → **Open**, or
   - **System Settings → Privacy & Security → Open Anyway**, or
   - run `xattr -cr /Applications/LidAwake.app`
3. A cup icon appears in the menu bar.

Requires macOS 13+. Universal binary (Apple Silicon + Intel).

## Usage

Click the cup in the menu bar:

- **Switch:** flip *Keep Awake with Lid Closed* on or off. When on, it stays on until you turn it off.
- **Timer:** under *Keep awake for…* pick 15 min, 30 min, 1 h, 2 h, 4 h or 8 h. It turns on and switches itself off when the time is up. The countdown shows next to the cup.

**Password:** changing this setting needs administrator rights. The first time, LidAwake offers a one-time setup: enter your password once, and your account may then run exactly `pmset -a disablesleep 1` and `pmset -a disablesleep 0` without a password, nothing else. After that, the switch and the timer never ask again. Choose **Ask Every Time** if you'd rather enter your password for each change.

To undo the setup: `sudo rm /etc/sudoers.d/lidawake`

The auto-off runs as a launchd job, so it still fires if you quit the app or walk away.

- Filled cup: on. The Mac won't sleep, even with the lid closed.
- Outline cup: off. Normal sleep.

- **Launch at Login:** tick it in the menu to start LidAwake automatically when you log in. If macOS asks, allow it in **System Settings → General → Login Items**.

- **About LidAwake** shows the version and links to this project. **Report an Issue…** opens a new GitHub issue with your LidAwake and macOS version filled in.

Check the current state anytime with `pmset -g | grep SleepDisabled`.

## ⚠️ Caveats

- **Heat:** don't put a running Mac in a bag or on a soft surface while this is on.
- **Battery:** drains faster; best used on power.
- **Persists:** without a timer, the setting survives quitting the app and rebooting. Switch it off before quitting, or run `sudo pmset -a disablesleep 0`.
- **Timer and reboot:** a restart cancels a running timer, but sleep stays disabled. Switch it off after rebooting.
- **Versions 1.0 to 1.2:** their timer never switched off. Update to 1.3 or later.

## Build from source

```sh
./build.sh   # produces LidAwake.app and LidAwake.zip
```

The app icon is drawn in code. To change it, edit `icon/make_icon.swift`, then run:

```sh
swift icon/make_icon.swift && iconutil -c icns icon/AppIcon.iconset -o icon/AppIcon.icns && rm -rf icon/AppIcon.iconset
```

Needs the Xcode Command Line Tools (`xcode-select --install`).

## Support

If this saved you from buying a dongle, a ⭐ on [GitHub](https://github.com/yeshrajawat/LidAwake) is much appreciated. Issues and pull requests are welcome too.

## License

MIT
