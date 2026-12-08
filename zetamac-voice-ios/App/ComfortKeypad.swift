import SwiftUI

struct ComfortablePracticeView: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var model: PracticeModel
    var body: some View {
        GeometryReader { geometry in
            let classic = model.questionFlow.direction == .classic
            let showRecord = classic || model.previousBest != nil || model.newRecord
            let spacingAboveKeys: CGFloat = classic ? 14 : 8
            let questionHeight = model.questionFlow.height(compact: true)
            // Score, progress bar, and answer field use 98 points including padding.
            let spaceAbove = max(180, 98 + Double(questionHeight) + (showRecord ? 18 : 0) + Double(spacingAboveKeys))
            let placement = KeypadPlacement(width: geometry.size.width, height: geometry.size.height,
                                             elevation: model.inputPreferences.elevation, spaceAbove: spaceAbove)
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("SCORE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(String(model.score)).font(.title2.monospacedDigit().weight(.semibold))
                            .accessibilityIdentifier("scoreValue")
                    }
                    Spacer()
                    Text(model.countdown).font(.title2.monospacedDigit().weight(.medium))
                        .foregroundStyle(model.remainingSeconds <= 10 ? .red : .primary)
                        .accessibilityLabel("Time remaining \(model.countdown)")
                        .accessibilityIdentifier("countdown")
                }.frame(height: 32).padding(.top, 6).padding(.bottom, 4)
                ProgressView(value: Double(model.remainingSeconds), total: Double(model.session?.preferences.durationSeconds ?? 120))
                    .tint(theme.accent).frame(height: 2).padding(.top, 2).padding(.bottom, 6)
                VStack(spacing: 2) {
                    if showRecord {
                        Group {
                            if model.newRecord {
                                Label("New personal best", systemImage: "trophy.fill").foregroundStyle(AppTheme.gold)
                                    .accessibilityIdentifier("newRecordBadge")
                            } else if let best = model.previousBest {
                                Text("PERSONAL BEST  \(best)").foregroundStyle(.secondary)
                            } else { Text(" ") }
                        }.font(.caption.weight(.semibold)).frame(height: 16)
                    }
                    if let session = model.session, let question = session.question {
                        QuestionFlowView(current: question, next: session.preparedQuestion, index: session.questionIndex,
                                         preferences: model.questionFlow, compact: true)
                    }
                    NumericAnswerField(text: model.answer, active: model.phase == .running,
                                       systemKeyboard: false, fontSize: 32) { input in
                        model.updateAnswer(input)
                        return model.answer
                    }.frame(height: 40)
                        .overlay(alignment: .bottom) { Capsule().fill(theme.accent.opacity(0.5)).frame(width: 100, height: 2) }
                }.padding(.vertical, 2)
                Spacer(minLength: spacingAboveKeys)
                CircularAnswerKeypad(diameter: placement.diameter, columnGap: placement.columnGap, rowGap: placement.rowGap)
                    .frame(width: placement.width, height: placement.height)
                Color.clear.frame(height: placement.bottomGap)
            }.padding(.horizontal, 24)
                .overlay(alignment: .bottom) {
                    VStack(spacing: 3) {
                        if let error = model.speechError {
                            Text(error).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        }
                        HStack(spacing: 12) {
                            Button(action: model.repeatQuestion) { Label("Repeat", systemImage: "speaker.wave.2") }
                                .accessibilityIdentifier("repeatButton")
                            Button { model.preferences.automaticSpeech.toggle() } label: {
                                Label(model.preferences.automaticSpeech ? "Speech on" : "Speech off",
                                      systemImage: model.preferences.automaticSpeech ? "speaker.wave.2.fill" : "speaker.slash")
                            }.accessibilityIdentifier("autoSpeechButton")
                        }.buttonStyle(.bordered).font(.callout).frame(height: 44)
                    }.padding(.horizontal, 16).padding(.bottom, 8)
                }
        }.ignoresSafeArea(.keyboard, edges: .bottom)
            .accessibilityHidden(model.phase == .paused)
    }
}

private struct CircularAnswerKeypad: View {
    @EnvironmentObject private var model: PracticeModel
    let diameter: Double
    let columnGap: Double
    let rowGap: Double
    private let letters = ["", "", "ABC", "DEF", "GHI", "JKL", "MNO", "PQRS", "TUV", "WXYZ"]
    var body: some View {
        VStack(spacing: rowGap) {
            ForEach(0..<3) { row in
                HStack(spacing: columnGap) {
                    ForEach(1..<4) { column in digit(row * 3 + column) }
                }
            }
            HStack(spacing: columnGap) {
                Color.clear.frame(width: diameter, height: diameter).accessibilityHidden(true)
                digit(0)
                Button(action: model.eraseDigit) {
                    Image(systemName: "delete.left").font(.system(size: diameter * 0.32, weight: .regular))
                        .frame(width: diameter, height: diameter).contentShape(Circle())
                }.buttonStyle(CircleKeyStyle()).accessibilityLabel("Delete last digit")
                    .accessibilityIdentifier("keypadDelete")
                    .accessibilityAction(named: Text("Clear answer")) { model.clearAnswer() }
            }
        }
    }
    private func digit(_ number: Int) -> some View {
        Button { model.pressDigit(number) } label: {
            VStack(spacing: 0) {
                Text(String(number)).font(.system(size: diameter * 0.43, weight: .regular, design: .rounded))
                if number != 0 {
                    Text(letters[number].isEmpty ? " " : letters[number])
                        .font(.system(size: max(8, diameter * 0.12), weight: .semibold)).tracking(2)
                        .foregroundStyle(.secondary).frame(height: diameter * 0.16)
                }
            }.frame(width: diameter, height: diameter).contentShape(Circle())
        }.buttonStyle(CircleKeyStyle()).accessibilityLabel(String(number))
            .accessibilityIdentifier("keypadDigit-\(number)")
    }
}

private struct CircleKeyStyle: ButtonStyle {
    @Environment(\.appTheme) private var theme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(theme.card, in: Circle())
            .overlay { Circle().strokeBorder(Color.primary.opacity(configuration.isPressed ? 0.35 : 0.10), lineWidth: 1) }
            .overlay { Circle().fill(theme.accent.opacity(configuration.isPressed ? 0.18 : 0)) }
    }
}
