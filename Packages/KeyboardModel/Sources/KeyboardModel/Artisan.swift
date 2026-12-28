import Foundation

/// A key made by hand, of resin or carved, that takes the place of one cap. It stands on the foot of a usual key and is a little higher.
/// The pictures are ours (`Tools/Artisans`).
public enum Artisan: String, Codable, CaseIterable, Sendable, Identifiable {
    case coral
    case fireCoral = "coral-fire"
    case sunsetCoral = "coral-sunset"
    case river
    case violetRiver = "river-violet"
    case blueRiver = "river-blue"
    case dusk, geode, volcano, succulents, alps
    case firefly, dragon, turtle, koi, octopus, crocodile, bees, frog, hedgehog, ladybird
    case tabby = "cat-tabby"
    case persian = "cat-persian"
    case siamese = "cat-siamese"
    case britishShorthair = "cat-british"
    case maineCoon = "cat-coon"
    case goldenRetriever = "dog-golden"
    case husky = "dog-husky"
    case corgi = "dog-corgi"
    case beagle = "dog-beagle"
    case burger, pizza, hotdog, sushi, avocado, waffle, pie, cake, donut
    case iceCream = "icecream"
    case watermelon, citrus

    public var id: String { rawValue }

    public enum Kind: CaseIterable, Sendable {
        case pets, creatures, nature, food

        public var title: String {
            switch self {
            case .pets: "Cats and dogs"
            case .creatures: "Creatures"
            case .nature: "Nature"
            case .food: "Food"
            }
        }

        public var artisans: [Artisan] { Artisan.allCases.filter { $0.kind == self } }

        /// What there is to choose for a key of this length. Those that lie on it together are one.
        public func artisans(on length: Double) -> [Artisan] {
            artisans.reduce(into: []) { found, artisan in
                if !found.contains(where: { $0.isSame(as: artisan, on: length) }) { found.append(artisan) }
            }
        }
    }

    /// Kinds that lie on a long key together, where nobody could say which of them it is.
    enum Pack: String {
        case cats, dogs
    }

    var pack: Pack? {
        switch self {
        case .tabby, .persian, .siamese, .britishShorthair, .maineCoon: .cats
        case .goldenRetriever, .husky, .corgi, .beagle: .dogs
        default: nil
        }
    }

    /// On a key this many times wider than high, both would look alike.
    public func isSame(as other: Artisan, on length: Double) -> Bool { file(picture(for: length)) == other.file(other.picture(for: length)) }

    /// Several kinds lie on a key of this length.
    public func isTogether(on length: Double) -> Bool { pack != nil && picture(for: length) > Self.alone }

    public func title(on length: Double) -> String {
        guard isTogether(on: length), let pack else { return title }
        return pack == .cats ? "Cats" : "Dogs"
    }

    /// The longest picture with only one kind on it.
    private static let alone = 1.26

    public var kind: Kind {
        switch self {
        case .coral, .fireCoral, .sunsetCoral, .river, .violetRiver, .blueRiver, .dusk, .geode, .volcano, .succulents, .alps: .nature
        case .tabby, .persian, .siamese, .britishShorthair, .maineCoon, .goldenRetriever, .husky, .corgi, .beagle: .pets
        case .firefly, .dragon, .turtle, .koi, .octopus, .crocodile, .bees, .frog, .hedgehog, .ladybird: .creatures
        case .burger, .pizza, .hotdog, .sushi, .avocado, .waffle, .pie, .cake, .donut, .iceCream, .watermelon, .citrus: .food
        }
    }

    public var title: String {
        switch self {
        case .coral: "Coral"
        case .fireCoral: "Fire coral"
        case .sunsetCoral: "Sunset coral"
        case .river: "River"
        case .violetRiver: "Violet river"
        case .blueRiver: "Blue river"
        case .dusk: "Dusk"
        case .geode: "Geode"
        case .volcano: "Volcano"
        case .succulents: "Succulents"
        case .alps: "Mountains"
        case .firefly: "Firefly"
        case .dragon: "Dragon"
        case .turtle: "Turtles"
        case .koi: "Koi"
        case .octopus: "Octopus"
        case .crocodile: "Crocodile"
        case .bees: "Bees"
        case .frog: "Frogs"
        case .hedgehog: "Hedgehogs"
        case .ladybird: "Ladybugs"
        case .tabby: "Tabby"
        case .persian: "Persian"
        case .siamese: "Siamese"
        case .britishShorthair: "British Shorthair"
        case .maineCoon: "Maine Coon"
        case .goldenRetriever: "Golden Retriever"
        case .husky: "Husky"
        case .corgi: "Corgi"
        case .beagle: "Beagle"
        case .burger: "Burger"
        case .pizza: "Pizza"
        case .hotdog: "Hot dog"
        case .sushi: "Sushi"
        case .avocado: "Avocado toast"
        case .waffle: "Waffle"
        case .pie: "Cherry pie"
        case .cake: "Cake"
        case .donut: "Donut"
        case .iceCream: "Ice cream"
        case .watermelon: "Watermelon"
        case .citrus: "Citrus"
        }
    }

    /// Light comes through resin, and only lies on the others.
    public var isClear: Bool {
        switch self {
        case .coral, .fireCoral, .sunsetCoral, .river, .violetRiver, .blueRiver, .dusk, .dragon: true
        default: false
        }
    }

    /// Made of pieces, or of one body, that nobody would cut in the middle.
    public var staysWhole: Bool {
        switch self {
        case .dragon, .sushi, .avocado, .waffle, .pie, .cake, .donut, .iceCream, .citrus: true
        case .turtle, .koi, .octopus, .crocodile, .bees, .frog, .hedgehog, .ladybird, .volcano, .succulents, .alps: true
        default: kind == .pets
        }
    }

    /// How far its picture goes on around the key, as shares of the key's height: above it because it is higher than the others, elsewhere for
    /// its shadow. The same as in `Tools/Artisans/common.py`.
    public static let room = (above: 0.2, beside: 0.12, below: 0.2)

    /// The pictures there are, by how many times wider than high they are: from a letter of the split keyboard to the space bar of the open phone.
    /// A longer one has more in it. The same as in `Tools/Artisans/artisans.py`.
    public var widths: [Double] {
        switch self {
        case .dragon: [0.6, 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.35, 1.55, 1.75, 2, 2.3, 2.7, 3.2, 3.8, 4.6, 5.5, 6.7, 8.2, 11]
        // Out of others the river itself might be cut.
        case .river, .violetRiver, .blueRiver: [0.6, 0.7, 0.8, 0.9, 1, 1.2, 1.35, 1.55, 1.9, 2.3, 2.7, 3.2, 3.9, 5.5, 11]
        // Beside the creature there is nothing to cut on a key this narrow.
        case .firefly: [0.6, 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.9, 3.2, 5.5, 11]
        case _ where staysWhole: [0.6, 0.7, 0.8, 0.92, 1.08, 1.26, 1.47, 1.72, 2, 2.34, 2.74, 3.2, 3.75, 4.4, 5.15, 6.05, 7.1, 8.3, 9.6, 11]
        default: [0.6, 0.7, 0.8, 0.9, 1, 1.2, 1.9, 3.2, 5.5, 11]
        }
    }

    /// The name of a picture. On a short key lies the cat or dog that was chosen, on a long one all kinds of them together.
    public func file(_ width: Double) -> String { "\(width > Self.alone ? pack?.rawValue ?? rawValue : rawValue)-\(width)" }

    /// Nobody sees that something is stretched this much.
    public static let little = 1.085

    /// The picture for a key that is this many times wider than high: the nearest, or, when that is too far off, the next longer one, out of
    /// which something is cut. Of a dragon or a donut nothing can be cut out, so there are more of those. On a key longer than all, part of the longest
    /// comes twice.
    public func picture(for ratio: Double) -> Double {
        let nearest = widths.min { abs(log($0 / ratio)) < abs(log($1 / ratio)) } ?? 1.2
        if staysWhole || abs(log(nearest / ratio)) <= log(Self.little) { return nearest }
        return widths.first { $0 > ratio } ?? nearest
    }

    /// Only its long body gets a little longer or shorter, not its head.
    public func isPulled(_ width: Double) -> Bool { self == .dragon && width > 1.6 }

    /// How long one wave of its body is on the longest key, or one piece, as a share of the height: a longer one has whole ones more.
    public var wave: Double? {
        switch self {
        case .dragon: 1.067
        case .donut, .citrus: 1
        case .iceCream: 11.0 / 13
        default: nil
        }
    }

    /// How much at the left is one thing, and stays whole, as a share of the height.
    public var head: Double {
        switch self {
        case .dragon: 0.95
        case .firefly: 0.9
        default: 0.3
        }
    }

    /// How round the foot's corners are, for a height.
    public static func radius(_ height: Double) -> Double { height * 0.13 }

    /// Keys that can't have one: the globe is iOS's to press.
    public static let refused: Set<String> = ["globe"]

    /// The share of the light it takes: resin is lit from below.
    public func shine(_ usual: Look.Shine) -> Look.Shine {
        Look.Shine(gap: usual.gap, sides: isClear ? 0.55 : 0.32, cap: isClear ? 0.24 : 0.12, print: 0)
    }
}
