import AVFoundation
import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingSettings = false
    @State private var homeTab = 0
    var body: some View {
        Group {
            if model.session == nil { HomeTabsView(showingSettings: $showingSettings, selection: $homeTab) }
            else {
                NavigationStack {
                    if model.phase == .finished { ResultsView() }
                    else { GameView(showingSettings: $showingSettings) }
                }.id(model.session?.id)
            }
        }
            .sheet(isPresented: $showingSettings) {
                NavigationStack { SettingsView() }
                    .environmentObject(model)
                    .preferredColorScheme(model.preferences.appearance == .system ? nil :
                        (model.preferences.appearance == .dark ? .dark : .light))
            }
            .onChange(of: model.preferences.automaticSpeech) { _, _ in model.automaticSpeechChanged() }
            .onChange(of: scenePhase) { _, next in
                if next == .active { model.refreshVoices() }
                else { model.pause() }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVSpeechSynthesizer.availableVoicesDidChangeNotification)
                .receive(on: RunLoop.main)) { _ in model.refreshVoices() }
            .overlay(alignment: .bottomLeading) {
                if model.isUITesting {
                    VStack(spacing: 0) {
                    Text("Speech requests: \(model.speechRequestCount)")
                        .font(.caption2).foregroundStyle(.secondary)
                        .accessibilityIdentifier("speechRequestCount")
                    Text("Record celebrations: \(model.recordCelebrationCount)")
                        .font(.caption2).accessibilityIdentifier("recordCelebrationCount")
                    if OpenAISpeechConnection.usesFixture {
                        Text("OpenAI playbacks: \(model.openAIPlaybackCount)")
                            .font(.caption2).accessibilityIdentifier("openAIPlaybackCount")
                    }
                    }.opacity(0.01).allowsHitTesting(false)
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
                PracticeDurationControl(seconds: $model.preferences.durationSeconds)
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
        .navigationTitle("Practice setup")
        .onAppear { model.navigationFeedback() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingSettings = true } label: { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel("Settings")
            }
        }
    }
}

func practiceTimerText(_ seconds: Int) -> String {
    let seconds = max(0, seconds)
    if seconds >= 3600 {
        return String(format: "%d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
    }
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

struct PracticeDurationControl: View {
    @Binding var seconds: Int
    @State private var editing = false

    var body: some View {
        Button {
            editing = true
        } label: {
            HStack {
                Label("Round duration", systemImage: "timer")
                Spacer()
                Text(practiceTimerText(seconds)).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityIdentifier("roundDurationButton")
            .sheet(isPresented: $editing) { DurationEditor(seconds: $seconds) }
    }
}

private struct DurationEditor: View {
    private enum Control: String, CaseIterable, Identifiable {
        case dial = "Dial", scrubber = "Scrubber", exact = "Exact"
        var id: Self { self }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @AppStorage("zetamac.duration.control") private var control = Control.dial
    @Binding var seconds: Int
    @State private var draft: Int
    @State private var exact: String
    @State private var scrubberLimit: Int
    @FocusState private var editingExact: Bool

    init(seconds: Binding<Int>) {
        _seconds = seconds
        let initial = max(1, seconds.wrappedValue)
        _draft = State(initialValue: initial)
        _exact = State(initialValue: String(initial))
        _scrubberLimit = State(initialValue: Self.timelineLimits.first(where: { initial <= $0 }) ?? 86_400)
    }

    private static let timelineLimits = [120, 600, 3600, 86_400]
    private var exactDuration: Int? {
        guard let value = Int(exact), (1...PracticePreferences.maximumDurationSeconds).contains(value) else { return nil }
        return value
    }
    private var displayedDuration: Int? { control == .exact ? exactDuration : draft }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    Picker("Duration control", selection: $control) {
                        ForEach(Control.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                        .accessibilityIdentifier("durationControlStyle")
                    if control != .dial {
                        Text(displayedDuration.map(practiceTimerText) ?? "—")
                            .font(.system(size: 47, weight: .semibold, design: .rounded)).monospacedDigit()
                            .minimumScaleFactor(0.5).lineLimit(1)
                    }
                    switch control {
                    case .dial:
                        DurationDial(seconds: $draft)
                        Text("Turn clockwise to add time, counterclockwise to subtract.")
                            .font(.footnote).foregroundStyle(.secondary)
                    case .scrubber:
                        scrubber
                    case .exact:
                        TextField("Seconds", text: $exact).keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder).focused($editingExact)
                            .accessibilityLabel("Duration in seconds").accessibilityIdentifier("durationField")
                        Text("Enter the exact number of seconds. For example, 75 is 1 minute 15 seconds.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    HStack {
                        ForEach([30, 60, 120, 300], id: \.self) { preset in
                            Button(preset < 60 ? "\(preset)s" : "\(preset / 60)m") {
                                draft = preset
                                exact = String(preset)
                                editingExact = false
                            }
                            .buttonStyle(.bordered)
                            .tint(displayedDuration == preset ? theme.accent : .secondary)
                            .frame(maxWidth: .infinity)
                        }
                    }
                }.padding(24).practiceCard().padding(18)
            }
            .background(theme.canvas)
            .navigationTitle("Round duration").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let displayedDuration else { return }
                        seconds = displayedDuration
                        dismiss()
                    }.disabled(displayedDuration == nil).accessibilityIdentifier("saveRoundDuration")
                }
            }
            .onChange(of: control) { old, new in
                if old == .exact, let exactDuration { draft = exactDuration }
                if new == .exact { exact = String(draft) }
                if new == .scrubber {
                    scrubberLimit = Self.timelineLimits.first { draft <= $0 } ?? 86_400
                }
            }
        }
    }

    private var scrubber: some View {
        VStack(spacing: 14) {
            Slider(value: Binding(get: { Double(min(scrubberLimit, draft)) }, set: { draft = Int($0) }),
                   in: 1...Double(scrubberLimit), step: 1)
                .tint(theme.accent).accessibilityLabel("Round duration")
                .accessibilityValue(practiceTimerText(draft))
            HStack {
                Text("0:01")
                Spacer()
                Text(practiceTimerText(scrubberLimit))
            }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Picker("Timeline range", selection: $scrubberLimit) {
                Text("2 min").tag(120)
                Text("10 min").tag(600)
                Text("1 hour").tag(3600)
                Text("24 hours").tag(86_400)
            }.pickerStyle(.segmented)
            if draft > scrubberLimit {
                Text("Your time exceeds this timeline. Drag to choose a shorter round.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct DurationDial: View {
    @Environment(\.appTheme) private var theme
    @Binding var seconds: Int
    @State private var lastAngle: Double?
    @State private var fraction = 0.0

    var body: some View {
        GeometryReader { geometry in
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let radius = min(center.x, center.y)
            let marker = Angle.degrees(Double(seconds % 60) * 6)
            ZStack {
                Circle().fill(theme.accent.opacity(0.08)).padding(15)
                Circle().strokeBorder(theme.accent.opacity(0.22), lineWidth: 1)
                ForEach(0..<60) { tick in
                    let emphasized = tick.isMultiple(of: 5)
                    Capsule().fill(emphasized ? theme.accent : Color.secondary.opacity(0.45))
                        .frame(width: emphasized ? 2 : 1, height: emphasized ? 10 : 4)
                        .offset(y: -(radius - 11))
                        .rotationEffect(.degrees(Double(tick) * 6))
                }
                Circle().fill(theme.accent).frame(width: 10, height: 10)
                    .offset(y: -(radius - 23)).rotationEffect(marker)
                VStack(spacing: 4) {
                    Text(practiceTimerText(seconds))
                        .font(.system(size: 37, weight: .semibold, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.45)
                    Text("1 turn = 1 min").font(.caption).foregroundStyle(.secondary)
                }.frame(width: radius * 1.4)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    let x = Double(value.location.x - center.x), y = Double(value.location.y - center.y)
                    guard hypot(x, y) > Double(radius) * 0.5 else {
                        lastAngle = nil
                        return
                    }
                    let angle = atan2(y, x)
                    defer { lastAngle = angle }
                    guard let lastAngle else { return }
                    let delta = angle - lastAngle
                    fraction += atan2(sin(delta), cos(delta)) * 30 / .pi
                    let step = Int(fraction)
                    fraction -= Double(step)
                    adjust(by: step)
                }.onEnded { _ in
                    lastAngle = nil
                    fraction = 0
                })
        }.frame(width: 214, height: 214)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Round duration dial")
            .accessibilityValue(practiceTimerText(seconds))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: adjust(by: 1)
                case .decrement: adjust(by: -1)
                @unknown default: break
                }
            }
            .sensoryFeedback(.selection, trigger: seconds / 5)
    }

    private func adjust(by difference: Int) {
        guard difference != 0 else { return }
        seconds = min(PracticePreferences.maximumDurationSeconds, max(1, seconds + difference))
    }
}

struct GameView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    @Binding var showingSettings: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            if model.inputPreferences.style != .system { ComfortablePracticeView() }
            else {
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SCORE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(String(model.score)).font(.title2.monospacedDigit().weight(.semibold))
                            .contentTransition(.numericText())
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: model.score)
                            .accessibilityIdentifier("scoreValue")
                    }
                    Spacer()
                    if model.session?.tracksStreak == true {
                        AnswerStreakBadge(count: model.answerStreak.current)
                        Spacer()
                    }
                    Text(model.countdown).font(.title2.monospacedDigit().weight(.medium))
                        .foregroundStyle(model.remainingSeconds <= 10 ? .red : .primary)
                        .accessibilityLabel("Time remaining \(model.countdown)")
                        .accessibilityIdentifier("countdown")
                }
                ProgressView(value: Double(model.remainingSeconds), total: Double(model.session?.preferences.durationSeconds ?? 120))
                    .tint(theme.accent)
                Spacer(minLength: 0)
                if model.newRecord {
                    Label("New personal best", systemImage: "trophy.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.gold)
                        .accessibilityIdentifier("newRecordBadge")
                } else if let best = model.previousBest {
                    Text("PERSONAL BEST  \(best)").font(.caption.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                }
                VStack(spacing: 6) {
                if let session = model.session, let question = session.question {
                    QuestionFlowView(current: question, next: session.preparedQuestion, index: session.questionIndex,
                                     preferences: model.questionFlow)
                }
                NumericAnswerField(text: model.answer, active: model.phase == .running) { input in
                    model.updateAnswer(input)
                    return model.answer
                }
                    .frame(height: 52)
                    .padding(.vertical, 4)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.accentColor.opacity(0.45)).frame(width: 112, height: 2) }
                }.padding(.vertical, 8).padding(.horizontal, 14)
                    .background(model.questionFlow.direction == .classic ? theme.card : .clear,
                                in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                Spacer(minLength: 0)
                if let error = model.speechError { Text(error).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                HStack(spacing: 14) {
                    Button {
                        model.repeatQuestion()
                    } label: { Label("Repeat", systemImage: "speaker.wave.2") }
                    .buttonStyle(.bordered).accessibilityIdentifier("repeatButton")
                    Button {
                        model.preferences.automaticSpeech.toggle()
                    } label: {
                        Label(model.preferences.automaticSpeech ? "Speech on" : "Speech off",
                              systemImage: model.preferences.automaticSpeech ? "speaker.wave.2.fill" : "speaker.slash")
                    }
                    .buttonStyle(.bordered).accessibilityIdentifier("autoSpeechButton")
                }.font(.callout)
            }
            .padding(.horizontal, 24).padding(.bottom, 8)
            .accessibilityHidden(model.phase == .paused)
            }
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
        .navigationTitle(model.session?.adaptiveGoalSeconds == nil ? "Practice" : "Adaptive")
        .navigationBarTitleDisplayMode(.inline).navigationBarBackButtonHidden()
        .background(theme.canvas)
        .toolbar {
            if model.phase == .running {
                if model.session?.adaptiveGoalSeconds != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Skip", action: model.skipAdaptiveQuestion)
                            .accessibilityHint("Bring this question back later")
                            .accessibilityIdentifier("skipAdaptiveQuestion")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if model.session?.adaptiveGoalSeconds != nil, let current = model.session?.question {
                        let selected = model.focusFact(for: current) != nil
                        Button { model.toggleFocus(current) } label: {
                            Image(systemName: selected ? "bookmark.fill" : "bookmark")
                        }
                        .accessibilityLabel(selected ? "Remove question from focus" : "Save question for focus")
                        .accessibilityIdentifier("focusCurrentQuestion")
                    }
                    Button { model.pause() } label: { Image(systemName: "pause") }
                        .accessibilityLabel("Pause").accessibilityIdentifier("pauseButton")
                }
            }
        }
    }
}

struct AnswerStreakBadge: View {
    let count: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: count > 0 ? "flame.fill" : "flame")
                .foregroundStyle(count > 0 ? Color.orange : Color.secondary)
                .accessibilityHidden(true)
            Text(String(count)).monospacedDigit()
                .accessibilityLabel("Streak \(count)")
                .accessibilityIdentifier("answerStreakValue")
        }.font(.subheadline.weight(.semibold))
    }
}

// Keep one native input view alive across questions. Reconcile the answer inside
// the editing event so accepting a correct answer clears the field immediately.
struct NumericAnswerField: UIViewRepresentable {
    @Environment(\.appTheme) private var theme
    let text: String
    let active: Bool
    var systemKeyboard = true
    var fontSize: CGFloat = 48
    let onEdit: (String) -> String

    func makeCoordinator() -> Coordinator { Coordinator(onEdit: onEdit) }
    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.placeholder = "Answer"
        field.keyboardType = .numberPad
        if !systemKeyboard { field.inputView = UIView(frame: .zero) }
        field.inputAssistantItem.leadingBarButtonGroups = []
        field.inputAssistantItem.trailingBarButtonGroups = []
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.autocapitalizationType = .none
        field.textAlignment = .center
        field.tintColor = theme.accentUI
        field.font = .monospacedDigitSystemFont(ofSize: fontSize, weight: .regular)
        field.adjustsFontSizeToFitWidth = true
        field.minimumFontSize = 24
        field.accessibilityLabel = "Answer"
        field.accessibilityIdentifier = "answerField"
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }
    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.onEdit = onEdit
        field.tintColor = theme.accentUI
        context.coordinator.active = active
        if field.text != text { field.text = text }
        field.isEnabled = active
        if active && !field.isFirstResponder {
            let coordinator = context.coordinator
            DispatchQueue.main.async { [weak field] in
                guard coordinator.active, let field, field.window != nil else { return }
                field.becomeFirstResponder()
            }
        } else if !active && field.isFirstResponder { field.resignFirstResponder() }
    }
    static func dismantleUIView(_ field: UITextField, coordinator: Coordinator) {
        coordinator.active = false
        field.resignFirstResponder()
    }
    final class Coordinator: NSObject {
        var onEdit: (String) -> String
        var active = false
        init(onEdit: @escaping (String) -> String) { self.onEdit = onEdit }
        @objc func changed(_ field: UITextField) {
            let accepted = onEdit(field.text ?? "")
            if field.text != accepted { field.text = accepted }
        }
    }
}

struct ResultsView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    var body: some View {
        ScrollView {
        VStack(spacing: 22) {
            Image(systemName: model.newRecord ? "trophy.fill" : "checkmark.seal.fill")
                .font(.system(size: 45)).foregroundStyle(model.newRecord ? AppTheme.gold : theme.accent).padding(.top, 28)
            Text("Session complete").font(.title2.weight(.medium)).foregroundStyle(.secondary)
                .accessibilityIdentifier("sessionComplete")
            Text(String(model.score)).font(.system(size: 96, weight: .semibold, design: .rounded).monospacedDigit())
                .accessibilityIdentifier("finalScore")
            Text(model.score == 1 ? "correct answer" : "correct answers").foregroundStyle(.secondary)
            if model.newRecord {
                Text("A new personal best.").font(.system(.title2, design: .rounded).weight(.semibold)).foregroundStyle(AppTheme.gold)
            } else { Text("One more session in the bank.").font(.headline) }
            if let game = model.currentRecord {
                HStack {
                    Metric(value: String(format: "%.1f", game.answersPerMinute), title: "Answers / min")
                    Metric(value: String(format: "%.0fs", game.elapsedSeconds), title: "Active time")
                }.practiceCard()
                if model.streakMode.includes(adaptive: game.isAdaptive), let best = game.bestAnswerStreak {
                    HStack {
                        Metric(value: String(best), title: "Best this round")
                        Metric(value: String(model.answerStreak.current), title: "Current streak")
                        Metric(value: String(model.answerStreak.best), title: "Best streak")
                    }.practiceCard()
                }
                if let goal = game.adaptiveGoalSeconds {
                    let summary = SpeedSummary(questions: game.questions, unsolvedMisses: game.unsolvedMisses?.count ?? 0, goal: goal)
                    SpeedMetrics(summary: summary, goal: goal).practiceCard()
                }
                NavigationLink { GameDetailView(game: game) } label: {
                    Label("View saved session", systemImage: "clock.arrow.circlepath")
                }.accessibilityIdentifier("savedSessionButton")
            }
            if let error = model.storageError { Text(error).font(.caption).foregroundStyle(.red) }
        }.frame(maxWidth: .infinity).padding(24)
        }.background(theme.canvas).navigationBarBackButtonHidden()
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button("Practice again") {
                    if let game = model.currentRecord, game.isAdaptive { model.practiceAgain(game) }
                    else { model.start() }
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .accessibilityIdentifier("practiceAgainButton")
                Button("Back to setup", action: model.returnToSetup)
            }.frame(maxWidth: .infinity).padding(16).background(theme.canvas)
        }
    }
}
