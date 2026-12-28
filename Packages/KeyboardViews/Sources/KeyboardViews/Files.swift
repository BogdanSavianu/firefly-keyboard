import Foundation
import KeyboardWords

nonisolated extension Bundle {
    /// The pictures, and the light's program for the graphics chip. Never `.module` alone: the app has no copy of its own (`inTheKeyboard`).
    static let views = inTheKeyboard("KeyboardViews_KeyboardViews") ?? .module
}
