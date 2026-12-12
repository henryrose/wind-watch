import SwiftUI
import WindCore

/// A sail's stored 120 px thumbnail in a rounded square (fixed size; it does not grow with Dynamic Type).
struct SailThumb: View {
    let summary: SailSummary
    let side: CGFloat
    @Environment(SailLibrary.self) private var library

    var body: some View {
        Group {
            if let data = library.thumbnail(summary), let image = UIImage(data: data) {
                Image(uiImage: image).resizable().interpolation(.high)
            } else {
                Color(hex: "#0B0E12")
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.18, style: .continuous))
        .accessibilityHidden(true)
    }
}
