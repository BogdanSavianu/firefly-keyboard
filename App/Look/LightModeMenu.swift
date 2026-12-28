import KeyboardModel
import SwiftUI

/// Another look while the phone, or the app one types in, is light.
struct LightModeMenu: View {
    @Binding var settings: KeyboardModel.Settings
    @Environment(\.unlock) private var unlock

    var body: some View {
        let worn = settings.inForce()
        Menu {
            Picker("In light mode", selection: Binding { worn.lookInLight } set: { choose($0) }) {
                Text("The same look").tag(worn.look)
                ForEach(worn.gallery.filter { $0.id != worn.look }) { style in
                    if settings.isLocked(style) { Label(style.name, systemImage: "lock.fill").tag(style.id) } else { Text(style.name).tag(style.id) }
                }
            }
        } label: {
            KeyFace(title: Text("In light mode: \(name)"), symbol: "sun.max", corner: .leads(nil))
        }
        .buttonStyle(KeyStyle())
    }

    private var name: String {
        let worn = settings.inForce()
        return worn.lookInLight == worn.look ? String(localized: "the same") : worn.style(worn.lookInLight)?.name ?? ""
    }

    private func choose(_ id: String) {
        guard let style = settings.style(id), settings.isLocked(style) else { return settings.wear(lookInLight: id) }
        unlock(.look(style)) { settings.wear(lookInLight: id) }
    }
}
