import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingSettings = false
    var body: some View {
        NavigationStack {
            Group {
                if model.session == nil { SetupView(showingSettings: $showingSettings) }
                else if model.phase == .finished { ResultsView() }
                else { GameView(showingSettings: $showingSettings) }
            }
            .sheet(isPresented: $showingSettings) {
                NavigationStack { SettingsView() }.environmentObject(model)
            }
            .onChange(of: model.preferences.automaticSpeech) { _, _ in model.automaticSpeechChanged() }
            .onChange(of: scenePhase) { _, next in if next != .active { model.pause() } }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if model.isUITesting {
                    Text("Speech requests: \(model.speechRequestCount)")
                        .font(.caption2).foregroundStyle(.secondary)
                        .accessibilityIdentifier("speechRequestCount")
                }
            }
        }
    }
}

struct SetupView: View {
    @EnvironmentObject private var model: PracticeModel
    @Binding var showingSettings: Bool
    var body: some View {
        Form {
            Section {
                HStack {
                    Label("Duration", systemImage: "timer")
                    Spacer()
                    TextField("Seconds", value: $model.preferences.durationSeconds, format: .number)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 82)
                        .accessibilityLabel("Duration in seconds").accessibilityIdentifier("durationField")
                    Text("sec").foregroundStyle(.secondary)
                }
                HStack {
                    ForEach([30, 60, 120, 300], id: \.self) { seconds in
                        Button(seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m") {
                            model.preferences.durationSeconds = seconds
                        }
                        .buttonStyle(.bordered)
                        .tint(model.preferences.durationSeconds == seconds ? .accentColor : .secondary)
                        .frame(maxWidth: .infinity)
                    }
                }
            } header: { Text("Practice") } footer: { Text("The timer pauses if you leave the app.") }
            Section("Operations & ranges") {
                ForEach($model.preferences.rules) { $rule in
                    NavigationLink { RuleEditor(rule: $rule) } label: {
                        HStack(spacing: 14) {
                            Text(rule.operation.symbol).font(.title2.monospaced()).frame(width: 26)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(rule.operation.title)
                                Text(rule.enabled ? rule.summary : "Off").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                }
            }
            Section {
                Toggle(isOn: $model.preferences.automaticSpeech) {
                    Label("Automatic speech", systemImage: "speaker.wave.2")
                }.accessibilityIdentifier("automaticSpeechToggle")
                Button { showingSettings = true } label: {
                    HStack { Text("Voice & appearance"); Spacer(); Text(model.selectedVoiceName).foregroundStyle(.secondary) }
                }.accessibilityIdentifier("settingsButton")
            }
            if !model.preferences.validationMessages.isEmpty {
                Section {
                    ForEach(model.preferences.validationMessages, id: \.self) { message in
                        Text(message).foregroundStyle(.red).font(.callout)
                    }
                }
            }
            if let error = model.configurationError {
                Section { Text(error).foregroundStyle(.red) }
            }
            Section {
                Button(action: model.start) {
                    Text("Start practice").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.preferences.validationMessages.isEmpty)
                .accessibilityIdentifier("startButton")
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            } footer: { Text("Every new question can be spoken automatically. Works offline.").multilineTextAlignment(.center).frame(maxWidth: .infinity) }
        }
        .navigationTitle("Zetamac Voice")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingSettings = true } label: { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel("Settings")
            }
        }
    }
}

struct GameView: View {
    @EnvironmentObject private var model: PracticeModel
    @Binding var showingSettings: Bool
    @FocusState private var answerFocused: Bool
    var body: some View {
        ZStack {
            VStack(spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SCORE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(String(model.score)).font(.title2.monospacedDigit().weight(.semibold))
                            .accessibilityIdentifier("scoreValue")
                    }
                    Spacer()
                    Text(model.countdown).font(.title2.monospacedDigit().weight(.medium))
                        .foregroundStyle(model.remainingSeconds <= 10 ? .red : .primary)
                        .accessibilityLabel("Time remaining \(model.countdown)")
                        .accessibilityIdentifier("countdown")
                }
                Spacer(minLength: 4)
                Text(model.session?.question?.displayText ?? "")
                    .font(.system(size: 66, weight: .medium, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.30).frame(maxWidth: .infinity)
                    .accessibilityLabel(model.session?.question?.spokenText ?? "")
                    .accessibilityIdentifier("question")
                TextField("Answer", text: Binding(get: { model.answer }, set: model.updateAnswer))
                    .keyboardType(.numberPad).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .font(.system(size: 48, weight: .regular, design: .rounded).monospacedDigit())
                    .multilineTextAlignment(.center).focused($answerFocused)
                    .accessibilityLabel("Answer").accessibilityIdentifier("answerField")
                    .disabled(model.phase != .running)
                    .padding(.vertical, 8)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.accentColor.opacity(0.45)).frame(width: 112, height: 2) }
                Spacer(minLength: 4)
                if let error = model.speechError { Text(error).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                HStack(spacing: 14) {
                    Button {
                        model.repeatQuestion(); answerFocused = true
                    } label: { Label("Repeat", systemImage: "speaker.wave.2") }
                    .buttonStyle(.bordered).accessibilityIdentifier("repeatButton")
                    Button {
                        model.preferences.automaticSpeech.toggle(); answerFocused = true
                    } label: {
                        Label(model.preferences.automaticSpeech ? "Speech on" : "Speech off",
                              systemImage: model.preferences.automaticSpeech ? "speaker.wave.2.fill" : "speaker.slash")
                    }
                    .buttonStyle(.bordered).accessibilityIdentifier("autoSpeechButton")
                }.font(.callout)
                Text("Correct answers advance automatically.").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24).padding(.bottom, 16)
            .accessibilityHidden(model.phase == .paused)
            if model.phase == .paused {
                VStack(spacing: 22) {
                    Image(systemName: "pause.circle").font(.system(size: 45)).foregroundStyle(.secondary)
                    Text("Paused").font(.largeTitle.weight(.semibold))
                    Text(model.countdown).font(.title.monospacedDigit()).accessibilityIdentifier("pausedCountdown")
                    Button("Resume", action: model.resume).buttonStyle(.borderedProminent).controlSize(.large)
                        .accessibilityIdentifier("resumeButton")
                    Button("Voice & appearance") { showingSettings = true }
                    Button("End session", role: .destructive, action: model.end)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(.regularMaterial)
            }
        }
        .navigationTitle("Practice").navigationBarTitleDisplayMode(.inline).navigationBarBackButtonHidden()
        .toolbar {
            if model.phase == .running {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.pause() } label: { Image(systemName: "pause") }
                        .accessibilityLabel("Pause").accessibilityIdentifier("pauseButton")
                }
            }
        }
        .onAppear { DispatchQueue.main.async { answerFocused = model.phase == .running } }
        .onChange(of: model.phase) { _, phase in answerFocused = phase == .running }
    }
}

struct ResultsView: View {
    @EnvironmentObject private var model: PracticeModel
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Session complete").font(.title2.weight(.medium)).foregroundStyle(.secondary)
                .accessibilityIdentifier("sessionComplete")
            Text(String(model.score)).font(.system(size: 96, weight: .semibold, design: .rounded).monospacedDigit())
                .accessibilityIdentifier("finalScore")
            Text(model.score == 1 ? "correct answer" : "correct answers").foregroundStyle(.secondary)
            Spacer()
            Button("Practice again", action: model.start).buttonStyle(.borderedProminent).controlSize(.large)
                .accessibilityIdentifier("practiceAgainButton")
            Button("Back to setup", action: model.returnToSetup).padding(.bottom, 25)
        }.frame(maxWidth: .infinity).padding(24).navigationBarBackButtonHidden()
    }
}
