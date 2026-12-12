import SwiftUI
import WindCore

/// What the run label means (docs/capabilities/run-label.md §3, board `Phone-Main-Catchup`): the run in bold, the
/// two sentences the web shows (device wording, `Copy.runHint`), and `What's a model run? →` to /compare. 280 pt
/// wide, 12 pt padding, on a solid `card` (also the Reduce Transparency look).
struct RunLabelPopover: View {
    let run: String
    let hint: String

    @Environment(\.colorScheme) private var scheme
    /// 15 pt at the default size; grows with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 15

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            (Text(run).fontWeight(.semibold).foregroundColor(Tokens.inkPrimary(scheme)) + Text(" — " + hint))
                .font(.system(size: size))
                .foregroundStyle(Tokens.inkBody(scheme))
                .fixedSize(horizontal: false, vertical: true)
            Link("What's a model run? →", destination: Copy.modelRunURL)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(Color(hex: "#9BB7D4"))
                .multilineTextAlignment(.leading)
        }
        .padding(12)
        .frame(width: size > 15 ? min(280 * size / 15, 360) : 280, alignment: .leading)
        // The popover inherits the trust line's environment (one line, scaled to fit); undo that.
        .lineLimit(nil)
        .minimumScaleFactor(1)
        .presentationCompactAdaptation(.popover)
        .presentationBackground(Tokens.card(scheme))
        .accessibilityElement(children: .contain)
    }
}

/// The tappable run inside the header's trust line: a button around the dotted-underline run that anchors the popover.
struct RunLabelButton: View {
    let label: Text
    let run: String
    let hint: String
    @Binding var isShown: Bool
    /// Popovers don't inherit the root's WW_TYPE_SIZE override; pass the anchor's size on.
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button { isShown.toggle() } label: { label }
            .buttonStyle(.plain)
            .accessibilityLabel("\(run), what this means")
            .popover(isPresented: $isShown, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
                RunLabelPopover(run: run, hint: hint)
                    .environment(\.dynamicTypeSize, typeSize)
            }
    }
}
