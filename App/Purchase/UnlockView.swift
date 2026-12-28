import KeyboardModel
import KeyboardViews
import SwiftUI

/// Where something that is locked can be bought: the thing itself on top, as one would have it, and what else comes with it.
struct UnlockView: View {
    var what: Wish.What
    var bought: () -> Void
    @Environment(SettingsModel.self) private var model
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var turn = 0
    @State private var offer = Shop.Offer.year
    @State private var isDone = false
    @State private var height = 0.0

    var body: some View {
        let style = shown
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    keyboard(style)
                    VStack(spacing: 6) {
                        Text(isDone ? "It’s all yours" : title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                        Text(isDone ? "Everything is unlocked." : hint).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
                    if isCloud { cloud } else { looks }
                }
                .frame(maxWidth: 520)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height = max(height, $0) }
            .safeAreaBar(edge: .bottom) { if !isDone { bar } }
            .background { Stage(style: style) }
            .environment(\.glow, style.light)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark", role: .close) { dismiss() } }
            }
        }
        .buys(finish)
        .sensoryFeedback(.success, trigger: isDone)
        .onAppear { shop.forgetAnswer() }
        .task {
            // One look after the other, where none was asked for.
            while !reducesMotion, looksToShow.count > 1, (try? await Task.sleep(for: .seconds(3.6))) != nil { withAnimation(.smooth(duration: 0.6)) { turn += 1 } }
        }
    }

    private func finish() {
        bought()
        withAnimation(.smooth(duration: 0.35)) { isDone = true }
        Task {
            try? await Task.sleep(for: .seconds(1.7))
            dismiss()
        }
    }

    // MARK: What it is

    private var isCloud: Bool { if case .cloud = what { true } else { false } }

    private var title: LocalizedStringKey {
        switch what {
        case .looks: "Unlock every look"
        case .look(let style): "Unlock \(style.name)"
        case .artisan: "Unlock artisan keys"
        case .ownLook: "Make your own looks"
        case .cloud: "Unlock cloud dictation"
        case .ended: "Your \(Pass.freeDays) free days are over"
        }
    }

    private var hint: LocalizedStringKey {
        switch what {
        case .looks: "One payment, and they are yours."
        case .look: "Every other look comes with it."
        case .artisan: "Every look comes with them."
        case .ownLook: "Every look and artisan key comes with them."
        case .cloud: "You talk. It writes clean text."
        case .ended: "What you made is kept, and comes back when you unlock it."
        }
    }

    private var looksToShow: [Style] {
        switch what {
        case .look(let style): [model.settings.dressed(style)]
        case .artisan(let style): [style]
        case .cloud: [model.settings.inForce().style(dark: true)]
        case .ended where isMissed(mine): [mine]
        case .looks, .ownLook, .ended: Style.made.filter(\.isPaid).map { made in model.settings.dressed(model.settings.style(made.id) ?? made) }
        }
    }

    private var mine: Style { model.settings.dressed(model.settings.style(model.settings.look) ?? .night) }
    /// Asked of the look and not of what is locked now: it stays in the picture when it was bought.
    private func isMissed(_ style: Style) -> Bool { style.isPaid || !style.artisans.isEmpty }

    private var shown: Style { looksToShow[turn % looksToShow.count] }

    private func keyboard(_ style: Style) -> some View {
        KeyboardPreview(settings: wearing(style), showsBar: true, isCut: isCloud, isListening: isCloud, plays: !reducesMotion && !isCloud, highest: max(height * 0.42, 150))
            .allowsHitTesting(!isCloud)
            .id(style.id)
            .transition(.opacity)
            .padding(.top, 4)
    }

    private func wearing(_ style: Style) -> KeyboardModel.Settings {
        var settings = model.settings
        settings.keep(style)
        (settings.look, settings.lightLook) = (style.id, nil)
        if isCloud { settings.suggests = true }
        return settings
    }

    // MARK: What comes with it

    private var looks: some View {
        Plate(columns: 3) {
            Included(title: "\(Style.made.count(where: \.isPaid)) more looks") {
                ForEach(Style.made.filter(\.isPaid)) { KeyPicture(style: $0) }
            }
            Included(title: "\(Artisan.allCases.count) artisan keys") {
                ForEach([Artisan.koi, .tabby, .donut]) { ArtisanImage(artisan: $0) }
            }
            Included(title: "Looks of your own") {
                ForEach(OwnLook.examples) { KeyPicture(style: $0) }
            }
        }
    }

    @ViewBuilder private var cloud: some View {
        Plate(columns: 1) {
            Display {
                Label("More accurate than on the phone", systemImage: "checkmark.seal")
                Label("Leaves out “um” and slips", systemImage: "wand.and.sparkles")
                Label("Every look and artisan key", systemImage: "paintpalette")
            }
            .font(.subheadline.weight(.medium))
            .labelStyle(Listed())
        }
        if !isDone {
            Plate {
                KeyChoices(values: [Shop.Offer.year, .month], chosen: $offer) { $0 == .year ? "\($0.price) a year" : "\($0.price) a month" }
            }
        }
    }

    // MARK: Buying

    private var bar: some View {
        VStack(spacing: 10) {
            if let answer = shop.answer { Note(answer.text, isWrong: answer == .failed) }
            Button { shop.ask(for: isCloud ? offer : .looks) } label: {
                Text(shop.isBusy ? "One moment…" : key).font(.headline).contentTransition(.opacity).frame(maxWidth: .infinity)
            }
            .buttonStyle(KeyStyle(isOn: true, share: 0.6, size: .low))
            .fixedSize(horizontal: false, vertical: true)
            .sunken()
            .disabled(shop.isBusy)
            HStack {
                Text(isCloud ? "Renews until you cancel. Your voice goes to ElevenLabs." : "One payment, no subscription.")
                Spacer(minLength: 12)
                Button("Restore") { Task { await shop.restore(model) } }.disabled(shop.isBusy).foregroundStyle(.primary).accessibilityLabel("Restore purchases")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
    }

    private var key: LocalizedStringKey { isCloud ? "Subscribe for \(offer.price)" : "Unlock for \(Shop.Offer.looks.price)" }
}

/// One of the things that come with a purchase, with a few of its keys.
private struct Included<Pictures: View>: View {
    var title: LocalizedStringKey
    @ViewBuilder var pictures: Pictures

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: -9) { pictures }.frame(height: 46).accessibilityHidden(true)
            Text(title).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct KeyPicture: View {
    var style: Style
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let picture = LookPicture.key(style.alwaysCapitals ? "A" : "a", in: style.seen(inDark: scheme == .dark), height: 54, scale: scale) {
            Image(uiImage: picture).resizable().scaledToFit().shadow(color: .black.opacity(0.35), radius: 2, y: 1)
        }
    }
}

private struct ArtisanImage: View {
    var artisan: Artisan

    var body: some View {
        // As a letter, like the keys beside it. The picture has room around it for its shadow.
        if let picture = LookPicture.artisan(artisan, ratio: 0.83) { Image(uiImage: picture).resizable().scaledToFill().frame(width: 38, height: 46).scaleEffect(1.16) }
    }
}

/// A few keys nobody has, for what one could make.
private enum OwnLook {
    private static let made: [(UInt32, UInt32, KeyForm)] = [(0x7BE0C3, 0x0B3B30, .round), (0x5B4BE1, 0xFFFFFF, .sculpted), (0xFF8A5C, 0x3D1606, .flat)]
    static let examples: [Style] = made.map { cap, legend, form in
        var style = Style.gelato.copy(named: "")
        (style.paint, style.form, style.letters) = (nil, form, KeyColors(cap: Tint(cap), legend: Tint(legend)))
        return style
    }
}

private struct Listed: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 11) {
            configuration.icon.frame(width: 24)
            configuration.title
        }
        .foregroundStyle(.white)
    }
}
