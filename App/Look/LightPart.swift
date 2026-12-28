import KeyboardModel
import SwiftUI

/// What the light does. The keys above can be pressed to see it.
struct LightPart: View {
    @Binding var light: LightSettings
    /// How often a pale knob was touched.
    @State private var touched = 0

    var body: some View {
        Panel(title: "When you press", columns: 4) { KeyChoices(values: PressEffect.allCases, chosen: $light.press) { $0.title } }
        Panel(title: "In the background", columns: 5) { KeyChoices(values: BackgroundEffect.allCases, chosen: $light.background) { $0.title } }
        VStack(spacing: 18) {
            Panel(title: "Colors", columns: 4) {
                ForEach(Palette.allCases, id: \.self) { palette in
                    PaletteKey(palette: palette, custom: light.color, isChosen: light.palette == palette) { light.palette = palette }
                }
                if light.palette == .custom {
                    Display { ColorPicker("My color", selection: $light.color.color, supportsOpacity: false).font(.subheadline).foregroundStyle(.white) }.wholeRow()
                }
            }
            .disabled(missing != nil)
            Plate {
                Knob(title: "Strength", value: $light.strength, missing: missing, refused: refuse)
                Knob(title: "Speed", value: $light.speed, missing: missing, refused: refuse)
            }
            if let missing, touched > 0 { MissingDisplay(missing: missing, touched: touched) }
        }
        .onChange(of: missing) { touched = 0 }
    }

    /// There is no light now that they could change.
    private var missing: Missing? {
        light.isOff && light.strength > 0 ? Missing(text: "Turn on a light to change this.", symbol: .of("lightbulb")) : nil
    }

    private func refuse() { withAnimation { touched += 1 } }
}
