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
                Picker("Streaks", selection: $model.streakMode) {
                    Text("Off").tag(StreakMode.off)
                    Text("Practice").tag(StreakMode.practice)
                    Text("Adaptive").tag(StreakMode.adaptive)
                    Text("Both").tag(StreakMode.both)
                }.pickerStyle(.segmented).accessibilityIdentifier("streakModePicker")
            } header: { Text("Streaks") }
              footer: { Text("Choose which rounds show and count toward your first-try streak. Off pauses tracking and keeps your saved streaks.") }
            Section {
                Picker("Answer keypad", selection: $model.inputPreferences.style) {
                    ForEach(AnswerKeypadStyle.allCases) { style in Text(style.title).tag(style) }
                }.pickerStyle(.segmented).accessibilityIdentifier("keypadStylePicker")
                NavigationLink {
                    KeypadLayoutEditor(initialStyle: model.inputPreferences.style)
                } label: {
                    Label("Customize keypad", systemImage: "rectangle.and.pencil.and.ellipsis")
                }.accessibilityIdentifier("customizeKeypad")
                if model.inputPreferences.style == .raised && model.inputPreferences[.raised].bottomGap == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Keypad height")
                        Slider(value: $model.inputPreferences.elevation, in: 0...1, step: 0.05)
                            .accessibilityLabel("Keypad height").accessibilityIdentifier("keypadHeightSlider")
                        HStack { Text("Lower"); Spacer(); Text("Higher") }.font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Keypad & comfort") }
              footer: { Text("Resize Raised circles and iOS-style independently. System uses Apple’s fixed-size keypad.") }
            Section {
                Toggle("Automatic speech", isOn: $model.preferences.automaticSpeech)
                    .accessibilityIdentifier("settingsAutoSpeech")
                NavigationLink { VoicePickerView() } label: {
                    LabeledContent("Voice", value: model.selectedVoiceName)
                }.accessibilityIdentifier("voiceSettingsLink")
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Speaking speed")
                        if model.naturalVoice != nil && model.openAIVoice == nil {
                            Spacer()
                            Text("\(model.preferences.clipPlaybackRate, format: .number.precision(.fractionLength(2)))×")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("clipSpeedValue")
                        }
                    }
                    Slider(value: $model.preferences.speechRate, in: 0.20...0.65, step: 0.01) { editing in
                        if !editing, model.naturalVoice != nil, model.openAIVoice == nil {
                            model.testVoice()
                        }
                    }
                        .accessibilityLabel("Speaking speed")
                        .accessibilityIdentifier("speechRateSlider")
                    HStack { Text("Slow"); Spacer(); Text("Fast") }.font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Speech volume"); Spacer(); Text(model.preferences.speechVolume, format: .percent.precision(.fractionLength(0))).foregroundStyle(.secondary) }
                    Slider(value: $model.preferences.speechVolume, in: 0...1, step: 0.05)
                        .accessibilityLabel("Speech volume")
                }
                Button { model.testVoice() } label: { Label("Try voice", systemImage: "speaker.wave.2") }
                if model.isUITesting {
                    Text(String(format: "%.2f", model.naturalPlaybackRate))
                        .accessibilityIdentifier("naturalPlaybackRate")
                }
            } header: { Text("Speech") } footer: {
                Text(model.openAIVoice == nil
                     ? "Only the arithmetic question is read. This voice works offline."
                     : "Only the arithmetic question is read. OpenAI voices use the speech server. An Apple voice takes over when the server is unavailable.")
            }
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
                NavigationLink {
                    AnswerSoundsView()
                } label: {
                    Label("Answer sounds", systemImage: "checkmark.bubble")
                }.accessibilityIdentifier("answerSoundSettingsLink")
                Toggle("Haptic feedback", isOn: $model.feedbackPreferences.haptics)
                Button("Preview celebration", action: model.previewCelebration)
            } header: { Text("Feel & sound") }
              footer: { Text("A soft chime celebrates passing your previous best. Navigation taps stay subtle. Effects have their own volume; speech keeps its separate controls.") }
            Section("Appearance") {
                NavigationLink { ThemeSettingsView() } label: {
                    LabeledContent("Themes", value: model.themePreferences.preset.title)
                }.accessibilityIdentifier("themeSettingsLink")
                NavigationLink { QuestionFlowSettingsView() } label: {
                    LabeledContent("Question flow", value: model.questionFlow.direction.title)
                }.accessibilityIdentifier("questionFlowSettingsLink")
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

private struct AnswerSoundsView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel

    var body: some View {
        Form {
            if !model.feedbackPreferences.sounds {
                Section {
                    Toggle("Sound effects", isOn: $model.feedbackPreferences.sounds)
                } footer: { Text("Turn on sound effects to hear these during practice.") }
            }
            AnswerSoundSection(title: "Correct answer", sound: $model.feedbackPreferences.answers.correctSound,
                               volume: $model.feedbackPreferences.answers.correctVolume) { model.previewAnswerSound(correct: true) }
            AnswerSoundSection(title: "Wrong answer", sound: $model.feedbackPreferences.answers.wrongSound,
                               volume: $model.feedbackPreferences.answers.wrongVolume) { model.previewAnswerSound(correct: false) }
        }.scrollContentBackground(.hidden).background(theme.canvas)
            .navigationTitle("Answer sounds").navigationBarTitleDisplayMode(.inline)
    }
}

private struct AnswerSoundSection: View {
    let title: String
    @Binding var sound: AnswerSound
    @Binding var volume: Double
    let preview: () -> Void

    var body: some View {
        Section(title) {
            Picker("Sound", selection: $sound) {
                ForEach(AnswerSound.allCases) { option in Text(option.rawValue).tag(option) }
            }.accessibilityIdentifier("\(title) sound")
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Volume")
                    Spacer()
                    Text(volume, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $volume, in: 0...1, step: 0.01)
                    .accessibilityLabel("\(title) volume")
                    .accessibilityIdentifier("\(title) volume")
            }.disabled(sound == .off)
            Button(action: preview) { Label("Preview", systemImage: "speaker.wave.2") }
                .disabled(sound == .off || volume == 0)
                .accessibilityLabel("Preview \(title.lowercased()) sound")
        }
    }
}

private struct KeypadLayoutEditor: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    @State private var style: AnswerKeypadStyle
    @State private var fullSize = CGSize.zero

    init(initialStyle: AnswerKeypadStyle) {
        _style = State(initialValue: initialStyle == .raised ? .raised : .rectangular)
    }

    var body: some View {
        GeometryReader { geometry in
            let stored = model.inputPreferences[style]
            let spaceAbove = max(180, 124 + Double(model.questionFlow.height(compact: true)))
            let height = fullSize.width == geometry.size.width ? max(fullSize.height, geometry.size.height) : geometry.size.height
            let placement = KeypadPlacement(width: geometry.size.width, height: height,
                                            elevation: model.inputPreferences.elevation, spaceAbove: spaceAbove,
                                            style: style, dimensions: stored)
            VStack(spacing: 0) {
                Picker("Preview keypad", selection: $style) {
                    Text("Raised circles").tag(AnswerKeypadStyle.raised)
                    Text("iOS-style").tag(AnswerKeypadStyle.rectangular)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("keypadEditorStyle")
                .padding(.horizontal, 20)
                KeypadLivePreview(placement: placement, style: style)
                    .padding(.horizontal, 20)
                Form {
                    Section {
                        dimension(style == .raised ? "Key diameter" : "Key width", \.keyWidth,
                                  actual: placement.diameter, range: 36...160, id: "keyWidth")
                        if style == .rectangular {
                            dimension("Key height", \.keyHeight, actual: placement.keyHeight, range: 36...100, id: "keyHeight")
                        }
                        dimension("Column gap", \.columnGap, actual: placement.columnGap, range: 0...50, id: "columnGap")
                        dimension("Row gap", \.rowGap, actual: placement.rowGap, range: 0...50, id: "rowGap")
                        dimension("Space below keypad", \.bottomGap, actual: placement.bottomGap, range: 64...340, id: "bottomGap")
                    } footer: {
                        Text("Enter a value in points or move a slider. The preview shows the size that fits on your screen. Each layout saves separately.")
                    }
                    Section {
                        Button("Use this keypad") { model.inputPreferences.style = style }
                            .disabled(model.inputPreferences.style == style)
                            .accessibilityIdentifier("useCustomKeypad")
                        Button("Reset this layout") { model.inputPreferences[style] = KeypadDimensions() }
                    }
                }.id(style)
                    .scrollDismissesKeyboard(.interactively)
                    .scrollContentBackground(.hidden)
            }
            .onChange(of: geometry.size, initial: true) { _, size in
                if fullSize.width != size.width || fullSize.height < size.height { fullSize = size }
            }
        }
        .background(theme.canvas)
        .navigationTitle("Keypad layout")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func dimension(_ title: String, _ key: WritableKeyPath<KeypadDimensions, Int?>,
                           actual: Double, range: ClosedRange<Int>, id: String) -> some View {
        let saved = model.inputPreferences[style][keyPath: key]
        let fallback = min(range.upperBound, max(range.lowerBound, Int(actual.rounded())))
        return KeypadDimensionRow(title: title, range: range, id: id, value: Binding(
            get: { model.inputPreferences[style][keyPath: key] ?? fallback },
            set: { model.inputPreferences[style][keyPath: key] = $0 }
        ), actual: actual, isCustom: saved != nil)
    }
}

private struct KeypadLivePreview: View {
    @Environment(\.appTheme) private var theme
    let placement: KeypadPlacement
    let style: AnswerKeypadStyle
    @State private var sample = ""

    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text("Live preview").fontWeight(.semibold)
                Spacer()
                Text("\(placement.width, format: .number.precision(.fractionLength(0...1))) × \(placement.height, format: .number.precision(.fractionLength(0...1))) pt")
                    .foregroundStyle(.secondary).monospacedDigit()
                    .accessibilityIdentifier("keypadPreviewDimensions")
            }.font(.caption)
            GeometryReader { geometry in
                let scale = min(0.57, geometry.size.width / max(1, placement.width),
                                geometry.size.height / max(1, placement.height + placement.bottomGap))
                AnswerKeypad(placement: placement, style: style, onDigit: { digit in
                    if sample.count < 8 { sample.append(String(digit)) }
                }, onDelete: {
                    if !sample.isEmpty { sample.removeLast() }
                }, onClear: { sample = "" })
                .scaleEffect(scale)
                .position(x: geometry.size.width / 2,
                          y: geometry.size.height - (placement.bottomGap + placement.height / 2) * scale)
            }.frame(height: 164).clipped()
            Text(sample.isEmpty ? "Tap the preview to try the keys" : sample)
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1).accessibilityIdentifier("keypadSample")
        }
        .padding(10)
        .background(theme.card.opacity(0.65), in: RoundedRectangle(cornerRadius: 16))
        .padding(.vertical, 7)
    }
}

private struct KeypadDimensionRow: View {
    let title: String
    let range: ClosedRange<Int>
    let id: String
    @Binding var value: Int
    let actual: Double
    let isCustom: Bool
    @FocusState private var typing: Bool
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                Spacer()
                TextField(title, text: $draft, prompt: Text(String(value)))
                    .keyboardType(.numbersAndPunctuation).submitLabel(.done).focused($typing)
                    .multilineTextAlignment(.trailing).monospacedDigit().frame(width: 62)
                    .accessibilityIdentifier("keypadValue-\(id)")
                    .onChange(of: typing) { _, isTyping in
                        if isTyping { draft = "" }
                        else { commit(); draft = "" }
                    }
                    .onChange(of: draft) { _, input in
                        if typing, let number = Int(input), range.contains(number) { value = number }
                    }
                    .onSubmit { typing = false }
                Text("pt").foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { Double(value) }, set: {
                typing = false
                draft = ""
                value = Int($0.rounded())
            }), in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
            .accessibilityLabel(title)
            .accessibilityIdentifier("keypadSlider-\(id)")
            if isCustom && abs(Double(value) - actual) > 0.5 {
                Text("Fits at \(actual, format: .number.precision(.fractionLength(0...1))) pt")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func commit() {
        if let number = Int(draft) {
            value = min(range.upperBound, max(range.lowerBound, number))
        }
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
    @State private var showOpenAIConnection = false
    var body: some View {
        List {
            Section {
                ForEach(NaturalVoice.allCases) { voice in
                    voiceRow(name: voice.title, detail: voice == .marinCalm ? "AI-generated · Works offline" : "English · Works offline",
                             selected: model.openAIVoice == nil && model.naturalVoice == voice,
                             identifier: "naturalVoice-\(voice.id)", select: { model.selectNaturalVoice(voice) },
                             preview: { model.previewNaturalVoice(voice) })
                }
            } footer: {
                Text("Tap a speaker to preview. Marin · Calm uses recorded numbers from 2 to 200 and switches to Natural 1 for questions outside its recordings.")
            }
            if let catalog = OpenAICatalog.bundled {
                Section {
                    Picker("OpenAI voice", selection: Binding(
                        get: { model.openAIVoice ?? "" },
                        set: { voice in
                            if voice.isEmpty {
                                model.clearOpenAIVoice()
                            } else {
                                model.selectOpenAIVoice(voice)
                                showOpenAIConnection = OpenAISpeechConnection.load() == nil
                            }
                        }
                    )) {
                        Text("Off").tag("")
                        ForEach(catalog.voices, id: \.self) { voice in Text(voice.capitalized).tag(voice) }
                    }.pickerStyle(.menu).accessibilityIdentifier("practiceOpenAIVoice")
                    if let voice = model.openAIVoice {
                        Picker("Vibe", selection: $model.openAIPracticeVibe) {
                            Text("Default").tag("")
                            ForEach(catalog.vibes) { vibe in Text(vibe.name).tag(vibe.id) }
                        }.pickerStyle(.menu)
                        Button { model.previewOpenAIVoice(voice) } label: {
                            Label("Preview \(voice.capitalized)", systemImage: "speaker.wave.2")
                        }
                    }
                } header: {
                    Text("OpenAI voices")
                } footer: {
                    Text("AI-generated voices read your practice questions. When selected, each question is sent to OpenAI through your speech server.")
                }
                if model.openAIVoice != nil {
                    OpenAISpeechServerSection(expanded: $showOpenAIConnection)
                }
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
        let selected = model.openAIVoice == nil && model.naturalVoice == nil && (model.selectedVoice?.id ?? "") == identifier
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
