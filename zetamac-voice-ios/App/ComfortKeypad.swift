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
                                             elevation: model.inputPreferences.elevation, spaceAbove: spaceAbove,
                                             style: model.inputPreferences.style,
                                             dimensions: model.inputPreferences[model.inputPreferences.style])
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("SCORE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(String(model.score)).font(.title2.monospacedDigit().weight(.semibold))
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
                AnswerKeypad(placement: placement, style: model.inputPreferences.style,
                             onDigit: model.pressDigit, onDelete: model.eraseDigit, onClear: model.clearAnswer)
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

struct AnswerKeypad: View {
    let placement: KeypadPlacement
    let style: AnswerKeypadStyle
    let onDigit: (Int) -> Void
    let onDelete: () -> Void
    let onClear: () -> Void
    private var keySize: Double { min(placement.diameter, placement.keyHeight) }
    private var shape: AnyShape {
        style == .raised ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 10))
    }
    private let letters = ["", "", "ABC", "DEF", "GHI", "JKL", "MNO", "PQRS", "TUV", "WXYZ"]
    var body: some View {
        VStack(spacing: placement.rowGap) {
            ForEach(0..<3) { row in
                HStack(spacing: placement.columnGap) {
                    ForEach(1..<4) { column in digit(row * 3 + column) }
                }
            }
            HStack(spacing: placement.columnGap) {
                Color.clear.frame(width: placement.diameter, height: placement.keyHeight).accessibilityHidden(true)
                digit(0)
                Button(action: onDelete) {
                    Image(systemName: "delete.left").font(.system(size: max(1, keySize * 0.38)))
                        .frame(width: placement.diameter, height: placement.keyHeight).contentShape(shape)
                }.buttonStyle(AnswerKeyStyle(shape: shape)).accessibilityLabel("Delete last digit")
                    .accessibilityIdentifier("keypadDelete")
                    .accessibilityAction(named: Text("Clear answer")) { onClear() }
            }
        }
    }
    private func digit(_ number: Int) -> some View {
        Button { onDigit(number) } label: {
            VStack(spacing: 0) {
                Text(String(number)).font(.system(size: max(1, keySize * 0.46), weight: .regular, design: .rounded))
                if number != 0 {
                    Text(letters[number].isEmpty ? " " : letters[number])
                        .font(.system(size: max(1, keySize * 0.15), weight: .semibold)).tracking(1.5)
                        .foregroundStyle(.secondary).frame(height: keySize * 0.18)
                }
            }.frame(width: placement.diameter, height: placement.keyHeight).contentShape(shape)
        }.buttonStyle(AnswerKeyStyle(shape: shape)).accessibilityLabel(String(number))
            .accessibilityIdentifier("keypadDigit-\(number)")
    }
}

private struct AnswerKeyStyle: ButtonStyle {
    @Environment(\.appTheme) private var theme
    let shape: AnyShape
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(theme.card, in: shape)
            .overlay { shape.stroke(Color.primary.opacity(configuration.isPressed ? 0.35 : 0.10), lineWidth: 1).allowsHitTesting(false) }
            .overlay { shape.fill(theme.accent.opacity(configuration.isPressed ? 0.18 : 0)).allowsHitTesting(false) }
    }
}
