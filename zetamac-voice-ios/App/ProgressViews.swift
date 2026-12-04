import Charts
import SwiftUI

enum AppTheme {
    static let accent = Color(red: 0.04, green: 0.58, blue: 0.48)
    static let gold = Color(red: 0.80, green: 0.48, blue: 0.08)
    static let canvas = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
}

extension View {
    func practiceCard() -> some View {
        padding(20).background(AppTheme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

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
    @State private var selection = 0
    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { DashboardView(showingSettings: $showingSettings) }
                .tabItem { Label("Practice", systemImage: "square.grid.2x2.fill") }.tag(0)
            NavigationStack { StatisticsView() }.tabItem { Label("Progress", systemImage: "chart.xyaxis.line") }.tag(1)
            NavigationStack { HistoryView() }.tabItem { Label("History", systemImage: "clock.arrow.circlepath") }.tag(2)
        }.onChange(of: selection) { _, _ in model.navigationFeedback() }
    }
}

struct DashboardView: View {
    @EnvironmentObject private var model: PracticeModel
    @Binding var showingSettings: Bool
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("A LITTLE PRACTICE, EVERY DAY", systemImage: "sparkle")
                        .font(.caption2.weight(.bold)).tracking(1.2).foregroundStyle(AppTheme.accent)
                    Text("Make numbers\nsecond nature.")
                        .font(.system(size: 36, weight: .bold, design: .rounded)).tracking(-1)
                    Text("Find your rhythm. Watch your progress.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding(.top, 14)
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Label("YOUR NEXT SESSION", systemImage: "play.circle.fill")
                            .font(.caption.weight(.bold)).foregroundStyle(AppTheme.accent)
                        Spacer()
                        Image(systemName: "waveform").foregroundStyle(AppTheme.accent.opacity(0.6))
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
                        Image(systemName: "slider.horizontal.3").font(.title3).foregroundStyle(AppTheme.accent)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Make it your own").font(.headline).foregroundStyle(.primary)
                            Text("Duration, operations & number ranges").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(); Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }.practiceCard()
                }.simultaneousGesture(TapGesture().onEnded { model.navigationFeedback() })
                Toggle(isOn: $model.preferences.automaticSpeech) {
                    Label("Read each question aloud", systemImage: "speaker.wave.2")
                        .font(.subheadline.weight(.medium))
                }.tint(AppTheme.accent).practiceCard().accessibilityIdentifier("automaticSpeechToggle")
                if let error = model.storageError { Text(error).font(.footnote).foregroundStyle(.red) }
                if !model.preferences.validationMessages.isEmpty {
                    Text("Open practice settings to check your duration and ranges.").font(.footnote).foregroundStyle(.red)
                }
                Text("Your history stays on this iPhone. Practice works offline.")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }.padding(22)
        }
        .background(AppTheme.canvas)
        .navigationTitle("Zetamac Voice").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { model.navigationFeedback(); showingSettings = true } label: { Image(systemName: "gearshape") }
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
    @EnvironmentObject private var model: PracticeModel
    private var matching: [GameRecord] {
        model.archive.games.filter { $0.preferences.challengeKey == model.preferences.challengeKey }
    }
    private var points: [ScorePoint] {
        matching.sorted { $0.date < $1.date }.suffix(12).enumerated().map {
            ScorePoint(id: $0.element.id, index: $0.offset + 1, score: $0.element.score)
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Every session adds up.").font(.system(.largeTitle, design: .rounded).weight(.bold))
                    Text("A clear view of the work you've put in.").foregroundStyle(.secondary)
                }
                HStack {
                    Metric(value: String(model.archive.games.count), title: "Sessions")
                    Metric(value: String(model.archive.totalAnswers), title: "Solved")
                    Metric(value: String(Int(model.archive.totalSeconds / 60)) + "m", title: "Practice time")
                }.practiceCard()
                VStack(alignment: .leading, spacing: 18) {
                    Label("Current setup", systemImage: "trophy.fill").font(.headline).foregroundStyle(AppTheme.accent)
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
                                .foregroundStyle(LinearGradient(colors: [AppTheme.accent.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom))
                            LineMark(x: .value("Session", point.index), y: .value("Correct answers", point.score))
                                .foregroundStyle(AppTheme.accent).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            PointMark(x: .value("Session", point.index), y: .value("Correct answers", point.score))
                                .foregroundStyle(AppTheme.accent)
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
                            Text(operation.symbol).font(.title3.monospaced().weight(.semibold)).foregroundStyle(AppTheme.accent).frame(width: 28)
                            Text(operation.title); Spacer(); Text(String(count)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }.practiceCard()
            }.padding(22)
        }.background(AppTheme.canvas).navigationTitle("Progress").navigationBarTitleDisplayMode(.inline)
    }
}

struct HistoryView: View {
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
                            .foregroundStyle(AppTheme.accent).frame(minWidth: 44)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(game.preferences.challengeTitle).font(.subheadline.weight(.semibold))
                            Text(game.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                                .font(.caption).foregroundStyle(.secondary)
                            if !game.completed { Text("Ended early").font(.caption2).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                    }.padding(.vertical, 6)
                }.accessibilityIdentifier("historyGame-\(game.id.uuidString)")
                    .simultaneousGesture(TapGesture().onEnded { model.navigationFeedback() })
            }
            if !model.archive.games.isEmpty {
                Text("Saved on this iPhone · \(model.archive.games.count) sessions")
                    .font(.caption).foregroundStyle(.secondary).listRowBackground(Color.clear)
            }
        }.navigationTitle("History").navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("gameHistory")
    }
}

struct GameDetailView: View {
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
                        Text(String(format: "%.2fs", solved.seconds)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if game.questions.isEmpty { Text("No questions solved in this session.").foregroundStyle(.secondary) }
            }
        }.navigationTitle("Session details").navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("gameDetails")
    }
}
