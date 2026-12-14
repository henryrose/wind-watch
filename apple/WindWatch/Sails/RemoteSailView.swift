import SwiftUI
import WindCore

/// A shared replay this phone doesn't hold (app-awareness 2, `wind.watch/r/<id>`): read from the Worker's proxy
/// (`SailsClient.publicReplay`), shown read-only — the card, which replays on tap, and its link. If it can't be read,
/// the screen goes back to the list with `Couldn't open that replay.`
///
/// Fixture: with `WW_FIXTURE=1` the id `7Q2K` is the bundled 5 Dec sail, with no network.
struct RemoteSailView: View {
    let id: String

    @Environment(AppLinkRouter.self) private var router
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var model: SailCardModel?
    @State private var day: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BackHeader { BackHeaderTitle(text: day ?? "Shared replay") }
                ZStack {
                    if let model { SailReplayPlayer(model: model) } else {
                        Tokens.card(scheme)
                        ProgressView()
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Tokens.hairline(scheme), lineWidth: 1))
                HStack(spacing: 10) {
                    Image(systemName: "link").foregroundStyle(Tokens.inkSecondary(scheme)).accessibilityHidden(true)
                    Text("wind.watch/r/\(id)")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text("A shared replay. It isn't on this iPhone.")
                    .font(.footnote)
                    .foregroundStyle(Tokens.inkSecondary(scheme))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Tokens.ground(scheme))
        .toolbar(.hidden, for: .navigationBar)
        .task(id: id) { await load() }
    }

    private func load() async {
        do {
            let track = try await fetch()
            model = SailCardModel(track)
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = track.timeZone
            f.dateFormat = "EEE d MMM"
            day = f.string(from: track.start)
        } catch is CancellationError {
        } catch {
            router.showToast(AppLinkRouter.replayFailed)
            dismiss()
        }
    }

    private func fetch() async throws -> SailTrack {
        let env = ProcessInfo.processInfo.environment
        if env["WW_FIXTURE"] == "1", let t = try? SailTrack.load(fixture: "sail-7Q2K"), t.id == id { return t }
        return try await SailsClient.publicReplay(id, proxyBase: SailsClient.proxyBase(bundleInfo: Bundle.main.infoDictionary ?? [:]))
    }
}
