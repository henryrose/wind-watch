import SwiftUI
import UniformTypeIdentifiers
import WindCore

/// One sail (docs/capabilities/replays-ios.md §3 "Detail", `Phone-Replay-Detail`): the card at screen width (tap
/// replays it), `Share` (PNG still + MP4 replay through the system sheet; the MP4 is made on demand behind a
/// cancellable progress ring), the `Boat & sail number` row (`SailEditSheet`), and `Delete sail…` in the ⋯ menu.
/// The render's Hide start & finish, caption, Shared and Unshare rows belong to replays-share.
///
/// Fixtures: `WW_REPLAY=playing` freezes the card at t = 7 s; `WW_SHEET=edit|delete` opens the edit sheet or the
/// delete dialog; `WW_SHARE=making` pins the progress ring at 42 %; `WW_SHARE=start` taps Share once loaded (the real
/// export, then the system sheet).
struct SailDetailView: View {
    let id: String

    @Environment(SailLibrary.self) private var library
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var track: SailTrack?
    @State private var model: SailCardModel?
    @State private var isEditing: Bool
    @State private var isConfirmingDelete: Bool
    @State private var making: Double?
    @State private var exportTask: Task<Void, Never>?
    @State private var share: ShareFiles?
    @State private var failed = false
    private let frozenAt: Double?
    private let autoShare: Bool

    init(id: String) {
        self.id = id
        let env = ProcessInfo.processInfo.environment
        _isEditing = State(initialValue: env["WW_SHEET"] == "edit")
        _isConfirmingDelete = State(initialValue: env["WW_SHEET"] == "delete")
        _making = State(initialValue: env["WW_SHARE"] == "making" ? 0.42 : nil)
        frozenAt = env["WW_REPLAY"] == "playing" ? 7 : nil
        autoShare = env["WW_SHARE"] == "start"
    }

    private var summary: SailSummary? { library.summary(id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BackHeader {
                    HStack {
                        BackHeaderTitle(text: summary.map(SailText.day) ?? "Sail")
                        Spacer(minLength: 8)
                        moreMenu
                    }
                }
                card
                shareButton
                if failed {
                    Text("Couldn't make the replay. Try again.")
                        .font(.footnote)
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                }
                // replays-share slice 5: the link row (Shared · wind.watch/r/<id> · Copy) goes here.
                VStack(spacing: 0) {}
                rows
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Tokens.ground(scheme))
        .toolbar(.hidden, for: .navigationBar)
        // Reloads the track after an edit, so the card's header shows the new boat and sail number.
        .task(id: "\(summary?.boat ?? "")|\(summary?.sailNo ?? "")") { await load() }
        .sheet(isPresented: $isEditing) {
            if let summary { SailEditSheet(summary: summary) }
        }
        .sheet(item: $share, onDismiss: { SailShare.remove(id) }) { files in
            ActivityView(items: files.urls) { share = nil }
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        .alert("Delete this sail?", isPresented: $isConfirmingDelete) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It is removed from this iPhone. Nothing is shared yet.")
        }
        .onDisappear { cancelExport() }
    }

    // MARK: Pieces

    private var moreMenu: some View {
        Menu {
            Button(role: .destructive) { isConfirmingDelete = true } label: {
                Label("Delete sail…", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(Tokens.inkPrimary(scheme))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More")
    }

    private var card: some View {
        ZStack {
            if let model {
                if let t = frozenAt {
                    SailCard(model: model, time: t)
                } else {
                    SailReplayPlayer(model: model)
                }
            } else {
                Tokens.card(scheme)
            }
            if let making { makingOverlay(making) }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Tokens.hairline(scheme), lineWidth: 1))
        .accessibilityElement(children: making == nil ? .contain : .combine)
    }

    private func makingOverlay(_ progress: Double) -> some View {
        ZStack {
            Color.black.opacity(0.62)
            VStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.18), lineWidth: 6)
                    Circle().trim(from: 0, to: max(0.02, progress))
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                .frame(width: 72, height: 72)
                Text("Making the replay…")
                    .font(.headline)
                    .foregroundStyle(.white)
                Button("Cancel") { cancelExport() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.16), in: Capsule())
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Making the replay, \(Int((progress * 100).rounded())) percent")
    }

    private var shareButton: some View {
        Button(action: startShare) {
            Label("Share", systemImage: "square.and.arrow.up")
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(Color.black)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(track == nil || making != nil)
        .opacity(track == nil || making != nil ? 0.5 : 1)
        .accessibilityHint("Shares the card as a picture and the replay as a video")
    }

    private var rows: some View {
        Button { isEditing = true } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { rowTitle; Spacer(minLength: 8); rowValue; chevron }
                VStack(alignment: .leading, spacing: 4) { HStack { rowTitle; Spacer(minLength: 8); chevron }; rowValue }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 56)
            .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Boat and sail number")
        .accessibilityValue(summary.flatMap(SailText.boatLine) ?? "Not set")
        .accessibilityAddTraits(.isButton)
    }

    private var rowTitle: some View {
        Text("Boat & sail number").font(.body).foregroundStyle(Tokens.inkPrimary(scheme))
    }

    private var rowValue: some View {
        Text(summary.flatMap(SailText.boatLine) ?? "Add")
            .font(.body)
            .foregroundStyle(Tokens.inkSecondary(scheme))
            .multilineTextAlignment(.trailing)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Tokens.inkSecondary(scheme))
    }

    // MARK: Actions

    private func load() async {
        guard let t = await library.store.track(id) else { return }
        track = t
        model = SailCardModel(t)
        if autoShare && share == nil && exportTask == nil { startShare() }
    }

    /// PNG now, MP4 made on demand behind the ring, then the share sheet with both.
    private func startShare() {
        guard let track, making == nil else { return }
        failed = false
        making = 0
        exportTask = Task { @MainActor in
            do {
                let still = try SailShare.writeStill(track)
                let video = try await SailReplayExporter(model: SailCardModel(track))
                    .exportMP4(to: SailShare.videoURL(track.id)) { p in making = p }
                making = nil
                share = ShareFiles(urls: SailShare.items([still, video]))
            } catch is CancellationError {
                SailShare.remove(track.id)
            } catch {
                making = nil
                failed = true
                SailShare.remove(track.id)
            }
        }
    }

    private func cancelExport() {
        exportTask?.cancel()
        exportTask = nil
        making = nil
    }

    private func delete() {
        Task { @MainActor in
            try? await library.delete(id)
            dismiss()
        }
    }
}

/// The files handed to the share sheet (PNG + MP4 only; `SailShare.items`).
struct ShareFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

/// `UIActivityViewController` for SwiftUI; `onDone` runs when the person shares or cancels.
struct ActivityView: UIViewControllerRepresentable {
    let items: [URL]
    var onDone: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items.map(TypedFile.init), applicationActivities: nil)
        vc.completionWithItemsHandler = { _, _, _, _ in onDone() }
        return vc
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// A share file that says what it is (public.png / public.mpeg-4), so the sheet offers it as an image and a video
/// rather than as documents.
final class TypedFile: NSObject, UIActivityItemSource {
    let url: URL
    init(_ url: URL) { self.url = url }
    func activityViewControllerPlaceholderItem(_ vc: UIActivityViewController) -> Any { url }
    func activityViewController(_ vc: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? { url }
    func activityViewController(_ vc: UIActivityViewController, dataTypeIdentifierForActivityType type: UIActivity.ActivityType?) -> String {
        (UTType(filenameExtension: url.pathExtension) ?? .data).identifier
    }
}
