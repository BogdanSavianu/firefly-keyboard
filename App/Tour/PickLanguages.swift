import KeyboardModel
import SwiftUI

/// The languages of the phone are on already, where nothing has to be downloaded for them.
struct PickLanguages: View {
    @Environment(SettingsModel.self) private var model
    @State private var store = LanguageStore.shared
    /// Those that are offered. They stay in their places while one chooses.
    @State private var offered: [KeyboardLanguage] = []

    var body: some View {
        let chosen = store.wanted ?? model.settings.languages
        TourPage(title: "Your languages", hint: "Up to two at a time. You can mix them in one sentence.") {
            VStack(spacing: 8) {
                Plate(columns: 1) {
                    ForEach(Array(offered.enumerated()), id: \.element.id) { place, language in
                        LanguageKey(language: language, share: offered.count < 2 ? 0.5 : Double(place) / Double(offered.count - 1), choosesWhenHere: true, isLow: true)
                    }
                    KeyLink(title: "More languages", symbol: "globe", isLow: true) { LanguagesView() }
                }
                if let problem = store.problem { Note(problem.message, isWrong: true) }
            }
        }
        .onChange(of: chosen, initial: true) { offer(chosen) }
    }

    private func offer(_ chosen: [String]) {
        let first = KeyboardLanguage.among(Tour.languages), usual = KeyboardLanguage.all.filter { $0.pack == nil || chosen.contains($0.id) }
        for language in usual + first where !offered.contains(where: { $0.id == language.id }) { offered.append(language) }
    }
}
