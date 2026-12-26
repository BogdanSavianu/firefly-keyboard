/// The letters a key holds under it, the one a hold types first.
///
/// Those are the letters of the languages one types in: in Romanian ă and â on a, î, ș and ț, with a comma below, never a cedilla. The plain
/// letter follows. On every other key the plain one is first, so a slow thumb types what it would have typed quickly. The rest is in the order
/// of Hex's Romanian keyboard, which has the same letters as Apple's.
public enum Accents {
    public static func held(by character: String, in languages: [String] = KeyboardLanguage.builtIn) -> [String] {
        let held = all[character]?.split(separator: " ").map(String.init) ?? [], first = KeyboardLanguage.first(under: character, in: languages)
        guard !held.isEmpty || !first.isEmpty else { return [] }
        return first + [character] + held.filter { !first.contains($0) }
    }

    /// Those there is room for on the key itself, as the app shows it.
    static func printed(on character: String, in languages: [String] = KeyboardLanguage.builtIn) -> [String] {
        let held = held(by: character, in: languages).filter { $0 != character }
        let first = KeyboardLanguage.first(under: character, in: languages).count
        return character.allSatisfy(\.isLetter) ? Array(held.prefix(first == 0 ? 2 : min(first, 2))) : []
    }

    /// As it is typed with shift. Swift makes "SS" of ß, which has had a capital of its own since 2017.
    public static func capital(_ letter: String) -> String { letter == "ß" ? "ẞ" : letter.uppercased() }

    private static let all: [String: String] = [
        "a": "ă â à á ä æ ã å ā",
        "c": "ç ć č",
        "d": "đ",
        "e": "é è ê ë ę ė ē",
        "g": "ğ",
        "i": "î ï ì í į ī",
        "l": "ł",
        "n": "ñ ń",
        "o": "ö ô ó ò õ ø œ ō",
        "s": "ș ß ś š",
        "t": "ț",
        "u": "ü ú ù û ū",
        "y": "ÿ ý",
        "z": "ž ź ż",
        "0": "°",
        "-": "– — •",
        "/": "\\",
        "$": "€ £ ¥ ₩ ₽ ¢",
        "&": "§",
        "\"": "„ ” “ « »",
        "'": "’ ‘ ‚ `",
        ".": "… : ;",
        ",": ";",
        "?": "¿",
        "!": "¡",
        "%": "‰",
        "=": "≠ ≈",
        "+": "±",
    ]
}
