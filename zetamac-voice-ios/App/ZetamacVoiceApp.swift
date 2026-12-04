import SwiftUI

@main
struct ZetamacVoiceApp: App {
    @StateObject private var model = PracticeModel()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(Color(red: 0.04, green: 0.58, blue: 0.48))
                .preferredColorScheme(model.preferences.appearance == .system ? nil :
                    (model.preferences.appearance == .dark ? .dark : .light))
        }
    }
}
