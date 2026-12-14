import SwiftUI
import UniformTypeIdentifiers
import WindCore

/// One sail (docs/capabilities/replays-ios.md §3 "Detail", `Phone-Replay-Detail`): the card at screen width (tap
/// replays it), `Share` (PNG still + MP4 replay through the system sheet; the MP4 is made on demand behind a
/// cancellable progress ring), the `Boat & sail number` row (`SailEditSheet`), and `Delete sail…` in the ⋯ menu.
/// Under Share, the link row (replays-share slice 5): `Get a link` → the sign-in sheet when signed out, then
/// `Publishing…`, then `wind.watch/r/<id>` with `Copy`; `Unshare…` in the ⋯ menu. Not drawn at all when the build
/// has no text2sail base (`SailsAccount.isAvailable`).
///
/// Fixtures: `WW_REPLAY=playing` freezes the card at t = 7 s; `WW_SHEET=edit|delete` opens the edit sheet or the
/// delete dialog; `WW_SHARE=making` pins the progress ring at 42 %; `WW_SHARE=start` taps Share once loaded (the real
/// export, then the system sheet); `WW_SHEET=signin` opens the sign-in sheet, `WW_SHEET=unshare` the unshare dialog.
struct SailDetailView: View {
    let id: String

    @Environment(SailLibrary.self) private var library
    @Environment(SailsAccount.self) private var account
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
    @State private var isSigningIn: Bool
    @State private var isConfirmingUnshare: Bool
    @State private var publishing = false
    @State private var linkError: String?
    @State private var copied = false
    private let frozenAt: Double?
    private let autoShare: Bool

    init(id: String) {
        self.id = id
        let env = ProcessInfo.processInfo.environment
        _isEditing = State(initialValue: env["WW_SHEET"] == "edit")
        _isConfirmingDelete = State(initialValue: env["WW_SHEET"] == "delete")
        _making = State(initialValue: env["WW_SHARE"] == "making" ? 0.42 : nil)
        _isSigningIn = State(initialValue: env["WW_SHEET"] == "signin")
        _isConfirmingUnshare = State(initialValue: env["WW_SHEET"] == "unshare")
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
                if account.isAvailable { linkRow }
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
        .sheet(isPresented: $isSigningIn) {
            SignInSheet(onDone: publish, initialStep: account.isSignedIn && account.needsName ? .name : nil)
                .environment(account)
        }
        .alert("Delete this sail?", isPresented: $isConfirmingDelete) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(summary?.sharedId == nil
                 ? "It is removed from this iPhone. Nothing is shared yet."
                 : "It is removed from this iPhone. Its link stays up: unshare it first to take it down.")
        }
        .alert(SailsCopy.unshareTitle, isPresented: $isConfirmingUnshare) {
            Button(SailsCopy.unshareConfirm, role: .destructive) { unshare() }
            Button(SailsCopy.unshareKeep, role: .cancel) {}
        } message: {
            Text(SailsCopy.unshareBody)
        }
        .onDisappear { cancelExport() }
    }

    // MARK: Pieces

    private var moreMenu: some View {
        Menu {
            if account.isAvailable, summary?.sharedId != nil {
                Button(role: .destructive) { isConfirmingUnshare = true } label: {
                    Label(SailsCopy.unshare, systemImage: "link.badge.plus").symbolVariant(.slash)
                }
            }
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

    /// Before: `Get a link`. While uploading: `Publishing…`. After: the link and `Copy`, the public note under it.
    @ViewBuilder private var linkRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let url = summary?.sharedURL {
                HStack(spacing: 10) {
                    Image(systemName: "link")
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                        .accessibilityHidden(true)
                    Text(SailsCopy.linkText(url))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .textSelection(.enabled)
                    Spacer(minLength: 8)
                    Button(copied ? SailsCopy.copied : SailsCopy.copy) { copy(url) }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Tokens.hairline(scheme), in: Capsule())
                        .buttonStyle(.plain)
                        .accessibilityHint("Copies the link")
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Shared link")
                Text(SailsCopy.linkNote)
                    .font(.footnote)
                    .foregroundStyle(Tokens.inkSecondary(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Button(action: getLink) {
                    HStack(spacing: 10) {
                        if publishing { ProgressView() } else { Image(systemName: "link").accessibilityHidden(true) }
                        Text(publishing ? SailsCopy.publishing : SailsCopy.getLink).font(.body.weight(.semibold))
                        Spacer(minLength: 8)
                        if !publishing { chevron }
                    }
                    .foregroundStyle(Tokens.inkPrimary(scheme))
                    .padding(.horizontal, 16)
                    .frame(minHeight: 56)
                    .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(publishing || summary == nil)
                .accessibilityHint("Publishes this replay on wind.watch and gives you its link")
            }
            if let linkError {
                Text(linkError)
                    .font(.footnote)
                    .foregroundStyle(Tokens.trustAmber(scheme))
            }
        }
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

    private func getLink() {
        linkError = nil
        if !account.isSignedIn || account.needsName { isSigningIn = true } else { publish() }
    }

    /// Uploads the sail (after the sheet when it was needed) and keeps its link.
    private func publish() {
        guard let summary, !publishing else { return }
        publishing = true
        linkError = nil
        Task { @MainActor in
            defer { publishing = false }
            do { try await account.share(summary, library: library) } catch { linkError = SailsCopy.message(error) }
        }
    }

    private func unshare() {
        guard let summary else { return }
        linkError = nil
        Task { @MainActor in
            do { try await account.unshare(summary, library: library) } catch { linkError = SailsCopy.message(error) }
        }
    }

    private func copy(_ url: String) {
        UIPasteboard.general.string = url
        copied = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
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
