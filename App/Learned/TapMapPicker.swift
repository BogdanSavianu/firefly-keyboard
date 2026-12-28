import KeyboardModel
import SwiftUI

/// The ways the phone was held while typing, and which rows were above the letters.
struct TapMapPicker: View {
    var places: [TapMap.Place]
    @Binding var shown: TapMap.Place?
    @Environment(\.folds) private var folds

    var body: some View {
        if let first = places.first {
            Plate(columns: places.count == 3 ? 3 : 2) {
                KeyChoices(values: places, chosen: Binding { shown ?? first } set: { shown = $0 }) { $0.title(folds: folds) }
            }
        }
    }
}

extension TapMap.Place {
    fileprivate func title(folds: Bool) -> String {
        let phone =
            switch posture {
            case .folded: folds ? "Closed" : "Portrait"
            case .foldedTurned: folds ? "Closed, landscape" : "Landscape"
            case .open: "Open"
            case .openTurned: "Open, landscape"
            }
        let parts = [isSplit ? isCompact ? "compact halves" : "split" : nil, rows.contains(.tools) ? "action keys" : nil, rows.contains(.numbers) ? "number row" : nil]
        return ([phone] + parts.compactMap(\.self)).joined(separator: ", ")
    }
}
