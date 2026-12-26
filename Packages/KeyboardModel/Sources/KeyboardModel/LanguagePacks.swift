/// The size and checksum of each download, written by Tools/words/pack.py.
enum LanguagePacks {
    static let all: [String: KeyboardLanguage.Pack] = [
        "de": .init(bytes: 10_428_369, sha256: "b05b786ad6eb60d8761c2404af62d74f88eec654d00b9505cb022aadcda9a6ea"),
        "fr": .init(bytes: 7_139_323, sha256: "06b1463c144bdf04f8d391074fc321bb8a4075c25f4b9a660e07ec25de03f7bd"),
        "es": .init(bytes: 7_486_956, sha256: "dfd80a96c1134833917b9beb6fabcf758b9f1d5c2f213a203c2497e86dc93211"),
        "it": .init(bytes: 8_850_010, sha256: "80f6f8a5bee2a5e13d1e64f0fe36fd9fdbe3d606987df00b49cf1f9b8e0ff26e"),
        "pt": .init(bytes: 7_511_327, sha256: "506e720501f012178218709037ac45e66beeb819baca607064c2b1238282da78"),
        "nl": .init(bytes: 9_105_612, sha256: "d2af51371b1202bb2103f5196221f01b9781b379e5d4d474753e42dad1d7cebd"),
        "pl": .init(bytes: 11_022_848, sha256: "cbf93d39f18f7a6345564a53f0ccc012b91f84070a0a09376727da06b0e28a20"),
        "sv": .init(bytes: 9_252_622, sha256: "ce8005130fe5f168d972bbe27dba3ef88f8cb9f5c6128123016a9e1ed35c0b08"),
        "da": .init(bytes: 9_242_755, sha256: "eb659945c6bec6fb697d27b3a7d662145940a831aa9587a2eb8b7a58788c073f"),
        "nb": .init(bytes: 9_366_509, sha256: "37104102c75837cf1115e2cc4ac279380639f6a7b91a06f93ebe35e19d6e1743"),
        "cs": .init(bytes: 9_773_582, sha256: "3de0c0682007fc4efe378394a00d36a89798f85ba08520be83c28d3078ca45e1"),
    ]
}
