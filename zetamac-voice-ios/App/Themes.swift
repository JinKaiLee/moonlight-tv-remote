import SwiftUI
import UIKit

enum ThemePreset: String, CaseIterable, Codable, Identifiable {
    case jade, ocean, violet, sunset

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var accentRGB: UInt32 {
        switch self {
        case .jade: return 0x0A947A
        case .ocean: return 0x2763D8
        case .violet: return 0x8149C9
        case .sunset: return 0xC95F32
        }
    }
}

struct ThemeOverrides: Codable, Equatable {
    var accent: UInt32?
    var background: UInt32?
    var backgroundStrength: Double?
}

struct ThemePreferences: Codable, Equatable {
    var preset = ThemePreset.jade
    var overrides: [String: ThemeOverrides] = [:]

    var currentOverrides: ThemeOverrides {
        get { overrides[preset.rawValue] ?? ThemeOverrides() }
        set { overrides[preset.rawValue] = newValue }
    }

    var accentRGB: UInt32 { currentOverrides.accent ?? preset.accentRGB }
    var backgroundRGB: UInt32 { currentOverrides.background ?? preset.accentRGB }
    var backgroundStrength: Double { currentOverrides.backgroundStrength ?? (preset == .jade ? 0 : 0.6) }

    mutating func resetCurrentTheme() { overrides.removeValue(forKey: preset.rawValue) }
}

struct AppTheme {
    let accentUI: UIColor
    let canvas: Color
    let card: Color
    var accent: Color { Color(uiColor: accentUI) }
    static let gold = Color(red: 0.80, green: 0.48, blue: 0.08)

    static func adjustedAccent(rgb: UInt32) -> Color {
        let color = UIColor(rgb: rgb)
        return Color(uiColor: UIColor { color.readableAccent(inDarkMode: $0.userInterfaceStyle == .dark) })
    }

    init(_ preferences: ThemePreferences = ThemePreferences()) {
        let baseAccent = UIColor(rgb: preferences.accentRGB)
        let background = UIColor(rgb: preferences.backgroundRGB)
        let strength = min(1, max(0, preferences.backgroundStrength))
        accentUI = UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            return baseAccent.readableAccent(inDarkMode: dark)
        }
        canvas = Color(uiColor: UIColor { traits in
            let base = UIColor.systemGroupedBackground.resolvedColor(with: traits)
            return base.mixed(with: background, by: strength * (traits.userInterfaceStyle == .dark ? 0.20 : 0.12))
        })
        card = Color(uiColor: UIColor { traits in
            let base = UIColor.secondarySystemGroupedBackground.resolvedColor(with: traits)
            return base.mixed(with: background, by: strength * 0.07)
        })
    }
}

private struct AppThemeKey: EnvironmentKey {
    static let defaultValue = AppTheme()
}

extension EnvironmentValues {
    var appTheme: AppTheme {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}

extension View {
    func practiceCard() -> some View { modifier(PracticeCard()) }
}

private struct PracticeCard: ViewModifier {
    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        content.padding(20).background(theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct ThemeSettingsView: View {
    @EnvironmentObject private var model: PracticeModel
    @Environment(\.appTheme) private var theme

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Preview").font(.caption).foregroundStyle(.secondary)
                        Text("8 + 6").font(.system(.title, design: .rounded, weight: .semibold))
                    }
                    Spacer()
                    Text("14").font(.title.monospacedDigit()).foregroundStyle(theme.accent)
                        .frame(width: 54, height: 54)
                        .background(theme.accent.opacity(0.12), in: Circle())
                }.practiceCard().padding(12).background(theme.canvas, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityElement(children: .combine)
            }.listRowBackground(Color.clear)

            Section("Themes") {
                ForEach(ThemePreset.allCases) { preset in
                    let selected = preset == model.themePreferences.preset
                    Button {
                        model.themePreferences.preset = preset
                        model.navigationFeedback()
                    } label: {
                        HStack {
                            Circle().fill(Color(uiColor: UIColor(rgb: preset.accentRGB))).frame(width: 22, height: 22)
                            Text(preset.title).foregroundStyle(.primary)
                            Spacer()
                            if selected { Image(systemName: "checkmark").foregroundStyle(theme.accent) }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityValue(selected ? "Selected" : "")
                        .accessibilityIdentifier("themePreset-\(preset.rawValue)")
                }
            }.listRowBackground(theme.card)

            Section("Customize \(model.themePreferences.preset.title)") {
                ColorPicker("Accent color", selection: accentColor, supportsOpacity: false)
                ColorPicker("Background color", selection: backgroundColor, supportsOpacity: false)
                Slider(value: backgroundStrength, in: 0...1, step: 0.05) { Text("Background tint") }
                    .accessibilityIdentifier("themeBackgroundStrength")
                Button("Reset this theme") { model.themePreferences.resetCurrentTheme() }
                    .disabled(model.themePreferences.currentOverrides == ThemeOverrides())
            }.listRowBackground(theme.card)
        }
        .scrollContentBackground(.hidden).background(theme.canvas)
        .navigationTitle("Themes").navigationBarTitleDisplayMode(.inline)
        .onAppear { model.navigationFeedback() }
    }

    private var accentColor: Binding<Color> {
        Binding(get: { Color(uiColor: UIColor(rgb: model.themePreferences.accentRGB)) }, set: { color in
            if let rgb = UIColor(color).rgb { model.themePreferences.currentOverrides.accent = rgb }
        })
    }

    private var backgroundColor: Binding<Color> {
        Binding(get: { Color(uiColor: UIColor(rgb: model.themePreferences.backgroundRGB)) }, set: { color in
            if let rgb = UIColor(color).rgb {
                model.themePreferences.currentOverrides.background = rgb
                if model.themePreferences.backgroundStrength == 0 { model.themePreferences.currentOverrides.backgroundStrength = 0.6 }
            }
        })
    }

    private var backgroundStrength: Binding<Double> {
        Binding(get: { model.themePreferences.backgroundStrength }, set: {
            model.themePreferences.currentOverrides.backgroundStrength = $0
        })
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    var rgb: UInt32? {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        func byte(_ channel: CGFloat) -> UInt32 { UInt32((min(1, max(0, channel)) * 255).rounded()) }
        return (byte(red) << 16) | (byte(green) << 8) | byte(blue)
    }

    fileprivate func mixed(with other: UIColor, by amount: Double) -> UIColor {
        guard let start = rgb, let end = other.rgb else { return self }
        func channel(_ shift: Int) -> CGFloat {
            let from = Double((start >> shift) & 255)
            let to = Double((end >> shift) & 255)
            return (from + (to - from) * amount) / 255
        }
        return UIColor(red: channel(16), green: channel(8), blue: channel(0), alpha: 1)
    }

    fileprivate func readableAccent(inDarkMode dark: Bool) -> UIColor {
        // Keep even very light or dark custom accents readable on tinted surfaces.
        let target = dark ? 0.30 : 0.105
        let endpoint = dark ? UIColor.white : UIColor.black
        func readable(_ color: UIColor) -> Bool {
            dark ? color.luminance >= target : color.luminance <= target
        }
        if readable(self) { return self }
        var low = 0.0
        var high = 1.0
        for _ in 0..<8 {
            let middle = (low + high) / 2
            if readable(mixed(with: endpoint, by: middle)) { high = middle }
            else { low = middle }
        }
        return mixed(with: endpoint, by: high)
    }

    private var luminance: Double {
        guard let rgb else { return 0 }
        func linear(_ shift: Int) -> Double {
            let component = Double((rgb >> shift) & 255) / 255
            return component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }
}
