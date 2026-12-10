#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
cat > QuickSums.swift <<'QUICK_SUMS_SWIFT'
import AVFoundation
import Combine
import Foundation
import SwiftUI

@main
struct QuickSums: App {
    var body: some Scene {
        WindowGroup { PracticeView() }
    }
}

private struct Sum {
    let first = Int.random(in: 1...12)
    let second = Int.random(in: 1...12)
    var answer: Int { first + second }
}

private struct PracticeView: View {
    @State private var sum = Sum()
    @State private var answer = ""
    @State private var score = 0
    @State private var seconds = 300
    @State private var deadline: Date?
    @State private var finished = false
    @State private var voice = AVSpeechSynthesizer()
    @FocusState private var answering: Bool
    private let ticks = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 24) {
            Text("Quick Sums").font(.largeTitle.bold())
            HStack {
                Text("Score \(score)")
                Spacer()
                Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
            }
            .font(.headline.monospacedDigit())

            Spacer(minLength: 4)
            if deadline != nil {
                Text("\(sum.first) + \(sum.second)")
                    .font(.system(size: 58, weight: .bold, design: .rounded))
                TextField("Answer", text: $answer)
                    .keyboardType(.numberPad)
                    .font(.largeTitle.monospacedDigit())
                    .multilineTextAlignment(.center)
                    .textFieldStyle(.roundedBorder)
                    .focused($answering)
                    .onAppear { answering = true }
                    .onChange(of: answer) { _, value in
                        if Int(value) == sum.answer && Date() < (deadline ?? .distantPast) {
                            score += 1
                            answer = ""
                            nextQuestion()
                        }
                    }
                Button("Repeat question", systemImage: "speaker.wave.2", action: speak)
            } else {
                Text(finished ? "You solved \(score) sums." : "Five minutes of addition practice.")
                    .font(.title3)
                Button(finished ? "Play again" : "Start practice", action: start)
                    .buttonStyle(.borderedProminent)
            }
            Spacer(minLength: 4)
        }
        .padding(24)
        .onReceive(ticks) { now in
            guard let deadline else { return }
            seconds = max(0, Int(ceil(deadline.timeIntervalSince(now))))
            if seconds == 0 {
                self.deadline = nil
                finished = true
                answering = false
                voice.stopSpeaking(at: .immediate)
            }
        }
    }

    private func start() {
        score = 0
        seconds = 300
        answer = ""
        deadline = Date().addingTimeInterval(300)
        nextQuestion()
    }

    private func nextQuestion() {
        sum = Sum()
        speak()
    }

    private func speak() {
        voice.stopSpeaking(at: .immediate)
        let prompt = AVSpeechUtterance(string: "\(sum.first) plus \(sum.second)")
        prompt.voice = AVSpeechSynthesisVoice(language: "en-US")
        voice.speak(prompt)
    }
}
QUICK_SUMS_SWIFT
cat > Info.plist <<'QUICK_SUMS_PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleDisplayName</key><string>Quick Sums</string>
    <key>CFBundleExecutable</key><string>QuickSums</string>
    <key>CFBundleIdentifier</key><string>app.zetamacvoice.quicksums</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>QuickSums</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSRequiresIPhoneOS</key><true/>
    <key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
    <key>MinimumOSVersion</key><string>17.0</string>
    <key>UIDeviceFamily</key><array><integer>1</integer></array>
    <key>UILaunchScreen</key><dict/>
</dict>
</plist>
QUICK_SUMS_PLIST
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
bundle="$work/Payload/QuickSums.app"
mkdir -p "$bundle"
cp Info.plist "$bundle/"
plutil -lint "$bundle/Info.plist"

sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos swiftc -sdk "$sdk" -target arm64-apple-ios17.0 \
    -parse-as-library -O QuickSums.swift -o "$bundle/QuickSums"
xcrun lipo "$bundle/QuickSums" -verify_arch arm64
(cd "$work" && zip -qr QuickSums-unsigned.ipa Payload)
mv "$work/QuickSums-unsigned.ipa" .
