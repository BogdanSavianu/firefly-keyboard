import Foundation

extension Bundle {
    /// The app and the keyboard inside it need the same words and pictures, more than 70 MB. They lie in the keyboard alone, and the app reads them there:
    /// its last build step empties its own copy (`project.yml`). The keyboard itself has nothing inside it, and gets nil.
    public static func inTheKeyboard(_ name: String) -> Bundle? {
        guard let folder = main.builtInPlugInsURL, let all = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return nil }
        return all.lazy.compactMap { Bundle(url: $0.appending(path: "\(name).bundle")) }.first
    }
}
