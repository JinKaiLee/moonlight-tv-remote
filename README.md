# Moonlight Remote for Apple TV

Build a separate Moonlight TV app on GitHub's Mac runner, then download it to a Windows PC for signing and installation. No local Mac or macOS virtual machine is required for the build.

The custom controls are designed for desktop streaming:

- Siri Remote Up/Down edge presses scroll immediately; holding repeats scrolling.
- Left/Right edge presses send distinct arrow-key taps for previous/next media; holding repeats.
- Physical Back acts on press-down, using the included Windows companion to send browser Back in browsers/File Explorer and Escape in Telegram and other apps.
- Play/Pause retains Moonlight's existing disconnect action.
- Keyboard arrows, clickpad pointer movement and centre clicks retain their existing behavior.

Revision 4 reads the second-generation Siri Remote's physical outer ring using Apple's `GCInputDirectionalCardinalDpad`. It reads pointer motion from the separate analog `GCInputDirectionalDpad` surface. UIKit and Game Controller input modes are mutually exclusive, so only the physical profile owns the second-generation remote during a stream. This prevents generated navigation gestures and gesture cancellation from changing button identity or stopping a held direction. Up/Down use equal and opposite wheel notches and the same repeat timing. Swipes move the pointer; center presses click or drag. Back sends contextual Back, and Play/Pause disconnects. A short on-screen label identifies the detected button and shows whether physical clickpad support was selected. The existing UIKit path remains available for remotes without a digital cardinal pad. Ordinary keyboard handling and the other Sunshine hosts are unchanged.

The Windows companion, `TvRemoteActions.cs`, handles only F24 from the custom client's Back button. It uses a single registered hotkey, no keyboard hook, no network service, and no key logging. Compile it with the .NET Framework C# compiler and System.Windows.Forms reference. Run `--self-test` for routing/layout checks, `--start` when the TV desktop session starts, and `--stop` when that session ends. It has no taskbar window. If another application already owns F24, it reports failure without replacing that registration. The helper does not move focus. All streams still share one Windows session and its active window; click inside the TV's app before navigating it.

## Build

1. Add these prepared files to a GitHub repository named `moonlight-tv-remote`.
2. Open **Actions → Build Apple TV remote controls → Run workflow**.
3. Once the build succeeds, download **MoonlightRemote-AppleTV** from that run.
4. Extract the downloaded archive and locate `MoonlightRemote-unsigned.ipa`.

The prepared workflow runs only in a **public** repository, where GitHub provides free standard Mac runners. Uploading these files publicly makes this project and its changes visible under your GitHub account. The package contains code, the patch and licensing files. It does not include Windows host configurations or pairing credentials. A private repository requires checking the account's included usage before adjusting the workflow to permit a run.

The workflow starts only when requested, has a 30-minute limit, uses read-only repository access, and does not require an Apple account, certificate, or private signing key. It builds for a physical Apple TV, rather than the simulator. The result remains unsigned. Each build includes the corresponding modified source and a checksum manifest. Build files are retained for 7 days; build logs for 3 days.

## Install and verify

Sign the IPA for the target Apple TV using your existing tvOS signing service. Signulous supports uploading a custom tvOS IPA and pushing it to a registered Apple TV. The bundle identifier is kept stable across revisions so updates can retain the custom app's data and pairing. Keep the App Store Moonlight installed while evaluating this separate app. ATVLoadly is an alternative Windows signing/installation tool, but free Apple account signing can encounter existing certificate limits.

- [ATVLoadly project](https://github.com/bitxeno/atvloadly)
- [Windows downloads](https://github.com/bitxeno/atvloadly/releases)

Connect this app to your existing Sunshine TV instance and test scrolling on a normal webpage, then Left/Right and Back in Telegram's media viewer. Confirm scrolling stops when you release the button or leave the stream. Keep the laptop and iPad on their existing hosts and verify they still show separate displays.

Revision 3 still produced unreliable Down/Left behavior in the user's second-generation remote test. Revision 4 uses the dedicated physical profile instead of remapping the unexpected UIKit events. It restores input preferences, releases mouse buttons, and stops repeating on disconnection, backgrounding, an alert, or leaving the stream. The build runs direction-selection checks, including UIKit's zero-valued Up constant, before compiling the tvOS app. Physical remote behavior still requires verification on Apple TV after installation. An application's media viewer may also react to mouse-wheel input; Left/Right are sent as keyboard arrows.

## Source

Based on [official Moonlight iOS/tvOS](https://github.com/moonlight-stream/moonlight-ios), pinned at revision `02dc9780496eeeac6d01c8bbdccb8b6fe71ef28a`. The complete changes are in `siri-remote.patch`. The build uses the upstream submodule revisions. Moonlight is licensed under GNU GPL v3; see `LICENSE.txt`.
