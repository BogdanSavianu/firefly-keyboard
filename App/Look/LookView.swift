import KeyboardModel
import KeyboardViews
import SwiftUI

/// The keyboards, one beside the other like watch faces. The one in the middle is worn. Where the window is wide, they are on the left and what
/// can be done with them on the right.
struct LookView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.unlock) private var unlock
    @State private var customized: Customized?
    /// A locked look that is only looked at. The keyboard goes on wearing the one before.
    @State private var visited: String?
    @State private var trial = ""
    @State private var isSetUp = Setup.isDone
    @Environment(\.scenePhase) private var phase

    /// What is being changed, and whether it is only being made.
    private struct Customized: Identifiable {
        var style: Style
        var isNew = false
        var id: String { style.id }
    }

    @State private var size = CGSize.zero
    @Environment(\.verticalSizeClass) private var height
    @State private var scroll = ScrollPosition()
    @FocusState private var isTrying: Bool

    var body: some View {
        NavigationStack {
            let isWide = size.isWide(height)
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 14))
            ScrollView {
                VStack(spacing: 14) {
                    if !isSetUp { SetupBanner() }
                    if !model.isShared { Label("These settings can't reach the keyboard.", systemImage: "exclamationmark.triangle").font(.footnote) }
                    layout {
                        VStack(spacing: 14) {
                            LookPager(settings: seen, wear: wear)
                            LookTitle(gallery: seen.gallery, shown: shown, isLocked: isLocked)
                        }
                        .frame(maxWidth: isWide ? size.width * 0.56 : .infinity)
                        actions.frame(maxWidth: .infinity)
                    }
                }
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity)
            }
            // In the middle of an open phone, not at its top.
            .defaultScrollAnchor(isWide ? .center : .top, for: .alignment)
            .scrollDismissesKeyboard(.interactively)
            .scrollPosition($scroll)
            // iOS only brings the line of text in sight, and the keyboard would cover the lower edge of its field.
            .onScrollGeometryChange(for: CGFloat.self, of: \.contentInsets.bottom) { before, now in
                if isTrying, now > before { withAnimation { scroll.scrollTo(edge: .bottom) } }
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .background { Stage(style: shown) }
            .navigationTitle("Firefly")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New look", systemImage: "plus") {
                        if model.settings.pass.includes(.looks) { begin() } else { unlock(.ownLook, then: begin) }
                    }
                }
            }
        }
        // It is turned on in the Settings app.
        .onChange(of: phase) { isSetUp = Setup.isDone }
        .fullScreenCover(item: $customized) { CustomizeView(style: $0.style, in: model.settings, isNew: $0.isNew).unlocks() }
    }

    private var actions: some View {
        @Bindable var model = model
        return VStack(spacing: 14) {
            Plate {
                if isLocked {
                    Button { unlock(.look(shown)) { wear(shown.id) } } label: { KeyFace(title: Text("Unlock \(shown.name)"), symbol: "lock.fill", isLow: true) }
                        .buttonStyle(KeyStyle(isOn: true, share: 0.6, size: .low))
                        .wholeRow()
                } else {
                    KeyButton(title: "Customize", symbol: "paintbrush") { customized = Customized(style: shown) }.wholeRow()
                }
                LightModeMenu(settings: $model.settings)
                KeySwitch(title: "Circus", symbol: "shuffle", isOn: $model.settings.isCircus, share: 0.7)
            }
            if model.settings.isCircus { Note("Circus shows another look each time the keyboard opens.") }
            Entry {
                TextField("Try it here", text: $trial, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($isTrying)
                    .accessibilityIdentifier("try")
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 16)
    }

    /// The one in the middle, with all that was made of it.
    private var shown: Style { model.settings.style(seen.look) ?? .night }
    private var isLocked: Bool { model.settings.isLocked(shown) }

    private var seen: KeyboardModel.Settings {
        var settings = model.inForce
        if let visited, let style = settings.style(visited), settings.isLocked(style) { (settings.look, settings.lightLook) = (visited, nil) }
        return settings
    }

    private func wear(_ id: String) {
        let isLocked = model.settings.style(id).map { model.settings.isLocked($0) } ?? false
        visited = isLocked ? id : nil
        model.settings.wear(look: id)
    }

    private func begin() { customized = Customized(style: shown.copy(named: model.settings.newName(for: shown)), isNew: true) }
}
