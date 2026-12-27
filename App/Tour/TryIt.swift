import KeyboardModel
import KeyboardViews
import SwiftUI

/// The keyboard itself, with a few small things to do in it. First it has to be the one that is open.
struct TryIt: View {
    @Environment(SettingsModel.self) private var model
    @State private var practice = Practice(KeyboardModel.Settings())
    @State private var isOurs = Kept.health.written != nil
    /// Somebody went on without an answer.
    @State private var isSaid = false
    @State private var chosen: Practice.Part?
    @State private var text = ""
    @State private var selection: TextSelection?
    @FocusState private var isWriting: Bool
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        let part = chosen ?? practice.next
        TourPage(
            title: isOurs ? "Try it" : "Switch to Firefly", next: isOurs && part != nil ? "Skip" : "Next", isLater: isOurs && part != nil, isLit: isOurs,
            isWritten: true, goOn: isOurs ? nil : { isSaid = true; show() }
        ) {
            // What to do and where come first: under them is the keyboard, and on a turned phone nothing else has room.
            ZStack(alignment: .topLeading) {
                // From a short sentence to a long one the field stays in its place.
                if height != .compact { Text(verbatim: " \n ").hidden() }
                Text(!isOurs ? "Hold the globe under the keys, and pick Firefly." : part.map(says) ?? "That’s it. You’re ready.").contentTransition(.opacity)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.top, height == .compact ? 0 : -10)
            Entry {
                TextField("Write here", text: $text, selection: $selection, axis: .vertical)
                    .lineLimit(1...2)
                    .textContentType(.practice)
                    .focused($isWriting)
                    .accessibilityIdentifier("practice")
            }
            if isOurs { tasks(part) } else { GlobePicture(keyboards: Setup.keyboards) }
        }
        .onAppear { practice = Practice(model.settings) }
        .onChange(of: Written(text: text, caret: caret)) { _, now in
            guard isOurs else { return }
            withAnimation(.smooth(duration: 0.25)) {
                practice.changed(now.text, caret: now.caret)
                if let chosen, practice.done.contains(chosen) { self.chosen = nil }
            }
        }
        .sensoryFeedback(.success, trigger: practice.done.count) { $1 > $0 }
        .task {
            // Once the page stands still.
            try? await Task.sleep(for: .seconds(0.5))
            isWriting = true
            await ask()
        }
    }

    private struct Written: Equatable {
        var text: String
        var caret: String.Index?
    }

    /// It may still be that of a text from before. Nobody may ask where in this one it is: Swift ends the app for that.
    private var caret: String.Index? {
        guard case .selection(let range)? = selection?.indices, range.isEmpty else { return nil }
        return range.lowerBound
    }

    private func show() { withAnimation(.smooth(duration: 0.3)) { isOurs = true } }

    /// iOS doesn't tell an app which keyboard is open, but ours answers.
    private func ask() async {
        var asked = 0
        var isHere = false
        Announcement.here.listen { isHere = true }
        defer { Announcement.here.listen {} }
        while !Task.isCancelled, !isHere {
            Announcement.isAnybodyThere.post()
            try? await Task.sleep(for: .seconds(0.4))
            asked += 1
            // It was open before, but another one came up now.
            if !isHere, asked >= 5, isOurs, !isSaid, practice.done.isEmpty { withAnimation(.smooth(duration: 0.3)) { isOurs = false } }
        }
        if isHere { show() }
    }

    // MARK: What to do

    private func tasks(_ part: Practice.Part?) -> some View {
        Plate(columns: practice.parts.count) {
            ForEach(Array(practice.parts.enumerated()), id: \.element) { place, one in
                Button { chosen = one } label: { sign(one) }
                    .buttonStyle(KeyStyle(isOn: one == part, share: Double(place) / Double(max(practice.parts.count - 1, 1)), size: .small))
                    .accessibilityLabel(says(one))
                    .accessibilityValue(practice.done.contains(one) ? "Done" : "")
                    .accessibilityAddTraits(one == part ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private func sign(_ part: Practice.Part) -> some View {
        if practice.done.contains(part) {
            Image(systemName: "checkmark").font(.subheadline.weight(.bold)).foregroundStyle(.green)
        } else {
            Group {
                switch part {
                case .correction: Text(verbatim: practice.example?.corrected ?? "")
                case .takingBack: Image(systemName: "delete.left")
                case .cursor: Image(systemName: "space")
                case .number: Text(verbatim: "123")
                }
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private func says(_ part: Practice.Part) -> LocalizedStringKey {
        switch part {
        case .correction: "Write “\(practice.example?.text ?? "")” and a space. Firefly corrects it."
        case .takingBack: "Not what you meant? Tap delete once, right after it."
        case .cursor: "Hold the space bar, then slide to move the cursor."
        case .number: "Pull a letter of the top row down for its number."
        }
    }
}
