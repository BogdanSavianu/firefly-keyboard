/// The size and checksum of each download, written by Tools/words/pack.py.
enum LanguagePacks {
    static let all: [String: KeyboardLanguage.Pack] = [
        "de": .init(bytes: 10_428_576, sha256: "9900df64d08282af05e95247c913fee8d79d7bb82b05eb98764d5266175483f9"),
        "fr": .init(bytes: 7_139_378, sha256: "59fd715f6b7c184d04cc498103e154693ac9d179555ca2d4a42dc5bbd94286cf"),
        "es": .init(bytes: 7_486_969, sha256: "10158ffbc54ea4516a994d3b6707dacda80f2ca1f00aab47d151914bfe26517b"),
        "it": .init(bytes: 8_850_039, sha256: "fc40eb3abf3bbd7a919444edf535ff3a6d73fa6a35c1c06e7990e8c1537e8183"),
        "pt": .init(bytes: 7_511_302, sha256: "cfc65de7f72630e1aca1ea3b46d0e3637812baa732bbd143eb7e5648500929d6"),
        "nl": .init(bytes: 9_105_618, sha256: "c93f8163cb694ec91242c9414de5302bf04e79f55dfe4e0e7b6c6f834e5a8fee"),
        "pl": .init(bytes: 11_022_858, sha256: "b4469e69ac0377ce88c23385608e90aa9f8152f8752987019ed106a794f15b81"),
        "sv": .init(bytes: 9_252_601, sha256: "39510d002d8b29778f01c0d1e92c36383cdc83933c3d9df5ee38910669267a13"),
        "da": .init(bytes: 9_243_034, sha256: "890879dfb299e8801781cf5c75fdb55c51db5179ce2d146407e6d76a5f0e31dd"),
        "nb": .init(bytes: 9_366_642, sha256: "2f3f4621432f6be02489b9b92f5ad240076f45690e2de7faf0bb92548ade5c2b"),
        "cs": .init(bytes: 9_773_626, sha256: "f33d83154d139745d8586b12bca2f426fa328d867d64003a8be3b9b2fcc84dc1"),
    ]
}
