import SwiftUI

/// Where something is written, with its name on the left where the field doesn't say it.
struct Entry<Field: View>: View {
    var title: LocalizedStringKey?
    @ViewBuilder var field: Field
    @FocusState private var isWriting: Bool
    @State private var id = UUID()

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let field = field.focused($isWriting)
        Group {
            if let title { FieldRow(title: title) { field } } else { field }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background {
            let color = scheme == .dark ? Color(red: 0.045, green: 0.05, blue: 0.06) : Color(white: 0.98)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(color.shadow(.inner(color: scheme.plastic.hollow, radius: 2.5, y: 1)))
                .shadow(color: scheme.plastic.edge, radius: 0, y: 1)
        }
        .contentShape(.rect)
        .onTapGesture { isWriting = true }
        // With some air under it, where the keyboard begins.
        .background { Color.clear.padding(.bottom, -14).id(id) }
        .preference(key: WrittenIn.self, value: isWriting ? id : nil)
    }
}

/// The entry that is being written in, for the page to keep it in sight.
struct WrittenIn: PreferenceKey {
    static var defaultValue: UUID? { nil }
    static func reduce(value: inout UUID?, nextValue: () -> UUID?) { value = value ?? nextValue() }
}
