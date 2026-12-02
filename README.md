# Moonlight Remote for Apple TV

Build a separate Moonlight TV app on GitHub's Mac runner, then download it to a Windows PC for signing and installation. No local Mac or macOS virtual machine is required for the build.

The custom controls are designed for desktop streaming:

- Siri Remote Up/Down clicks scroll the page; holding repeats scrolling.
- Left/Right keep their normal arrow keys for previous/next media in the active app.
- Physical Back sends Escape to close a picture, dialog, or menu.
- Play/Pause retains Moonlight's existing disconnect action.
- Keyboard arrows, clickpad pointer movement and centre clicks retain their existing behavior.

Back means Escape, rather than browser-history navigation. Apps must support the corresponding key or mouse-wheel action. All streams still share one Windows session and its active window.

## Build

1. Add these prepared files to a GitHub repository named `moonlight-tv-remote`.
2. Open **Actions → Build Apple TV remote controls → Run workflow**.
3. Once the build succeeds, download **MoonlightRemote-AppleTV** from that run.
4. Extract the downloaded archive and locate `MoonlightRemote-unsigned.ipa`.

The prepared workflow runs only in a **public** repository, where GitHub provides free standard Mac runners. Uploading these files publicly makes this project and its changes visible under your GitHub account. The package contains code, the patch and licensing files. It does not include Windows host configurations or pairing credentials. A private repository requires checking the account's included usage before adjusting the workflow to permit a run.

The workflow starts only when requested, has a 30-minute limit, uses read-only repository access, and does not require an Apple account, certificate, or private signing key. It builds for a physical Apple TV, rather than the simulator. The result remains unsigned. Each build includes the corresponding modified source and a checksum manifest. Build files are retained for 7 days; build logs for 3 days.

## Install and verify

ATVLoadly's official project documents a native Windows app that can pair with Apple TV, sign a local IPA and install it. Confirm the TV's software is supported before installing; current releases require tvOS 17.4 or later. Complete any Apple account login and verification yourself. Keep the App Store Moonlight installed while evaluating this separate app.

- [ATVLoadly project](https://github.com/bitxeno/atvloadly)
- [Windows downloads](https://github.com/bitxeno/atvloadly/releases)

Connect this app to your existing Sunshine TV instance and test scrolling on a normal webpage, then Left/Right and Back in Telegram's media viewer. Confirm scrolling stops when you release the button or leave the stream. Keep the laptop and iPad on their existing hosts and verify they still show separate displays.

This modification has not yet been built on Xcode or tested with the physical Siri Remote. A successful cloud build checks compilation, not hardware behavior or installation compatibility.

## Source

Based on [official Moonlight iOS/tvOS](https://github.com/moonlight-stream/moonlight-ios), pinned at revision `02dc9780496eeeac6d01c8bbdccb8b6fe71ef28a`. The complete changes are in `siri-remote.patch`. The build uses the upstream submodule revisions. Moonlight is licensed under GNU GPL v3; see `LICENSE.txt`.
