import Charts
import SwiftUI

struct Metric: View {
    let value: String
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value).font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.55)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HomeTabsView: View {
    @EnvironmentObject private var model: PracticeModel
    @Binding var showingSettings: Bool
    @Binding var selection: Int
    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { DashboardView(showingSettings: $showingSettings) }
                .tabItem { Label("Practice", systemImage: "square.grid.2x2.fill") }.tag(0)
            NavigationStack { AdaptivePracticeView() }
                .tabItem { Label("Adaptive", systemImage: "scope") }.tag(3)
            NavigationStack { StatisticsView() }.tabItem { Label("Progress", systemImage: "chart.xyaxis.line") }.tag(1)
            NavigationStack { HistoryView() }.tabItem { Label("History", systemImage: "clock.arrow.circlepath") }.tag(2)
        }.onChange(of: selection) { _, _ in model.navigationFeedback() }
    }
}

private struct AdaptivePracticeView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    @AppStorage("zetamac.adaptive.operation") private var operation = MathOperation.addition
    @AppStorage("zetamac.adaptive.duration") private var duration = 30
    @AppStorage("zetamac.adaptive.goal") private var goal = 1.0
    @AppStorage("zetamac.adaptive.ranking") private var ranking = AdaptiveRanking.mixed
    @AppStorage("zetamac.adaptive.selected-only") private var selectedOnly = false

    var body: some View {
        let games = model.archive.recentGames(for: operation)
        let facts = GameArchive.rankedFacts(in: games, operation: operation, goal: goal, ranking: ranking)
        let rule = model.preferences.rules.first { $0.operation == operation }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Adaptive practice", systemImage: "scope")
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    Text("Review what slows you down or drill a list you pick.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Questions", selection: $selectedOnly) {
                        Text("Adaptive mix").tag(false)
                        Text("Selected only").tag(true)
                    }.pickerStyle(.segmented).accessibilityIdentifier("adaptiveScope")
                    if !selectedOnly {
                        OperationPicker(operation: $operation)
                        if let rule { Text("Number ranges \(rule.summary)").font(.caption).foregroundStyle(.secondary) }
                    }
                    NavigationLink {
                        FocusLibraryView(initialOperation: operation, goal: goal)
                    } label: {
                        Label("Focus list · \(model.focusFacts.count) selected", systemImage: "bookmark")
                    }.accessibilityIdentifier("focusLibrary")
                    if selectedOnly {
                        Text("Draws only from your focus list, across the operations you picked.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Picker("Duration", selection: $duration) {
                        Text("30 sec").tag(30); Text("1 min").tag(60); Text("2 min").tag(120)
                    }.pickerStyle(.segmented)
                    Picker("Goal per answer", selection: $goal) {
                        Text("1.00 seconds").tag(1.0)
                        Text("1.25 seconds").tag(1.25)
                        Text("1.50 seconds").tag(1.5)
                    }.accessibilityIdentifier("adaptiveGoal")
                    Button {
                        model.startAdaptive(operation: operation, duration: duration, goal: goal, ranking: ranking,
                                            only: selectedOnly ? model.focusFacts : nil)
                    } label: {
                        Label(selectedOnly ? "Start selected drill" : "Start adaptive practice", systemImage: "arrow.right")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }.buttonStyle(.borderedProminent)
                        .disabled(selectedOnly ? model.focusFacts.isEmpty : rule == nil || rule?.validationMessage != nil)
                        .accessibilityIdentifier("startAdaptiveButton")
                    if let error = (selectedOnly ? nil : rule?.validationMessage) ?? model.configurationError {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }.practiceCard()
                VStack(alignment: .leading, spacing: 12) {
                    Label("Questions to work on", systemImage: "target").font(.headline).foregroundStyle(theme.accent)
                    Picker("Rank by", selection: $ranking) {
                        ForEach(AdaptiveRanking.allCases) { Text($0.title).tag($0) }
                    }.accessibilityIdentifier("adaptiveRank")
                    if facts.isEmpty {
                        Text("Missed questions and answers above your goal will appear here.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(facts.prefix(6)) { FocusFactRow(question: $0.question, performance: $0) }
                    if !facts.isEmpty {
                        Button("Drill the top \(min(10, facts.count)) only") {
                            let selection = facts.prefix(10).map {
                                FocusFact(question: $0.question, frequency: model.focusFrequency(for: $0.question) ?? .regular)
                            }
                            model.startAdaptive(operation: operation, duration: duration, goal: goal, ranking: ranking, only: selection)
                        }.buttonStyle(.bordered)
                    }
                    Text("From your last 12 sessions with \(operation.title.lowercased()). Stuck ranks questions you left unsolved first.")
                        .font(.caption).foregroundStyle(.secondary)
                }.practiceCard()
            }.padding(22)
        }.background(theme.canvas).navigationTitle("Adaptive").navigationBarTitleDisplayMode(.inline)
    }
}

private struct FocusLibraryView: View {
    @EnvironmentObject private var model: PracticeModel
    @AppStorage("zetamac.adaptive.ranking") private var ranking = AdaptiveRanking.mixed
    @State private var operation: MathOperation
    @State private var query = ""
    @State private var adding = false
    let goal: Double

    init(initialOperation: MathOperation, goal: Double) {
        _operation = State(initialValue: initialOperation)
        self.goal = goal
    }

    var body: some View {
        let games = model.archive.recentGames(for: operation)
        let ranked = GameArchive.rankedFacts(in: games, operation: operation, goal: goal, ranking: ranking, includeAll: true)
        let marked = Set(model.focusFacts.map(\.question))
        List {
            Section {
                if model.focusFacts.isEmpty {
                    Text("Bookmark a question below, or add one by hand.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.focusFacts.filter { matches($0.question) }) { fact in
                    FocusFactRow(question: fact.question, performance: ranked.first { $0.question == fact.question })
                }
            } header: { Text("Selected · \(model.focusFacts.count)") }
              footer: { Text("In Selected only, Least, Normal, More, and Most get about 1, 2, 3, and 5 turns per cycle. Tap a bookmark again to remove the question.") }
            Section {
                OperationPicker(operation: $operation)
                Picker("Rank by", selection: $ranking) {
                    ForEach(AdaptiveRanking.allCases) { Text($0.title).tag($0) }
                }
                ForEach(ranked.filter { !marked.contains($0.question) && matches($0.question) }) { fact in
                    FocusFactRow(question: fact.question, performance: fact)
                }
                if ranked.isEmpty {
                    Text("No recent \(operation.title.lowercased()) questions yet.").foregroundStyle(.secondary)
                }
            } header: { Text("Recent questions") }
        }
        .searchable(text: $query, prompt: "Find a question")
        .navigationTitle("Focus list").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add question", systemImage: "plus") { adding = true }
                    .accessibilityIdentifier("addFocusQuestion")
            }
        }
        .sheet(isPresented: $adding) {
            NavigationStack { AddFocusQuestion(operation: operation) }.environmentObject(model)
        }
    }

    private func matches(_ question: ArithmeticQuestion) -> Bool {
        let normalized = query.replacingOccurrences(of: " ", with: "")
        return normalized.isEmpty || question.displayText.replacingOccurrences(of: " ", with: "").contains(normalized)
            || question.spokenText.localizedCaseInsensitiveContains(query)
    }
}

private struct FocusFactRow: View {
    @EnvironmentObject private var model: PracticeModel
    let question: ArithmeticQuestion
    let performance: QuestionPerformance?

    var body: some View {
        let frequency = model.focusFrequency(for: question)
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(question.displayText).font(.headline.monospacedDigit())
                if let performance {
                    Text(statLine(performance)).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let frequency {
                Menu {
                    ForEach(ReviewFrequency.allCases) { setting in
                        Button {
                            model.setFocus(question, frequency: setting)
                        } label: {
                            if setting == frequency { Label(setting.title, systemImage: "checkmark") }
                            else { Text(setting.title) }
                        }
                    }
                } label: {
                    Label(frequency.title, systemImage: "arrow.clockwise").font(.caption.weight(.semibold))
                }.accessibilityLabel("Repeat frequency for \(question.spokenText), \(frequency.title)")
            }
            Button { model.toggleFocus(question) } label: {
                Image(systemName: frequency == nil ? "bookmark" : "bookmark.fill")
                    .frame(minWidth: 44, minHeight: 44)
            }.buttonStyle(.borderless)
                .accessibilityLabel(frequency == nil ? "Select \(question.spokenText)" : "Remove \(question.spokenText)")
        }
    }

    private func statLine(_ value: QuestionPerformance) -> String {
        var parts = ["\(value.misses) missed", "\(value.unsolved) unsolved"]
        if let average = value.averageSeconds { parts.insert("\(secondsText(average)) avg", at: 0) }
        return parts.joined(separator: " · ")
    }
}

private struct AddFocusQuestion: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.dismiss) private var dismiss
    @State private var operation: MathOperation
    @State private var left = ""
    @State private var right = ""
    @State private var frequency = ReviewFrequency.regular

    init(operation: MathOperation) {
        _operation = State(initialValue: operation)
    }

    private var question: ArithmeticQuestion? {
        guard let first = Int(left), let second = Int(right) else { return nil }
        return ArithmeticQuestion.fact(operation, left: first, right: second)
    }

    var body: some View {
        Form {
            Section {
                OperationPicker(operation: $operation)
                TextField("First number", text: $left).keyboardType(.numberPad).accessibilityIdentifier("focusLeft")
                TextField("Second number", text: $right).keyboardType(.numberPad).accessibilityIdentifier("focusRight")
                Picker("Repeat frequency", selection: $frequency) {
                    ForEach(ReviewFrequency.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                if let question { Text("\(question.displayText) = \(question.answer)") }
                else { Text("Use whole numbers. Subtraction needs a nonnegative answer, and division must come out even.") }
            }
        }
        .navigationTitle("Add question").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    guard let question else { return }
                    model.setFocus(question, frequency: frequency)
                    dismiss()
                }.disabled(question == nil).accessibilityIdentifier("saveFocusQuestion")
            }
        }
    }
}

private struct OperationPicker: View {
    @Binding var operation: MathOperation
    var body: some View {
        Picker("Operation", selection: $operation) {
            ForEach(MathOperation.allCases) { Text($0.title).tag($0) }
        }
    }
}

private struct StrugglingFactsCard: View {
    @Environment(\.appTheme) private var theme
    let facts: [QuestionPerformance]
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Questions to work on", systemImage: "target").font(.headline).foregroundStyle(theme.accent)
            if facts.isEmpty {
                Text("Missed questions and answers above your goal will appear here.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(facts.prefix(6)) { fact in
                    HStack {
                        Text(fact.question.displayText).font(.headline.monospacedDigit())
                        Spacer()
                        VStack(alignment: .trailing, spacing: 3) {
                            if let average = fact.averageSeconds {
                                Text("\(secondsText(average)) avg · \(fact.solved) solved")
                            }
                            if fact.misses > 0 { Text("\(fact.misses) missed") }
                        }.font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }.practiceCard().accessibilityIdentifier("strugglingFacts")
    }
}

private func secondsText(_ seconds: Double) -> String { String(format: "%.2fs", seconds) }

struct SpeedMetrics: View {
    let summary: SpeedSummary
    let goal: Double
    private func percentage(_ count: Int, of total: Int) -> String {
        total > 0 ? "\(Int((100 * Double(count) / Double(total)).rounded()))%" : "—"
    }
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Metric(value: summary.average.map(secondsText) ?? "—", title: "Average")
                Metric(value: summary.median.map(secondsText) ?? "—", title: "Typical (median)")
            }
            HStack {
                Metric(value: percentage(summary.atGoal, of: summary.answers), title: "At or below \(secondsText(goal))")
                Metric(value: percentage(summary.firstTry, of: summary.tracked), title: "Correct first try")
            }
        }
    }
}

struct DashboardView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    @Binding var showingSettings: Bool
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("A LITTLE PRACTICE, EVERY DAY", systemImage: "sparkle")
                        .font(.caption2.weight(.bold)).tracking(1.2).foregroundStyle(theme.accent)
                    Text("Make numbers\nsecond nature.")
                        .font(.system(size: 36, weight: .bold, design: .rounded)).tracking(-1)
                    Text("Find your rhythm. Watch your progress.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding(.top, 14)
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Label("YOUR NEXT SESSION", systemImage: "play.circle.fill")
                            .font(.caption.weight(.bold)).foregroundStyle(theme.accent)
                        Spacer()
                        Image(systemName: "waveform").foregroundStyle(theme.accent.opacity(0.6))
                    }
                    Text(model.preferences.challengeTitle).font(.system(.title2, design: .rounded).weight(.semibold))
                    HStack {
                        Metric(value: model.currentBest.map(String.init) ?? "—", title: "Personal best")
                        Metric(value: String(model.archive.games.count), title: "Saved sessions")
                        Metric(value: String(model.archive.totalAnswers), title: "Solved")
                    }
                    Button(action: model.start) {
                        HStack {
                            Spacer(); Text("Start practice").font(.headline)
                            Image(systemName: "arrow.right"); Spacer()
                        }.padding(.vertical, 12)
                    }.buttonStyle(.borderedProminent).clipShape(Capsule())
                        .disabled(!model.preferences.validationMessages.isEmpty)
                        .accessibilityIdentifier("startButton")
                    Text("Personal best compares the same duration and number ranges.")
                        .font(.caption2).foregroundStyle(.secondary)
                }.practiceCard()
                NavigationLink {
                    SetupView(showingSettings: $showingSettings)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "slider.horizontal.3").font(.title3).foregroundStyle(theme.accent)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Make it your own").font(.headline).foregroundStyle(.primary)
                            Text("Duration, operations & number ranges").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(); Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }.practiceCard()
                }
                Toggle(isOn: $model.preferences.automaticSpeech) {
                    Label("Read each question aloud", systemImage: "speaker.wave.2")
                        .font(.subheadline.weight(.medium))
                }.tint(theme.accent).practiceCard().accessibilityIdentifier("automaticSpeechToggle")
                if let error = model.storageError { Text(error).font(.footnote).foregroundStyle(.red) }
                if !model.preferences.validationMessages.isEmpty {
                    Text("Open practice settings to check your duration and ranges.").font(.footnote).foregroundStyle(.red)
                }
                Text("Your history stays on this iPhone. Practice works offline.")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }.padding(22)
        }
        .background(theme.canvas)
        .navigationTitle("Zetamac Voice").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
                    .accessibilityIdentifier("openSettingsButton")
            }
        }
    }
}

private struct ScorePoint: Identifiable {
    let id: UUID
    let index: Int
    let score: Int
}

struct StatisticsView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    @State private var operation = MathOperation.addition
    @State private var adaptive = false
    private var matching: [GameRecord] {
        model.archive.games.filter { !$0.isAdaptive && $0.preferences.challengeKey == model.preferences.challengeKey }
    }
    private var points: [ScorePoint] {
        matching.sorted { $0.date < $1.date }.suffix(12).enumerated().map {
            ScorePoint(id: $0.element.id, index: $0.offset + 1, score: $0.element.score)
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Speed breakdown", systemImage: "stopwatch").font(.headline).foregroundStyle(theme.accent)
                    OperationPicker(operation: $operation)
                    Picker("Session type", selection: $adaptive) {
                        Text("Classic").tag(false)
                        Text("Adaptive").tag(true)
                    }.pickerStyle(.segmented)
                }.practiceCard()
                OperationProgress(games: model.archive.recentGames(for: operation, adaptive: adaptive), operation: operation)
                HStack {
                    Metric(value: String(model.archive.games.count), title: "Sessions")
                    Metric(value: String(model.archive.totalAnswers), title: "Solved")
                    Metric(value: String(Int(model.archive.totalSeconds / 60)) + "m", title: "Practice time")
                }.practiceCard()
                VStack(alignment: .leading, spacing: 18) {
                    Label("Current setup", systemImage: "trophy.fill").font(.headline).foregroundStyle(theme.accent)
                    Text(model.preferences.challengeTitle).font(.subheadline).foregroundStyle(.secondary)
                    if matching.isEmpty {
                        Text("Your first score is a starting point.").font(.system(.title3, design: .rounded).weight(.semibold))
                        Text("Finish a session with this setup to start your chart.").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        HStack {
                            Metric(value: model.currentBest.map(String.init) ?? "—", title: "Best score")
                            Metric(value: String(format: "%.1f", Double(matching.reduce(0) { $0 + $1.score }) / Double(matching.count)), title: "Average score")
                        }
                        Chart(points) { point in
                            AreaMark(x: .value("Session", point.index), y: .value("Correct answers", point.score))
                                .foregroundStyle(LinearGradient(colors: [theme.accent.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom))
                            LineMark(x: .value("Session", point.index), y: .value("Correct answers", point.score))
                                .foregroundStyle(theme.accent).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            PointMark(x: .value("Session", point.index), y: .value("Correct answers", point.score))
                                .foregroundStyle(theme.accent)
                                .accessibilityLabel("Session \(point.index), \(point.score) correct answers")
                        }.frame(height: 180).chartXAxis(.hidden)
                            .chartYScale(domain: 0...max(1, points.map(\.score).max() ?? 1))
                            .accessibilityIdentifier("scoreChart")
                        Text("Oldest → newest · up to 12 sessions with matching duration and ranges")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }.practiceCard()
                VStack(alignment: .leading, spacing: 18) {
                    Text("Across all your sessions").font(.headline)
                    ForEach(MathOperation.allCases) { operation in
                        let count = model.archive.games.reduce(0) { total, game in
                            total + game.questions.filter { $0.question.operation == operation }.count
                        }
                        HStack {
                            Text(operation.symbol).font(.title3.monospaced().weight(.semibold)).foregroundStyle(theme.accent).frame(width: 28)
                            Text(operation.title); Spacer(); Text(String(count)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }.practiceCard()
            }.padding(22)
        }.background(theme.canvas).navigationTitle("Progress").navigationBarTitleDisplayMode(.inline)
    }
}

private struct OperationProgress: View {
    @Environment(\.appTheme) private var theme
    let games: [GameRecord]
    let operation: MathOperation
    private let goal = 1.0

    var body: some View {
        let solved = games.flatMap(\.questions).filter { $0.question.operation == operation }
        let unsolved = games.flatMap { $0.unsolvedMisses ?? [] }.filter { $0.operation == operation }
        let summary = SpeedSummary(questions: solved, unsolvedMisses: unsolved.count, goal: goal)
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                SpeedMetrics(summary: summary, goal: goal)
                if let average = summary.average {
                    Text(average <= goal ? "Your average is at or below one second."
                         : "You’re \(secondsText(average - goal)) above your one-second goal.")
                        .font(.subheadline.weight(.medium))
                    speedChart
                } else {
                    Text("Solve a few \(operation.title.lowercased()) questions to see your speed here.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Text("\(summary.answers) solved across your last \(games.count) matching sessions. First-try accuracy uses questions with recorded attempts.")
                    .font(.caption2).foregroundStyle(.secondary)
            }.practiceCard().accessibilityIdentifier("speedBreakdown")
            if operation == .addition, !solved.isEmpty { AdditionBreakdown(questions: solved, goal: goal) }
            StrugglingFactsCard(facts: GameArchive.strugglingFacts(in: games, operation: operation, goal: goal),
                                detail: "Sorted by misses, then average time. Misses include skipped questions.")
        }
    }

    private var speedChart: some View {
        let speeds = games.reversed().compactMap { game in
            SpeedSummary(questions: game.questions.filter { $0.question.operation == operation }, goal: goal).average
        }
        return Chart {
            RuleMark(y: .value("Goal", goal)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .foregroundStyle(.secondary)
            ForEach(speeds.indices, id: \.self) { index in
                LineMark(x: .value("Session", index + 1), y: .value("Seconds per answer", speeds[index]))
                    .foregroundStyle(theme.accent)
                PointMark(x: .value("Session", index + 1), y: .value("Seconds per answer", speeds[index]))
                    .foregroundStyle(theme.accent)
                    .accessibilityLabel("Session \(index + 1), \(secondsText(speeds[index])) average")
            }
        }.frame(height: 145).chartXAxis(.hidden)
            .chartYScale(domain: 0...max(goal * 1.25, (speeds.max() ?? goal) * 1.1))
            .accessibilityLabel("Average answer time by session, oldest to newest")
    }
}

private struct AdditionBreakdown: View {
    let questions: [SolvedQuestion]
    let goal: Double

    private enum Group: String, CaseIterable, Identifiable {
        case single = "Single-digit operands"
        case noCarry = "Larger numbers, no carry"
        case carry = "Larger numbers, with carry"
        var id: Self { self }

        init(_ question: ArithmeticQuestion) {
            var left = question.left, right = question.right
            if left < 10, right < 10 { self = .single; return }
            while left > 0 || right > 0 {
                if left % 10 + right % 10 >= 10 { self = .carry; return }
                left /= 10; right /= 10
            }
            self = .noCarry
        }
    }

    var body: some View {
        let groups = Dictionary(grouping: questions) { Group($0.question) }
        let rows = Group.allCases.compactMap { group in
            groups[group].map { (group: group, stats: SpeedSummary(questions: $0, goal: goal)) }
        }
        let slowest = rows.filter { $0.stats.answers >= 3 }.max { ($0.stats.average ?? 0) < ($1.stats.average ?? 0) }
        VStack(alignment: .leading, spacing: 12) {
            Text("What slows down your addition").font(.headline)
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                HStack {
                    Text(row.group.rawValue).font(.subheadline)
                    Spacer()
                    if let average = row.stats.average { Text(secondsText(average)).monospacedDigit() }
                    Text("(\(row.stats.answers))").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let slowest, (slowest.stats.average ?? 0) > goal {
                Text("Start with \(slowest.group.rawValue.lowercased()). Review the slow and missed examples below in Adaptive, then check your one-second pace in Classic.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.practiceCard()
    }
}

struct HistoryView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    var body: some View {
        List {
            if model.archive.games.isEmpty {
                ContentUnavailableView("Your story starts here", systemImage: "clock.arrow.circlepath",
                    description: Text("Finished sessions are saved automatically, including sessions you end early."))
                    .listRowBackground(Color.clear)
            }
            if let error = model.storageError { Text(error).foregroundStyle(.red) }
            ForEach(model.archive.games) { game in
                NavigationLink { GameDetailView(game: game) } label: {
                    HStack(spacing: 16) {
                        Text(String(game.score)).font(.system(.title, design: .rounded).weight(.bold)).monospacedDigit()
                            .foregroundStyle(theme.accent).frame(minWidth: 44)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(game.isAdaptive ? "Adaptive · \(game.preferences.challengeTitle)" : game.preferences.challengeTitle)
                                .font(.subheadline.weight(.semibold))
                            Text(game.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                                .font(.caption).foregroundStyle(.secondary)
                            if !game.completed { Text("Ended early").font(.caption2).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                    }.padding(.vertical, 6)
                }.accessibilityIdentifier("historyGame-\(game.id.uuidString)")
            }
            if !model.archive.games.isEmpty {
                Text("Saved on this iPhone · \(model.archive.games.count) sessions")
                    .font(.caption).foregroundStyle(.secondary).listRowBackground(Color.clear)
            }
        }.scrollContentBackground(.hidden).background(theme.canvas)
            .navigationTitle("History").navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("gameHistory")
    }
}

struct GameDetailView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    let game: GameRecord
    var body: some View {
        List {
            Section {
                HStack {
                    Metric(value: String(game.score), title: "Correct")
                    Metric(value: String(format: "%.1f", game.answersPerMinute), title: "Answers / min")
                    Metric(value: String(format: "%.0fs", game.elapsedSeconds), title: "Active time")
                }.padding(.vertical, 10)
                Text(game.date, format: .dateTime.month().day().year().hour().minute()).foregroundStyle(.secondary)
                if !game.completed { Label("This session was ended early", systemImage: "stop.circle").font(.footnote).foregroundStyle(.secondary) }
                if let average = game.averageAnswerSeconds { Text(String(format: "Average time per solved question: %.2f sec", average)).font(.footnote) }
                if let goal = game.adaptiveGoalSeconds {
                    SpeedMetrics(summary: SpeedSummary(questions: game.questions, unsolvedMisses: game.unsolvedMisses?.count ?? 0, goal: goal), goal: goal)
                }
            }
            Section("Practice settings") {
                Text(game.preferences.challengeTitle)
                ForEach(game.preferences.rules.filter(\.enabled)) { rule in
                    HStack { Text(rule.operation.title); Spacer(); Text(rule.summary).foregroundStyle(.secondary).font(.caption) }
                }
                Button("Practice these settings") { model.practiceAgain(game) }
            }
            Section("Solved questions · \(game.questions.count)") {
                ForEach(game.questions.indices, id: \.self) { index in
                    let solved = game.questions[index]
                    HStack {
                        Text("\(solved.question.displayText) = \(solved.question.answer)").monospacedDigit()
                            .accessibilityIdentifier("solvedQuestion-\(index)")
                        Spacer()
                        if solved.firstTryCorrect == false { Text("Retried").font(.caption).foregroundStyle(.secondary) }
                        Text(String(format: "%.2fs", solved.seconds)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if game.questions.isEmpty { Text("No questions solved in this session.").foregroundStyle(.secondary) }
            }
            if let misses = game.unsolvedMisses, !misses.isEmpty {
                Section("Missed or skipped") {
                    ForEach(misses.indices, id: \.self) { index in
                        let question = misses[index]
                        Text("\(question.displayText) = \(question.answer)").monospacedDigit()
                    }
                }
            }
        }.scrollContentBackground(.hidden).background(theme.canvas)
            .navigationTitle("Session details").navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("gameDetails")
            .onAppear { model.navigationFeedback() }
    }
}
