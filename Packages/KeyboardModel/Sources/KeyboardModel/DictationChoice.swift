/// What the blocks that move while one speaks look like.
public struct DictationChoice: Codable, Hashable, Sendable {
    public enum Colors: String, Codable, CaseIterable, Sendable {
        /// As the keyboard's light, and as the letters where that is off.
        case light
        /// Black, or white on a dark keyboard, where black can't be seen.
        case letters
        case palette

        public var title: String {
            switch self {
            case .light: "Follow the keyboard light"
            case .letters: "Black"
            case .palette: "Custom"
            }
        }
    }

    public var colors = Colors.light
    public var palette = Palette.spectrum
    public var color = LightSettings().color

    public init() {}

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = DictationChoice()
        colors = (try? values.decodeIfPresent(Colors.self, forKey: .colors)) ?? standard.colors
        palette = (try? values.decodeIfPresent(Palette.self, forKey: .palette)) ?? standard.palette
        color = (try? values.decodeIfPresent(Tint.self, forKey: .color)) ?? standard.color
    }

    /// The colors from left to right. None is the letters' own.
    public func stops(in light: LightSettings) -> [Tint] {
        switch colors {
        case .light: light.isOff ? [] : light.palette.stops(custom: light.color)
        case .letters: []
        case .palette: palette.stops(custom: color)
        }
    }
}

extension Settings {
    /// Somewhere on the keyboard, in the dark or in the light.
    public var showsMicrophone: Bool {
        showsTools && tools.contains(.dictation) || suggests && [true, false].contains { style(dark: $0).beside == .microphone }
    }

    /// In the looks that are worn, in place of a knob.
    public mutating func putMicrophone(besideWords isOn: Bool) {
        let worn = inForce()
        for id in Set([worn.look, worn.lookInLight]) {
            guard var style = style(id), isOn || style.beside == .microphone else { continue }
            style.beside = isOn ? .microphone : .nothing
            keep(style)
        }
        if isOn { suggests = true }
    }

    /// The first of the action keys. Where all have their place, the last one makes room.
    public mutating func putMicrophone(onTool isOn: Bool) {
        tools.removeAll { $0 == .dictation }
        guard isOn else { return }
        showsTools = true
        tools = [.dictation] + tools.prefix(KeyTool.most - 1)
    }
}
