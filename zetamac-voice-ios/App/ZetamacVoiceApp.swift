import SwiftUI

@main
struct ZetamacVoiceApp: App {
    @StateObject private var model = PracticeModel()
    var body: some Scene {
        WindowGroup {
            let theme = AppTheme(model.themePreferences)
            RootView()
                .environmentObject(model)
                .environment(\.appTheme, theme)
                .tint(theme.accent)
                .preferredColorScheme(model.preferences.appearance == .system ? nil :
                    (model.preferences.appearance == .dark ? .dark : .light))
        }
    }
}
