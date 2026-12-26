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
                        let isOn = chosen.contains(language.id)
                        Button { toggle(language, in: chosen) } label: {
                            KeyFace(title: Text(verbatim: language.name), symbol: nil, corner: .light(isOn: isOn, share: share(place, of: here.count)))
                        }
                        .buttonStyle(KeyStyle(isOn: isOn, share: share(place, of: here.count)))
                        // One always stays on, and shows that it is.
                        .allowsHitTesting(!isOn || chosen.count > 1)
                        .disabled(!isOn && chosen.count >= KeyboardLanguage.mostAtOnce)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                if let problem = store.problem { Note(message(problem), isWrong: true) }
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
                                Text(size(language)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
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
                        ForEach(others) { language in
                            let share = store.downloading[language.id]
                            Button { share == nil ? store.download(language, model) : store.cancel(language) } label: {
                                DownloadFace(name: language.name, size: size(language), share: share)
                            }
                            .buttonStyle(KeyStyle())
                            .accessibilityLabel(share == nil ? "Download \(language.name), \(size(language))" : "Stop downloading \(language.name)")
                            .accessibilityValue(share.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "")
                        }
                    }
                    Note("They come from this app’s page on GitHub. The keyboard itself never goes online.")
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: here.count)
        .onStage()
        .navigationTitle("Languages")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func share(_ place: Int, of count: Int) -> Double { count < 2 ? 0.5 : Double(place) / Double(count - 1) }
    private func size(_ language: KeyboardLanguage) -> String { Int64(language.pack?.bytes ?? 0).formatted(.byteCount(style: .file)) }

    private func toggle(_ language: KeyboardLanguage, in chosen: [String]) {
        guard chosen != [language.id] else { return }
        store.use(chosen.contains(language.id) ? chosen.filter { $0 != language.id } : chosen + [language.id], model)
    }

    private func message(_ problem: LanguageStore.Problem) -> LocalizedStringKey {
        switch problem {
        case .noConnection: "It couldn’t be downloaded. Check the connection and try again."
        case .damaged: "The download is damaged. Remove it and try again."
        case .noSpace: "There isn’t enough space on this iPhone."
        case .noFolder: "The app can’t reach the keyboard’s folder. Install it again."
        }
    }
}

/// A language that can be downloaded: its size, and while it comes, how much of it is here.
private struct DownloadFace: View {
    var name: String
    var size: String
    var share: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Image(systemName: share == nil ? "arrow.down.circle" : "stop.circle").font(.system(size: 17, weight: .medium))
                Spacer(minLength: 0)
                Text(share.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? size)
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(verbatim: name).font(.subheadline.weight(.medium))
        }
        .overlay(alignment: .bottom) {
            if let share { ProgressView(value: share).offset(y: 7).accessibilityHidden(true) }
        }
    }
}
