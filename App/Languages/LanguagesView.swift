import KeyboardModel
import SwiftUI

/// Which languages the keyboard knows, one or two at a time, and where to get more.
struct LanguagesView: View {
    @Environment(SettingsModel.self) private var model
    @State private var store = LanguageStore.shared

    var body: some View {
        let chosen = store.wanted ?? model.settings.languages
        // One that was chosen may still have to come: on a new phone, or after an update.
        let here = KeyboardLanguage.all.filter { store.isHere($0) || chosen.contains($0.id) }, others = KeyboardLanguage.all.filter { !store.isHere($0) }
        Panels {
            VStack(spacing: 8) {
                Panel(title: "Type in") {
                    ForEach(Array(here.enumerated()), id: \.element.id) { place, language in
                        LanguageKey(language: language, share: here.count < 2 ? 0.5 : Double(place) / Double(here.count - 1))
                    }
                }
                if let problem = store.problem { Note(problem.message, isWrong: true) }
                else if store.isPreparing { Note("Getting the words ready…") }
                else { Note(chosen.count < KeyboardLanguage.mostAtOnce ? "Up to two at a time. You can mix them in one sentence." : "Two at a time. Turn one off to use another.") }
            }
            let removable = here.filter { $0.pack != nil && store.isHere($0) }
            if !removable.isEmpty {
                Panel(title: "Downloaded", columns: 1) {
                    ForEach(removable) { language in
                        Display {
                            HStack(spacing: 12) {
                                Text(verbatim: language.name).font(.subheadline)
                                Spacer(minLength: 0)
                                Text(language.size).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                                Button("Remove \(language.name)", systemImage: "trash") { withAnimation { store.remove(language, model) } }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(SmallKeyStyle())
                            }
                        }
                    }
                }
            }
            if !others.isEmpty {
                VStack(spacing: 8) {
                    Panel(title: "More languages") {
                        ForEach(others) { LanguageKey(language: $0, share: 0.5) }
                    }
                    Note("They come from this app’s page on GitHub.")
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: here.count)
        .onStage()
        .navigationTitle("Languages")
        .navigationBarTitleDisplayMode(.inline)
    }

}
