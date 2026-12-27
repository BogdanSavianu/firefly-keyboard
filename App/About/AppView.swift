import SwiftUI

/// What is about the app and not about its keyboard.
struct AppView: View {
    @Environment(Tour.self) private var tour

    var body: some View {
        NavigationStack {
            Panels {
                IconsPanel()
                Plate {
                    KeyLink(title: "Turn on the keyboard", symbol: "power") { SetupView() }
                    KeyButton(title: "Replay onboarding", symbol: "arrow.counterclockwise", isLow: false) { tour.replay() }
                    KeyLink(title: "Licenses", symbol: "doc.text", isLow: true) { LicensesView() }.wholeRow()
                    Display { LabeledContent("Version", value: version) }.wholeRow()
                }
            }
            .onStage()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// With the number of its build, which also says when that was.
    private var version: String {
        func named(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
        return "\(named("CFBundleShortVersionString")) (\(named("CFBundleVersion")))"
    }
}
