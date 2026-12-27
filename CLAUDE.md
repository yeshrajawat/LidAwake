# LidAwake: notes for Claude

LidAwake is a macOS menu bar app (Swift/AppKit, no Xcode project) that keeps a Mac awake with the lid closed by running `pmset -a disablesleep 1/0` with admin rights.

## If the user asks you to install LidAwake

Run the installer. It downloads the latest release into /Applications, clears the quarantine flag and opens the app:

```sh
curl -fsSL https://raw.githubusercontent.com/yeshrajawat/LidAwake/main/install.sh | bash
```

Then tell the user:
- Click the ☕ cup in the menu bar and flip **Keep Awake with Lid Closed**, or pick a time under **Keep awake for…**.
- The first time, it offers a one-time setup (password once) so later changes need no password. It installs `/etc/sudoers.d/lidawake`, which allows only `pmset -a disablesleep 0/1`.
- Optional: tick **Launch at Login**.
- Don't put a running Mac in a bag while it's on, because it can overheat.

To turn it off without the app: `sudo pmset -a disablesleep 0` (the user must run this, since it needs their password).
To uninstall: quit the app, run `sudo pmset -a disablesleep 0` and `sudo rm -f /etc/sudoers.d/lidawake`, then delete `/Applications/LidAwake.app`.

## Working on the code

- `main.swift`: the whole app. `Info.plist`: bundle metadata and version.
- `./build.sh`: builds a universal `LidAwake.app` and `LidAwake.zip` (both git-ignored).
- `icon/make_icon.swift`: draws the icon. See README for the regenerate command.
- Timer auto-off: with the sudoers rule it's a user launchd agent `gui/<uid>/local.lidawake.timer` (plist in `~/Library/Application Support/LidAwake`) that runs `sudo -n pmset -a disablesleep 0`. Without the rule ("Ask Every Time") it's a root job `system/local.lidawake.timer` (plist in `/var/run`).
- Password dialogs must be shown after the menu closes (`runAfterMenuCloses`), or the open menu swallows the keyboard.
- Releases: bump `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`, commit, push, tag `vX.Y`, then `gh release create vX.Y LidAwake.zip`. The asset must be named `LidAwake.zip` so the installer's "latest" link keeps working.
