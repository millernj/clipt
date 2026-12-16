# clipt

A clipboard manager for macOS 15 and later. clipt lives in the menu bar and saves what you copy. Press ⇧⌘V to search your history and paste an item into the app you're using.

## Install

Only download clipt from [this repository's Releases page](https://github.com/millernj/clipt/releases). Copies from anywhere else aren't official and could be modified to steal what you copy.

1. Download the DMG from the [latest release](https://github.com/millernj/clipt/releases/latest).
2. Drag **clipt** into **Applications** and open it.
3. clipt isn't distributed through Apple, so macOS blocks it the first time. Click **Done**, go to **System Settings → Privacy & Security**, and click **Open Anyway**.

To update, quit clipt and install the new version the same way. Your history and settings are kept.

## Getting started

Look for the clipboard icon in the menu bar. On the first launch, a welcome window asks for **Accessibility** permission, which lets clipt paste for you. Without it, clipt copies the item you pick and you press ⌘V yourself.

| Key | Action |
| --- | --- |
| ⇧⌘V | Open or close history (change it in Settings) |
| Type | Search |
| ↩ | Paste the selected item |
| ⌥↩ | Paste as plain text |
| ⌘1 – ⌘9 | Paste the item at that position |
| ⌘P | Pin or unpin; pinned items stay at the top and are never removed automatically |
| ⌘⌫ | Delete |
| Esc | Close |

From the menu bar icon you can copy recent items, pause capture, and clear history. Clear History keeps pinned items. In Settings, you can set how many items to keep and for how long, and choose apps whose copies are never saved.

## Privacy

- clipt skips copies that apps mark as concealed or temporary, as many password managers do. It also ignores 1Password, Bitwarden, LastPass, Keychain Access and Passwords by default.
- Other passwords can be saved, such as one you copy from a web page or a note. Delete it from your history, or pause capture before you copy it.
- Your history stays on your Mac, and clipt never connects to the internet.
- History is stored unencrypted in `~/Library/Application Support/clipt/`. Use FileVault to protect it.

## Uninstall

Quit clipt and delete it from Applications. To also delete your history and settings, run:

```sh
rm -rf ~/Library/Application\ Support/clipt
defaults delete dev.noahmiller.clipt
```

## Contributing

You'll need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
scripts/dev.sh        # build and (re)launch clipt
scripts/dev.sh stop   # quit it
scripts/test-core.sh  # run the ClipCore tests
```

Arguments after `run` are passed to the app. For example, `scripts/dev.sh run -hasShownWelcome NO` shows the welcome window again.

Debug builds are signed with an Apple Development identity. macOS ties the Accessibility permission to the app's signature, so a stable identity keeps that permission across rebuilds. To sign with your own team, run `DEVELOPMENT_TEAM=<team ID> scripts/dev.sh`.

The app is in `App/`. The capture, storage and search logic, and its tests, are in the `ClipCore` package. Design decisions, including how releases are built and signed, are recorded in [`docs/adr/`](docs/adr/).

To report a security problem, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
