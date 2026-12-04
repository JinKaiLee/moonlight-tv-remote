import AVKit
import SwiftUI

struct RuleEditor: View {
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
    var body: some View {
        Form {
            Section {
                Toggle("Automatic speech", isOn: $model.preferences.automaticSpeech)
                    .accessibilityIdentifier("settingsAutoSpeech")
                NavigationLink { VoicePickerView() } label: {
                    HStack { Text("Voice"); Spacer(); Text(model.selectedVoiceName).foregroundStyle(.secondary) }
                }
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
                HStack {
                    Label("Audio output", systemImage: "headphones")
                    Spacer()
                    AudioRoutePicker().frame(width: 40, height: 32)
                }
            } footer: { Text("Speech follows your selected iPhone audio output, including AirPods and Bluetooth headphones.") }
            Section("Appearance") {
                Picker("Appearance", selection: $model.preferences.appearance) {
                    ForEach(AppAppearance.allCases) { option in Text(option.title).tag(option) }
                }.pickerStyle(.segmented).accessibilityIdentifier("appearancePicker")
            }
            if let error = model.speechError { Section { Text(error).font(.callout).foregroundStyle(.secondary) } }
        }
        .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("settingsDone") } }
    }
}

private struct VoicePickerView: View {
    @EnvironmentObject private var model: PracticeModel
    var body: some View {
        List {
            Button { model.preferences.voiceIdentifier = "" } label: {
                voiceRow(name: "System default", selected: model.preferences.voiceIdentifier.isEmpty)
            }
            ForEach(model.voices) { voice in
                Button { model.preferences.voiceIdentifier = voice.id } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        voiceRow(name: voice.name, selected: model.preferences.voiceIdentifier == voice.id)
                        Text(voice.language).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Voice").navigationBarTitleDisplayMode(.inline)
    }
    private func voiceRow(name: String, selected: Bool) -> some View {
        HStack { Text(name).foregroundStyle(.primary); Spacer(); if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) } }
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
