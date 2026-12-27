import KeyboardModel
import SwiftUI

/// The keyboards of this phone as its Settings list them. Emoji moves to where it should be, over and over, until it is there.
struct KeyboardOrder: View {
    var keyboards: PhoneKeyboards
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.glow) private var glow
    @State private var isMoved = false
    @State private var isShown = true

    private var isMoving: Bool { keyboards.stickers != .next }

    var body: some View {
        Display {
            list(isMoving && !isMoved ? before : keyboards.arranged.all).opacity(isShown ? 1 : 0)
        }
        .accessibilityElement()
        .accessibilityLabel(state)
        // Not an animator with delays: those catch the width too while the page slides in, and the rows stayed too wide.
        .task(id: isMoving) { await move() }
    }

    private var state: LocalizedStringKey {
        switch keyboards.stickers {
        case .next: "In the list of keyboards, Emoji comes right after Firefly."
        case .listed: "In the list of keyboards, Emoji isn’t right after Firefly yet."
        case .missing: "Emoji isn’t in the list of keyboards yet. It should come right after Firefly."
        }
    }

    /// It only ever moves the right way. Then the list fades, or it would show how to put Emoji back. With Reduce Motion it fades both ways.
    private func move() async {
        (isMoved, isShown) = (false, true)
        guard isMoving else { return }
        do {
            while true {
                try await Task.sleep(for: .seconds(1.3))
                if reducesMotion { try await fade(to: true) } else { withAnimation(.smooth(duration: 0.8)) { isMoved = true } }
                try await Task.sleep(for: .seconds(3.2))
                try await fade(to: false)
            }
        } catch {}
    }

    private func fade(to moved: Bool) async throws {
        withAnimation(.easeIn(duration: 0.3)) { isShown = false }
        try await Task.sleep(for: .seconds(0.4))
        isMoved = moved
        withAnimation(.easeOut(duration: 0.3)) { isShown = true }
    }

    /// As it is now, and with what is missing at its end, where iOS puts it.
    private var before: [PhoneKeyboards.Keyboard] {
        let arranged = keyboards.arranged.all
        return keyboards.all + arranged.filter { new in !keyboards.all.contains { $0.kind == new.kind } }
    }

    private func list(_ all: [PhoneKeyboards.Keyboard]) -> some View {
        VStack(spacing: 5) {
            ForEach(all) { keyboard in
                let matters = keyboard.kind == .firefly || keyboard.kind == .emoji
                let color = glow.glow(keyboard.kind == .firefly ? 0.3 : 0.7, .dark)
                HStack(spacing: 10) {
                    Circle().fill(matters ? color : .white.opacity(0.18)).shadow(color: matters ? color : .clear, radius: 4).frame(width: 7, height: 7)
                    Text(keyboard.name ?? String(localized: "Another keyboard"))
                        .font(.subheadline.weight(matters ? .semibold : .regular))
                        .foregroundStyle(.white.opacity(matters ? 1 : 0.5))
                    Spacer(minLength: 0)
                    Image(systemName: "line.3.horizontal").font(.footnote).foregroundStyle(.white.opacity(keyboard.kind == .emoji && isMoving ? 0.7 : 0.2))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(Color(white: matters ? 0.17 : 0.11), in: .rect(cornerRadius: 8, style: .continuous))
                // It goes over the others, or appears where it will be.
                .zIndex(keyboard.kind == .emoji ? 1 : 0)
                .opacity(keyboard.kind == .emoji && keyboards.needsOnlyEmoji && isMoving && !isMoved ? 0 : 1)
            }
        }
    }
}
