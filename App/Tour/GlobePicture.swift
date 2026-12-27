import KeyboardModel
import SwiftUI

/// What iOS shows over the globe while it is held: the keyboards of this phone, with ours among them.
struct GlobePicture: View {
    var keyboards: PhoneKeyboards
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.glow) private var glow
    @State private var stage = Stage.resting

    private enum Stage { case resting, held, picked }

    var body: some View {
        let light = glow.glow(0.3, .dark)
        Plate(columns: 1) {
            Display {
                HStack(alignment: .bottom, spacing: 12) {
                    Image(systemName: "globe")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(stage == .resting ? 0.6 : 1))
                        .padding(8)
                        .background(.white.opacity(stage == .resting ? 0 : 0.2), in: .circle)
                    VStack(spacing: 3) {
                        ForEach(shown) { keyboard in
                            let isPicked = keyboard.kind == .firefly && stage == .picked
                            Text(keyboard.name ?? String(localized: "Another keyboard"))
                                .font(.footnote.weight(keyboard.kind == .firefly ? .semibold : .regular))
                                .foregroundStyle(.white.opacity(keyboard.kind == .firefly ? 1 : 0.5))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(isPicked ? light.opacity(0.35) : Color(white: 0.13), in: .rect(cornerRadius: 7, style: .continuous))
                        }
                    }
                    .opacity(stage == .resting ? 0 : 1)
                    .scaleEffect(stage == .resting && !reducesMotion ? 0.9 : 1, anchor: .bottomLeading)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Hold the globe. In the list over it, pick Firefly.")
        .task { await play() }
    }

    /// Ours and its neighbors: the list may be long, and the keyboard takes most of the page.
    private var shown: [PhoneKeyboards.Keyboard] {
        let all = keyboards.hasFirefly ? keyboards.all : keyboards.arranged.all
        let ours = all.firstIndex { $0.kind == .firefly } ?? 0
        let first = max(min(ours - 1, all.count - 3), 0)
        return Array(all[first..<min(first + 3, all.count)])
    }

    private func play() async {
        do {
            while true {
                for (next, rest) in [(Stage.held, 1.0), (.picked, 1.2), (.resting, 1.8)] {
                    try await Task.sleep(for: .seconds(rest))
                    withAnimation(.smooth(duration: 0.3)) { stage = next }
                }
            }
        } catch {}
    }
}
