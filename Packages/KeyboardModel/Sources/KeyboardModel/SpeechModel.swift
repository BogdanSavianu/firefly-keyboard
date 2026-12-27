import Foundation

/// Where the model that writes down speech lies. The app downloads it, and the keyboard reads it.
public enum SpeechModel {
    /// The app puts it there in one move once every part was checked, so being there means being whole.
    public static var folder: URL? { Shared.folder?.appending(path: "speech", directoryHint: .isDirectory) }
    public static var isHere: Bool { folder.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
}
