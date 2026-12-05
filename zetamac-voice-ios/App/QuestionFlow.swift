import SwiftUI
import UIKit

enum QuestionFlowDirection: String, CaseIterable, Codable, Identifiable {
    case down, right, left, classic

    var id: Self { self }
    var title: String {
        switch self {
        case .down: return "Top to bottom"
        case .right: return "Left to right"
        case .left: return "Right to left"
        case .classic: return "Classic"
        }
    }
    var isHorizontal: Bool { self == .right || self == .left }
}

struct QuestionFlowPreferences: Codable, Equatable {
    var direction = QuestionFlowDirection.down
    var tilt: Double = 0
    var depth: Double = 0.6
    var tint: UInt32?

    func height(compact: Bool) -> CGFloat {
        switch direction {
        case .classic: return compact ? 50 : 65
        case .down: return compact ? 100 : 124
        case .left, .right: return compact ? 62 : 76
        }
    }
}

struct QuestionFlowView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let current: ArithmeticQuestion
    let next: ArithmeticQuestion?
    let index: Int
    let preferences: QuestionFlowPreferences
    var compact = false

    private struct Card: Identifiable {
        let id: Int
        let question: ArithmeticQuestion
        let isNext: Bool
    }

    private var cards: [Card] {
        var result = [Card(id: index, question: current, isNext: false)]
        if let next { result.append(Card(id: index + 1, question: next, isNext: true)) }
        return result
    }

    private var accent: Color {
        preferences.tint.map { AppTheme.adjustedAccent(rgb: $0) } ?? theme.accent
    }

    var body: some View {
        Group {
            if preferences.direction == .classic {
                Text(current.displayText)
                    .font(.system(size: compact ? 42 : 54, weight: .medium, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.3)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(current.spokenText)
                    .accessibilityIdentifier("question")
            } else {
                GeometryReader { geometry in
                    let size = geometry.size
                    let horizontal = preferences.direction.isHorizontal
                    let rightward: CGFloat = preferences.direction == .left ? -1 : 1
                    let exit = horizontal ? CGSize(width: size.width * 0.40 * rightward, height: 0)
                                          : CGSize(width: 0, height: size.height * 0.47)
                    ZStack(alignment: .topLeading) {
                        ForEach(cards) { card in
                            let x = horizontal ? 0.5 + (card.isNext ? -0.29 : 0.18) * rightward : 0.5
                            let y: CGFloat = horizontal ? 0.5 : (card.isNext ? 0.25 : 0.68)
                            questionCard(card, width: size.width * (horizontal ? 0.56 : 0.91),
                                         height: size.height * (horizontal ? 0.86 : 0.50))
                                .scaleEffect(card.isNext ? 0.66 : 1)
                                .rotation3DEffect(.degrees(preferences.tilt), axis: (x: 0, y: 1, z: 0),
                                                  perspective: preferences.depth)
                                .rotation3DEffect(.degrees((card.isNext ? -20 : 4) * preferences.depth),
                                                  axis: (x: 1, y: 0, z: 0), perspective: preferences.depth)
                                .position(x: size.width * x, y: size.height * y)
                                .zIndex(card.isNext ? 0 : 1)
                                .transition(reduceMotion ? .identity : .asymmetric(
                                    insertion: .offset(CGSize(width: -exit.width * 0.35, height: -exit.height * 0.35))
                                        .combined(with: .opacity),
                                    removal: .offset(exit).combined(with: .opacity)
                                ))
                        }
                    }
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.20), value: index)
                }
            }
        }
        .frame(height: preferences.height(compact: compact))
    }

    private func questionCard(_ card: Card, width: CGFloat, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 16 : 20)
        let tint = accent.opacity(card.isNext ? 0.15 : 0.24)
        return VStack(spacing: 0) {
            if card.isNext {
                Text("Next").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
            }
            Text(card.question.displayText)
                .font(.system(size: compact ? 38 : 46, weight: .medium, design: .rounded))
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.3)
                .accessibilityLabel(card.isNext ? "Next: \(card.question.spokenText)" : card.question.spokenText)
                .accessibilityIdentifier(card.isNext ? "nextQuestion" : "question")
                .accessibilitySortPriority(card.isNext ? 0 : 1)
        }
        .padding(.horizontal, 8)
        .frame(width: width, height: height)
        .background {
            shape.fill(theme.card)
                .overlay { shape.fill(LinearGradient(colors: [tint, accent.opacity(0.03)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing)) }
        }
        .overlay { shape.strokeBorder(accent.opacity(card.isNext ? 0.25 : 0.47), lineWidth: 1) }
        .shadow(color: .black.opacity(card.isNext ? 0 : preferences.depth * 0.18), radius: 6, y: 3)
    }
}

struct QuestionFlowSettingsView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.appTheme) private var theme
    @State private var index = 0

    private static let examples = [
        ArithmeticQuestion(operation: .addition, left: 8, right: 6, answer: 14),
        ArithmeticQuestion(operation: .multiplication, left: 7, right: 4, answer: 28),
        ArithmeticQuestion(operation: .subtraction, left: 23, right: 8, answer: 15),
    ]

    var body: some View {
        Form {
            Section {
                QuestionFlowView(current: Self.examples[index % Self.examples.count],
                                 next: Self.examples[(index + 1) % Self.examples.count],
                                 index: index, preferences: model.questionFlow)
                if model.questionFlow.direction != .classic {
                    Button("Preview next question") { index += 1 }
                }
            }
            Section {
                Picker("Direction", selection: $model.questionFlow.direction) {
                    ForEach(QuestionFlowDirection.allCases) { direction in Text(direction.title).tag(direction) }
                }.pickerStyle(.menu).accessibilityIdentifier("questionFlowDirection")
                if model.questionFlow.direction != .classic {
                    VStack(alignment: .leading) {
                        Text("Tilt")
                        Slider(value: $model.questionFlow.tilt, in: -26...26, step: 1) { Text("Tilt") }
                        HStack { Text("Left"); Spacer(); Text("Right") }
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading) {
                        Text("Perspective")
                        Slider(value: $model.questionFlow.depth, in: 0...1, step: 0.05) { Text("Perspective") }
                        HStack { Text("Flat"); Spacer(); Text("Deep") }
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ColorPicker("Card color", selection: tint, supportsOpacity: false)
                    if model.questionFlow.tint != nil {
                        Button("Use app theme color") { model.questionFlow.tint = nil }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden).background(theme.canvas)
        .navigationTitle("Question flow").navigationBarTitleDisplayMode(.inline)
    }

    private var tint: Binding<Color> {
        Binding(get: { Color(uiColor: UIColor(rgb: model.questionFlow.tint ?? model.themePreferences.accentRGB)) },
                set: { color in
                    if let rgb = UIColor(color).rgb { model.questionFlow.tint = rgb }
                })
    }
}
