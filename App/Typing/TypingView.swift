import KeyboardCore
import KeyboardModel
import KeyboardViews
import SwiftUI

/// How it types. Each key of the keyboard shows what it does, and opens it when it is tapped. All settings follow, as keys and knobs.
struct TypingView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var chosen: String?
    @State private var edited: KeyEdit?
    @State private var showsGlobe = true
    @State private var hasStickers = Setup.keyboards.stickers == .next
    @Environment(\.scenePhase) private var phase
    @Environment(\.folds) private var folds

    var body: some View {
        let uses = model.settings.keyUses
        // It is gone with its row.
        let shown = chosen.flatMap { uses[$0] == nil ? nil : $0 }
        NavigationStack {
            KeyboardPage { isBeside in
                VStack(spacing: 14) {
                    KeyboardPreview(
                        settings: model.inForce, showsBar: true, words: words, showsGlobe: showsGlobe, picking: .init(chosen: shown, uses: uses)
                    ) { key, _ in choose(key == shown ? nil : key) }
                    .growsIntoTheRealOne(words: words)
                    // Beside the settings its place stays, so that the keyboard does too.
                    if isBeside || shown == nil {
                        Text("Tap a key to see and change what it does.")
                            .font(.footnote)
                            .foregroundStyle(Color.secondary)
                            .textCase(nil)
                            .multilineTextAlignment(.center)
                            .opacity(shown == nil ? 1 : 0)
                            .accessibilityHidden(shown != nil)
                    }
                }
            } settings: { keyboard in
                Panels {
                    keyboard.keyboard
                    if let shown, let use = uses[shown] {
                        KeyCard(key: shown, uses: use) { edited = $0 } close: { choose(nil) }
                    }
                    Plate {
                        KeyLink(title: "Languages", symbol: "globe", value: languages, isLow: true) { LanguagesView() }.wholeRow()
                        KeyLink(title: "Shortcuts", symbol: "text.insert", value: model.settings.shortcuts.count.formatted()) { ShortcutsView() }
                        KeyLink(title: "Hotkeys", symbol: "command", value: model.settings.hotkeys.count.formatted()) { HotkeysView() }
                        KeyLink(
                            title: "Clipboard history", symbol: "clipboard",
                            value: model.settings.clipboard.isOn ? String(localized: "On") : String(localized: "Off"), isLow: true) { ClipboardView() }.wholeRow()
                        KeyLink(title: "Dictation", symbol: "mic", value: dictation, isLow: true) { DictationView() }.wholeRow()
                        KeyLink(title: "Stickers", symbol: "face.smiling", value: stickers, isLow: true) { StickersView() }.wholeRow()
                    }
                    RowsSection()
                    TextSection()
                    if folds { KeysSection() }
                    FeelSection()
                }
            }
            .onStage()
            .navigationTitle("Typing")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $edited) { edit in
                Group {
                    switch edit {
                    case .hotkey(let key): HotkeyEditor(key: key)
                    case .shortcut(let old): ShortcutEditor(old: old)
                    case .newShortcut(let beginning): ShortcutEditor(beginning: beginning)
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .task { showsGlobe = Kept.health.read()?.showsGlobe ?? true }
            .onChange(of: phase) { hasStickers = Setup.keyboards.stickers == .next }
        }
    }

    private func choose(_ key: String?) { withAnimation(reducesMotion ? nil : .smooth(duration: 0.3)) { chosen = key } }

    private var languages: String { model.settings.languages.compactMap { KeyboardLanguage.named($0)?.name }.joined(separator: ", ") }

    private var dictation: String {
        let isShown = model.settings.showsMicrophone && (SpeechModel.isHere || model.inForce.speechService != .phone && ServiceKey.read() != nil)
        return isShown ? String(localized: "On") : String(localized: "Off")
    }

    private var stickers: String { hasStickers ? String(localized: "On") : String(localized: "Set up") }

    /// What autocorrect does, in the bar.
    private var words: [Suggestion] {
        [Suggestion("teh", .literal), Suggestion("the", model.settings.corrects ? .correction : .candidate), Suggestion("then", .candidate)]
    }
}
