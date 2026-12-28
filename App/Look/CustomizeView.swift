import KeyboardModel
import KeyboardViews
import SwiftUI

/// One look, changed part by part under the keyboard itself. Nothing is kept until Done.
struct CustomizeView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var style: Style
    @State private var part: Style.Part
    /// The look whose artisans are on every one, this one too.
    @State private var source: String?
    /// The same and its artisans, when that was switched off in here.
    @State private var paused: (source: String, artisans: [String: Artisan])?
    @State private var target = ColorTarget.letters
    /// The key that gets an artisan.
    @State private var place: String?
    @State private var size = CGSize.zero
    @Environment(\.verticalSizeClass) private var height
    @State private var asks: Question?
    @State private var newName = ""
    private let before: (style: Style, source: String?)
    /// Its own artisans, while it has those of another look on.
    private let own: [String: Artisan]
    private let isNew: Bool

    private enum Question { case discard, reset, delete, rename }

    init(style: Style, in settings: KeyboardModel.Settings, isNew: Bool = false, part: Style.Part = .colors) {
        (before, own, self.isNew) = ((settings.dressed(style), settings.artisansFrom), style.artisans, isNew)
        (_style, _part, _source) = (State(initialValue: before.style), State(initialValue: part), State(initialValue: before.source))
    }

    var body: some View {
        NavigationStack {
            // Side by side where there is room, as on the open phone.
            let isWide = size.isWide(height)
            let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 20)) : AnyLayout(VStackLayout(spacing: 12))
            layout {
                KeyboardPreview(
                    settings: settings, showsBar: true, highest: isWide ? .infinity : size.height * 0.52, picking: picking, picked: pick)
                    .frame(maxWidth: isWide ? size.width * 0.56 : .infinity)
                    .padding(isWide ? .leading : .horizontal, isWide ? 20 : 8)
                VStack(spacing: 12) {
                    Plate(columns: style.parts.count) { KeyChoices(values: style.parts, chosen: $part) { $0.title } }
                        .padding(.horizontal, 16)
                        // They don't scroll: larger, they left no room for the rest.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            switch part {
                            case .housing: HousingPart(style: $style)
                            case .keys: KeysPart(style: $style)
                            case .colors: ColorsPart(style: $style, target: $target)
                            case .artisans:
                                ArtisansPart(
                                    style: $style, place: place, length: place.flatMap { settings.length(of: $0, dark: true) } ?? 1, isLocked: !model.settings.pass.includes(.looks),
                                    isShared: isShared, canShare: !style.artisans.isEmpty || source != nil || paused != nil, gallery: model.settings.gallery)
                            case .light: LightPart(light: $style.light)
                            }
                            if !style.isOriginal(part), partsToReset.contains(part) {
                                Button("Reset \(part.title.lowercased())") { withAnimation { style.reset(part) } }
                                    .buttonStyle(SmallKeyStyle())
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        // Inside: the light around a key reaches over its edge, and was cut off.
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .padding(.bottom, 16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .opensKnobs()
                    // Each part begins at its top.
                    .id(part)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 4)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .background { Stage(style: style) }
            .environment(\.glow, style.light)
            .navigationTitle(style.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { if isChanged { asks = .discard } else { dismiss() } }
                        .confirmationDialog("Discard your changes?", isPresented: asking(.discard), titleVisibility: .visible) {
                            Button("Discard", role: .destructive) { dismiss() }
                        }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark", action: finish) }
                ToolbarItem(placement: .secondaryAction) {
                    if style.isOwn {
                        Button("Rename", systemImage: "pencil") { (newName, asks) = (style.name, .rename) }
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Reset look", systemImage: "arrow.counterclockwise") { asks = .reset }
                        .disabled(partsToReset.allSatisfy(style.isOriginal))
                }
                ToolbarItem(placement: .secondaryAction) {
                    if style.isOwn, !isNew {
                        Button("Delete look", systemImage: "trash", role: .destructive) { asks = .delete }
                    }
                }
            }
            .confirmationDialog("Reset the whole look?", isPresented: asking(.reset), titleVisibility: .visible) {
                Button("Reset", role: .destructive) { withAnimation { reset() } }
            }
            .confirmationDialog("Delete \(before.style.name)?", isPresented: asking(.delete), titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    model.settings.remove(before.style.id)
                    dismiss()
                }
            } message: {
                if before.source == before.style.id { Text("Its artisan keys are on every keyboard, and go too.") }
            }
            .alert("Name", isPresented: asking(.rename)) {
                TextField("Name", text: $newName)
                Button("Rename") {
                    let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { style.name = String(name.prefix(24)) }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var isChanged: Bool { isNew || style != before.style || source != before.source }

    private func finish() {
        model.settings.keep(style, artisansFrom: source)
        if isNew { model.settings.wear(look: style.id) }
        dismiss()
    }

    private func reset() {
        for part in partsToReset { style.reset(part) }
        if !style.parts.contains(part) { part = .colors }
    }

    /// Artisans that are on every look aren't a part of this one: they would be gone from the look that lends them, too.
    private var partsToReset: [Style.Part] { Style.Part.allCases.filter { $0 != .artisans || source == nil } }

    /// Switched on, what is seen here is on every look. Switched off, each has its own again.
    private var isShared: Binding<Bool> {
        Binding { source != nil } set: { isOn in
            guard isOn != (source != nil) else { return }
            if !isOn {
                if let source, source != style.id { (paused, style.artisans) = ((source, style.artisans), own) }
                source = nil
            } else if style.artisans.isEmpty, let paused {
                // It has none to share: those of before come back.
                (source, style.artisans) = paused
            } else {
                source = style.id
            }
        }
    }

    private func asking(_ question: Question) -> Binding<Bool> {
        Binding { asks == question } set: { if !$0, asks == question { asks = nil } }
    }

    // MARK: The keyboard on top

    /// As it will be, whichever look is worn now.
    private var settings: KeyboardModel.Settings {
        var settings = model.settings
        settings.keep(style, artisansFrom: source)
        (settings.look, settings.lightLook) = (style.id, nil)
        return settings.inForce()
    }

    private var picking: KeyboardView.Picking? {
        switch part {
        case .colors: .init(chosen: target.key)
        case .artisans: .init(allBut: Artisan.refused, chosen: place)
        // Its keys are pressed, to see the light.
        default: nil
        }
    }

    private func pick(_ key: String, at place: CGPoint) {
        if part != .artisans { target = .key(key, at: place) }
        // It stays chosen when one goes on to the artisans.
        if !Artisan.refused.contains(key) { self.place = key }
    }
}
