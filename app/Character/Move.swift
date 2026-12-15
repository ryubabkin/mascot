// The stage: a scene acted out needs room to jump and to put things beside the creature, so it plays in a
// larger picture than the mascot's own, in a window of its own that clicks pass through.
import SwiftUI

struct StageView: View {
    @ObservedObject var model: Model

    static let size = CGSize(width: 340, height: 300)
    // The ground sits this far above the bottom, as it does in the mascot's own picture.
    static let floor = 21.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { t in
            if let shapes = model.sceneNow(at: t.date) { FilmView(shapes: shapes, spare: (Self.size.width - 160) / 2).frame(height: Self.size.height, alignment: .bottom) }
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }
}
