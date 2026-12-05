import AVKit
import SwiftUI

struct RuleEditor: View {
    @EnvironmentObject private var model: PracticeModel
    @Binding var rule: OperationRule
    var body: some View {
        Form {
            Section { Toggle("Include \(rule.operation.title.lowercased())", isOn: $rule.enabled) }
            Section(rule.firstLabel) {
                RangeNumberRow(title: "Minimum", value: $rule.firstMinimum)
                RangeNumberRow(title: "Maximum", value: $rule.firstMaximum)
            }
            Section(rule.secondLabel) {
                RangeNumberRow(title: "Minimum", value: $rule.secondMinimum)
                RangeNumberRow(title: "Maximum", value: $rule.secondMaximum)
            }
            if let error = rule.validationMessage { Section { Text(error).foregroundStyle(.red) } }
            if rule.operation == .subtraction {
                Section { Text("Subtraction uses addition in reverse. The answer comes from your answer range; the number to subtract comes from the second range.").font(.footnote).foregroundStyle(.secondary) }
            } else if rule.operation == .division {
                Section { Text("Division uses multiplication in reverse, so every answer is a whole number. The divisor must be at least 1.").font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(rule.operation.title).navigationBarTitleDisplayMode(.inline)
        .onAppear { model.navigationFeedback() }
    }
}

private struct RangeNumberRow: View {
    let title: String
    @Binding var value: Int
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: $value, format: .number)
                .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 125)
                .accessibilityLabel(title)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    var body: some View {
        Form {
            Section {
                Picker("Answer keypad", selection: $model.inputPreferences.style) {
                    ForEach(AnswerKeypadStyle.allCases) { style in Text(style.title).tag(style) }
                }.pickerStyle(.segmented).accessibilityIdentifier("keypadStylePicker")
                if model.inputPreferences.style == .raised {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Keypad height")
                        Slider(value: $model.inputPreferences.elevation, in: 0...1, step: 0.05)
                            .accessibilityLabel("Keypad height").accessibilityIdentifier("keypadHeightSlider")
                        HStack { Text("Lower"); Spacer(); Text("Higher") }.font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Keypad & comfort") }
              footer: { Text("Raised circles place familiar, generously spaced keys nearer the middle of your iPhone. Your preferred height is saved automatically.") }
            Section {
                Toggle("Automatic speech", isOn: $model.preferences.automaticSpeech)
                    .accessibilityIdentifier("settingsAutoSpeech")
                NavigationLink { VoicePickerView() } label: {
                    LabeledContent("Voice", value: model.selectedVoiceName)
                }.accessibilityIdentifier("voiceSettingsLink")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Speaking speed")
                    Slider(value: $model.preferences.speechRate, in: 0.20...0.65, step: 0.01)
                        .accessibilityLabel("Speaking speed")
                    HStack { Text("Slow"); Spacer(); Text("Fast") }.font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Speech volume"); Spacer(); Text(model.preferences.speechVolume, format: .percent.precision(.fractionLength(0))).foregroundStyle(.secondary) }
                    Slider(value: $model.preferences.speechVolume, in: 0...1, step: 0.05)
                        .accessibilityLabel("Speech volume")
                }
                Button { model.testVoice() } label: { Label("Try voice", systemImage: "speaker.wave.2") }
            } header: { Text("Speech") } footer: { Text("Only the arithmetic question is read. The selected voice runs on your iPhone, including when you are offline.") }
            Section {
                NavigationLink { OpenAITTSView() } label: {
                    Label("OpenAI Text to Speech", systemImage: "waveform")
                }.accessibilityIdentifier("openAITTSLink")
            }
            Section {
                HStack {
                    Label("Audio output", systemImage: "headphones")
                    Spacer()
                    AudioRoutePicker().frame(width: 40, height: 32)
                }
            } footer: { Text("Speech follows your selected iPhone audio output, including AirPods and Bluetooth headphones.") }
            Section {
                Toggle("Sound effects", isOn: $model.feedbackPreferences.sounds)
                    .accessibilityIdentifier("effectsToggle")
                Toggle("Navigation sounds", isOn: $model.feedbackPreferences.navigationSounds)
                    .disabled(!model.feedbackPreferences.sounds)
                HStack {
                    Text("Effects volume")
                    Slider(value: $model.feedbackPreferences.volume, in: 0...1, step: 0.05)
                        .accessibilityLabel("Effects volume")
                }.disabled(!model.feedbackPreferences.sounds)
                Toggle("Haptic feedback", isOn: $model.feedbackPreferences.haptics)
                Button("Preview celebration", action: model.previewCelebration)
            } header: { Text("Feel & sound") }
              footer: { Text("A soft chime celebrates passing your previous best. Navigation taps stay subtle. Effects have their own volume; speech keeps its separate controls.") }
            Section("Appearance") {
                NavigationLink { ThemeSettingsView() } label: {
                    LabeledContent("Themes", value: model.themePreferences.preset.title)
                }.accessibilityIdentifier("themeSettingsLink")
                NavigationLink { AppIconPickerView() } label: {
                    Text("App Icon")
                }.accessibilityIdentifier("appIconSettingsLink")
                Picker("Appearance", selection: $model.preferences.appearance) {
                    ForEach(AppAppearance.allCases) { option in Text(option.title).tag(option) }
                }.pickerStyle(.segmented).accessibilityIdentifier("appearancePicker")
            }
            if let error = model.speechError { Section { Text(error).font(.callout).foregroundStyle(.secondary) } }
        }
        .scrollContentBackground(.hidden).background(theme.canvas)
        .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
        .onAppear { model.navigationFeedback() }
        .onDisappear { model.stopVoicePreview() }
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { model.navigationFeedback(); dismiss() }.accessibilityIdentifier("settingsDone") } }
    }
}

enum PracticeAppIcon: String, CaseIterable, Identifiable {
    case jade, ocean, violet, sunset, midnight

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var alternateName: String? { self == .jade ? nil : "AppIcon\(title)" }
    var preview: String { "IconPreview\(title)" }

    @MainActor static var current: Self {
        allCases.first { $0.alternateName == UIApplication.shared.alternateIconName } ?? .jade
    }
}

private struct AppIconPickerView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    @State private var selected = PracticeAppIcon.jade
    @State private var changing = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                ForEach(PracticeAppIcon.allCases) { icon in
                    Button { change(to: icon) } label: {
                        HStack(spacing: 14) {
                            Image(icon.preview).resizable().frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 11)).accessibilityHidden(true)
                            Text(icon.title).foregroundStyle(.primary)
                            Spacer()
                            if selected == icon { Image(systemName: "checkmark").foregroundStyle(theme.accent) }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("appIcon-\(icon.rawValue)")
                        .accessibilityAddTraits(selected == icon ? .isSelected : [])
                }
            } footer: {
                Text("Choose the icon that appears on your Home Screen.")
            }
            if let error { Text(error).foregroundStyle(.secondary) }
        }
        .disabled(changing)
        .scrollContentBackground(.hidden).background(theme.canvas)
        .navigationTitle("App Icon").navigationBarTitleDisplayMode(.inline)
        .onAppear { selected = .current }
    }

    private func change(to icon: PracticeAppIcon) {
        guard !changing, icon != selected else { return }
        guard UIApplication.shared.supportsAlternateIcons else {
            error = "App icon changes are unavailable on this device."
            return
        }
        changing = true
        error = nil
        model.navigationFeedback()
        Task { @MainActor in
            defer { changing = false }
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName)
                selected = .current
            } catch {
                self.error = "The Home Screen icon couldn't be changed. Try again."
            }
        }
    }
}

private struct VoicePickerView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.appTheme) private var theme
    var body: some View {
        List {
            Section {
                ForEach(NaturalVoice.allCases) { voice in
                    voiceRow(name: voice.title, detail: "English · Works offline", selected: model.naturalVoice == voice,
                             identifier: "naturalVoice-\(voice.id)", select: { model.selectNaturalVoice(voice) },
                             preview: { model.previewNaturalVoice(voice) })
                }
            } footer: {
                Text("Tap a speaker to hear the same question in that voice.")
            }
            if let error = model.speechError { Text(error).foregroundStyle(.secondary) }
            if model.isUITesting {
                Text("Natural voice playbacks: \(model.naturalPlaybackCount)")
                    .accessibilityIdentifier("naturalPlaybackCount")
            }
            Section("Apple voices") {
                appleVoiceRow(name: "Apple Automatic", detail: automaticDetail, identifier: "")
            }
            ForEach(InstalledVoice.Quality.allCases.reversed(), id: \.self) { quality in
                let options = model.voices.filter { $0.quality == quality }
                if !options.isEmpty {
                    Section(quality.title) {
                        ForEach(options) { voice in
                            let dialect = Locale.current.localizedString(forIdentifier: voice.language) ?? voice.language
                            appleVoiceRow(name: voice.name, detail: dialect, identifier: voice.id)
                        }
                    }
                }
            }
            Link("Apple’s guide to downloading voices", destination: URL(string: "https://support.apple.com/en-us/111798")!)
        }
        .scrollContentBackground(.hidden).background(theme.canvas)
        .navigationTitle("Voice").navigationBarTitleDisplayMode(.inline)
        .onAppear { model.refreshVoices(); model.navigationFeedback() }
        .onDisappear { model.stopVoicePreview() }
    }
    private var automaticDetail: String {
        if let voice = model.automaticVoice { return "\(voice.name) · \(voice.quality.title)" }
        return "Standard English voice"
    }
    private func appleVoiceRow(name: String, detail: String, identifier: String) -> some View {
        let selected = model.naturalVoice == nil && (model.selectedVoice?.id ?? "") == identifier
        return voiceRow(name: name, detail: detail, selected: selected, identifier: "appleVoice-\(identifier)",
                        select: { model.selectAppleVoice(identifier) }, preview: { model.testVoice(identifier: identifier) })
    }
    private func voiceRow(name: String, detail: String, selected: Bool, identifier: String,
                          select: @escaping () -> Void, preview: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Button(action: select) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).foregroundStyle(.primary)
                        Text(detail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if selected { Image(systemName: "checkmark").foregroundStyle(theme.accent) }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityIdentifier(identifier)
                .accessibilityValue(selected ? "Selected" : "")
            Button(action: preview) {
                Image(systemName: "speaker.wave.2").frame(width: 44, height: 44)
            }.buttonStyle(.borderless).accessibilityLabel("Preview \(name)")
        }
    }
}

private struct AudioRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = false
        view.activeTintColor = .systemTeal
        view.tintColor = .secondaryLabel
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
