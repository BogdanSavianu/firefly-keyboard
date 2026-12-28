import KeyboardViews
import SwiftUI

/// A field that opens the keyboard itself, which changes while the knob beside it turns.
struct RealKeyboard: View {
    @Environment(KeyboardFlight.self) private var flight
    @Environment(KnobOpener.self) private var opener
    @Environment(SettingsModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var field = UITextField()
    @State private var isAnother = false
    @State private var isUp = false

    var body: some View {
        VStack(spacing: 8) {
            Entry { Field(field: field) { opener.close() } }
            if isAnother { Note("Hold the globe under the keys, and pick Firefly.") }
        }
        .onAppear {
            opener.closes = {
                // Nothing to shrink: iOS lets it slide out.
                if flight.isAway { flight.comeBack(with: model.inForce) { UIView.performWithoutAnimation { _ = field.resignFirstResponder() } } } else { field.resignFirstResponder() }
            }
        }
        .task {
            // The small one is where the real one comes, so nothing has to slide.
            let isThere = !reducesMotion ? await flight.leave(with: model.inForce) : false
            // Somebody may have closed it on its way.
            guard !opener.isClosing, opener.open != nil else { return }
            if isThere { UIView.performWithoutAnimation { _ = field.becomeFirstResponder() } } else { field.becomeFirstResponder() }
            let isOurs = await Setup.waitForFirefly {
                guard isUp else { return }
                flight.land()
                withAnimation(.smooth(duration: 0.3)) { isAnother = true }
            }
            guard isOurs else { return }
            withAnimation(.smooth(duration: 0.3)) { isAnother = false }
            // It answers before it is drawn.
            repeat { guard (try? await Task.sleep(for: .seconds(0.2))) != nil else { return } } while !isUp
            flight.land()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidChangeFrameNotification)) {
            // Until a keyboard is drawn there is only a strip of gray.
            isUp = ($0.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .zero).height > 120
        }
        .onChange(of: model.inForce) { flight.follow($1) }
    }

    /// SwiftUI's own always lets the keyboard slide in.
    private struct Field: UIViewRepresentable {
        var field: UITextField
        /// By the keyboard's own key for that.
        var closed: () -> Void

        func makeCoordinator() -> Watch { Watch() }

        func makeUIView(context: Context) -> UITextField {
            field.placeholder = String(localized: "Try it here")
            field.textContentType = .practice
            // The small keyboard has small letters too.
            field.autocapitalizationType = .none
            field.font = .preferredFont(forTextStyle: .subheadline)
            field.adjustsFontForContentSizeCategory = true
            field.delegate = context.coordinator
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            return field
        }

        /// One line. It took all the height there was.
        func sizeThatFits(_ proposal: ProposedViewSize, uiView field: UITextField, context: Context) -> CGSize? {
            CGSize(width: proposal.replacingUnspecifiedDimensions().width, height: field.intrinsicContentSize.height)
        }

        func updateUIView(_ field: UITextField, context: Context) { context.coordinator.closed = closed }
    }

    private final class Watch: NSObject, UITextFieldDelegate {
        var closed: () -> Void = {}
        func textFieldDidEndEditing(_ field: UITextField) { closed() }
    }
}
