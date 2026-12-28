import KeyboardCore

extension Settings {
    /// How many times wider than high a key is drawn on the closed phone. nil if no key is called so.
    public func length(of name: String, dark: Bool) -> Double? {
        let style = style(dark: dark)
        for layer in [KeyboardLayer.letters, .numbers, .symbols] {
            let request = KeyLayoutRequest(
                layer: layer, tools: tools(in: .folded), hasNumberRow: showsNumberRow, hasNumbersOnLetters: showsNumbersOnLetters, languages: languages)
            let width = Posture.folded.usualWidth
            let metrics = Metrics(.folded, split: false, spacing: style.room, width: width, shortRows: request.shortRows)
            let keys = KeyGrid(KeyLayouts.layout(request), width: width, metrics: metrics.grid(), signature: "").rows.joined()
            guard let key = keys.first(where: { Theme.name(of: $0.key, on: layer) == name }) else { continue }
            let drawn = style.form.drawn(key.frame, metrics, narrowest: keys.map(\.frame.width).min() ?? key.frame.width)
            return drawn.width / drawn.height
        }
        return nil
    }
}
