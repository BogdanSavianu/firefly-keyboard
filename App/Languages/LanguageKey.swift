import KeyboardModel
import SwiftUI

/// A language, which is on or off. One that isn't here yet is downloaded first.
struct LanguageKey: View {
    var language: KeyboardLanguage
    /// Where its color is among those of the look, 0 to 1.
    var share: Double
    /// Whether it is on as soon as it was downloaded, if there is room for it.
    var choosesWhenHere = false
    var isLow = false
    @Environment(SettingsModel.self) private var model
    private let store = LanguageStore.shared

    var body: some View {
        let chosen = store.wanted ?? model.settings.languages
        let isOn = chosen.contains(language.id)
        Group {
            // One that was chosen may still have to come: on a new phone, or after an update.
            if store.isHere(language) || isOn {
                Button { toggle(in: chosen) } label: {
                    KeyFace(title: Text(verbatim: language.name), symbol: nil, corner: .light(isOn: isOn, share: share), isLow: isLow)
                }
                .buttonStyle(KeyStyle(isOn: isOn, share: share, size: isLow ? .low : .usual))
                // One always stays on, and shows that it is.
                .allowsHitTesting(!isOn || chosen.count > 1)
                .disabled(!isOn && chosen.count >= KeyboardLanguage.mostAtOnce)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            } else {
                let arrived = store.downloading[language.id]
                Button { arrived == nil ? store.download(language, model, uses: choosesWhenHere) : store.cancel(language) } label: {
                    DownloadFace(name: language.name, size: language.size, share: arrived, isLow: isLow)
                }
                .buttonStyle(KeyStyle(size: isLow ? .low : .usual))
                // It would come and then stay off.
                .disabled(choosesWhenHere && arrived == nil && chosen.count >= KeyboardLanguage.mostAtOnce)
                .accessibilityLabel(arrived == nil ? "Download \(language.name), \(language.size)" : "Stop downloading \(language.name)")
                .accessibilityValue(arrived.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "")
            }
        }
    }

    private func toggle(in chosen: [String]) {
        guard chosen != [language.id] else { return }
        store.use(chosen.contains(language.id) ? chosen.filter { $0 != language.id } : chosen + [language.id], model)
    }
}

extension KeyboardLanguage {
    /// Of its download.
    var size: String { Int64(pack?.bytes ?? 0).formatted(.byteCount(style: .file)) }
}

extension LanguageStore.Problem {
    var message: LocalizedStringKey {
        switch self {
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
    var isLow: Bool

    var body: some View {
        Group {
            if isLow {
                HStack(spacing: 11) {
                    title
                    Spacer(minLength: 0)
                    amount
                    sign
                }
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        sign
                        Spacer(minLength: 0)
                        amount
                    }
                    Spacer(minLength: 0)
                    title
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let share { ProgressView(value: share).offset(y: 7).accessibilityHidden(true) }
        }
    }

    private var title: some View { Text(verbatim: name).font(.subheadline.weight(.medium)) }
    private var sign: some View { Image(systemName: share == nil ? "arrow.down.circle" : "stop.circle").font(.system(size: 17, weight: .medium)) }
    private var amount: some View {
        Text(share.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? size).font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary)
    }
}
