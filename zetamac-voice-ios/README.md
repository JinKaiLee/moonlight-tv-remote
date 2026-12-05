# Zetamac Voice

## Question flow

Practice previews the next question so you can start solving it before entering your current answer. After a correct answer, the preview moves into the active position and the answered card fades out. The answer keypad stays active during the transition. In **Settings → Appearance → Question flow**, choose the direction, tilt, perspective, and card color. **Classic** keeps the single-question layout.

## OpenAI text to speech

For offline practice, select **Settings → Speech → Voice → Marin · Calm**. This AI-generated voice uses recordings of numbers 2–200 and all four operators, so it covers the default practice ranges. Questions outside those recordings use Natural 1.

For spoken practice questions, open **Settings → Speech → Voice → OpenAI voice**. Choose a voice and an optional vibe. With **Automatic speech** on, the app reads the first question and each new question. **Repeat** reads the current question, and the speaking speed and volume sliders apply to the OpenAI voice. The app prepares the next question's audio during practice. If the speech server is unavailable, the app reads the question with an Apple voice.

For arbitrary text, open **Settings → OpenAI Text to Speech**. Choose a voice and an optional vibe, enter up to 1,000 characters, then tap **Generate and Play**. **Replay** uses the audio already generated. **Save Audio** exports a WAV file through Files. Both screens share the same speech server connection.

The catalog includes all 13 built-in voices listed for the Speech API and all 29 presets from the [OpenAI.fm source library](https://github.com/openai/openai-fm/blob/main/src/lib/library.ts) (catalog source blob `82f8fc15659eeafbdd82776d85fe63a68ddbdc12`). Preset prompts and scripts are included under the accompanying MIT license. The server sends the selected prompt as `instructions` to `/v1/audio/speech` using `gpt-4o-mini-tts`. OpenAI lists January 6, 2027 as the shutdown date for that model. [OpenAI text-to-speech guide](https://developers.openai.com/api/docs/guides/text-to-speech)

### Connect the app

The server requires Node.js 22 or newer. Set the API key in the server environment. Use a separate random token for access from the iPhone. In PowerShell 7, run the following from the project folder.

```powershell
$env:OPENAI_API_KEY = Read-Host -MaskInput 'OpenAI API key'
$env:ZETAMAC_TTS_TOKEN = [Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
Write-Host $env:ZETAMAC_TTS_TOKEN
node Server/openai-tts.mjs
```

Route an HTTPS address reachable by the iPhone to the server at `127.0.0.1:8787` through an HTTPS reverse proxy. Enter the HTTPS address and the generated access token in **Speech Server → Save Connection**. The app saves the server token in Keychain. The OpenAI API key belongs in the server environment.

### Download the sample library

With `OPENAI_API_KEY` set, run `node Server/download-samples.mjs` in the project folder. It generates one WAV per voice and one per vibe under `dist/openai-tts-samples`, up to 42 API requests. A rerun skips existing clips. The voices run through the Speech API.

Version 1.4 adds two built-in English voices using KittenTTS and Sherpa-ONNX. The app prepares the next question's speech during practice and keeps the Apple voices in the voice picker. Settings → Appearance → App Icon offers five Home Screen icons.

Version 1.3 automatically prefers downloaded Premium and Enhanced English voices and lets you preview a sample from each voice before choosing it. Settings → Appearance → Themes adds four palettes with per-theme accent colors and background tint, a live preview, and a reset button. Voice and theme preferences are saved on the device.

Version 1.2 adds a raised circular answer keypad inspired by the iPhone passcode screen. The familiar number order is preserved, with large separated keys nearer the middle of the screen. Settings → Keypad & comfort offers a saved height slider and the original iOS keypad. Custom keys accept answers immediately, include backspace and optional light haptics, and keep the native answer field for text accessibility and hardware input. Keypad settings use their own preference archive, leaving game settings and personal-best comparisons compatible.

Version 1.1 adds automatic offline game history, session details with solved questions and timing, progress charts, matching-settings personal bests, a one-time high-score chime, soft navigation sounds, independent effects volume and haptic controls. Ended-early sessions are labeled. Existing speech and practice preferences remain compatible; history begins with sessions played in this update because version 1.0 did not store games. Install updates over the existing app to retain preferences and history.

A native iPhone arithmetic app built with SwiftUI. Timed practice works offline with its on-device voices. Requires iOS 17 or later, including iOS 26 and iPhone 14 Pro.

Start a session, type each answer, and the next question appears and speaks immediately after a correct answer. Enter is not required, and the number keyboard stays focused. Repeat works even when automatic speech is off. Speech reads only the question. Pause suspends both the countdown and speech; leaving the app also pauses the session.

Settings persist through AppStorage. Each operation has its own two whole-number ranges from 0 to 9,999. Subtraction reverses addition: choose the answer and subtrahend ranges. Division reverses multiplication: choose the quotient and nonzero divisor ranges. This keeps all answers nonnegative integers. Duration is adjustable from 1 to 3,600 seconds. English voices installed on the phone, speaking speed, speech volume, automatic speech, and system/light/dark appearance can be selected. Audio follows the system-selected output, including AirPods and Bluetooth headphones.

Practice questions, scoring, and history run locally. When you select an OpenAI practice voice, the app sends the question text to OpenAI through the speech server. The app uses no analytics, advertising, or microphone input. It does not load or wrap the Zetamac website. The included [KittenTTS Nano model](https://huggingface.co/KittenML/kitten-tts-nano-0.8-int8) and [Sherpa-ONNX runtime](https://github.com/k2-fsa/sherpa-onnx/tree/v2.0.3) generate the natural voices on the iPhone.

## Project

Run `bash BuildScripts/fetch-voice-model.sh` to fetch the pinned model assets. Open `ZetamacVoice.xcodeproj`, select the shared `ZetamacVoice` scheme, and build. `Core/ArithmeticCore.swift` is shared between the app and the Swift Package core tests. `BuildScripts/create_project.py` can reproduce the project without XcodeGen or CocoaPods.

`swift test` exercises generation, exact division, answer advancement, invalid input, deadline boundaries, pause/resume, and preference encoding. The Xcode UI tests check the keyboard, timer, saved preferences, natural voice playback, and icon picker. Physical iPhone playback and headphone routing need a device check after installation.

`BuildScripts/build-ios.sh OUTPUT_DIRECTORY` checks Xcode and the iOS SDK, runs both test suites on a newly created iPhone 14 Pro simulator, and builds an unsigned ARM64 iPhone device app. It packages the real device executable as `ZetamacVoice-unsigned.ipa`, suitable for signing with an existing iPhone Signulous membership. No Apple signing account or private signing material is required by the build service. The source project, checksums, build details, and test artifacts accompany the build.

Inspired by the question format and fast answer flow of arithmetic.zetamac.com. This implementation is independent source code.
