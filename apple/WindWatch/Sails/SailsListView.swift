import SwiftUI
import WindCore

/// Sail Replays (§3, `Phone-Replays-List`): the watch sync row (replays-record §3, `Phone-Sync-Rows`), the `Import GPX…` row,
/// then sails grouped by month with 72 pt rows, then the storage line `7 sails · 1.1 MB on this iPhone`. With no sails,
/// `SailsEmptyView`. A row opens the sail's detail (`SailRoute.detail`). `+`, the sync row and the empty state's button
/// open the GPX importer (`.gpxImport`).
struct SailsListView: View {
    @Environment(SailLibrary.self) private var library
    @Environment(\.colorScheme) private var scheme
    @State private var importing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BackHeader {
                    BackHeaderTitle(text: "Sail Replays")
                    Spacer(minLength: 0)
                    Button { importing = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Tokens.inkPrimary(scheme))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, -10)
                    .accessibilityLabel("Import GPX")
                }
                if library.summaries.isEmpty {
                    // The first sail from a watch shows its progress (or why it wasn't kept) here too.
                    if let row = library.syncRow() { WatchSyncRow(row: row) { library.requestSync?() } }
                    SailsEmptyView { importing = true }
                } else {
                    if let row = library.syncRow() { WatchSyncRow(row: row) { library.requestSync?() } }
                    syncRow
                    ForEach(SailText.byMonth(library.summaries), id: \.title) { month in
                        section(month.title, rows: month.rows)
                    }
                    Text(library.storageLine)
                        .font(.footnote)
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Tokens.ground(scheme))
        .toolbar(.hidden, for: .navigationBar)
        .task {
            library.requestSync?() // anything still on the watch comes over now, if it's reachable
            await library.refresh()
        }
        .gpxImport(isPresented: $importing)
    }

    /// `Import GPX…`, under the watch's sync row.
    private var syncRow: some View {
        Button { importing = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.down")
                Text("Import GPX…")
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Tokens.inkSecondary(scheme))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Tokens.inkPrimary(scheme))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Import GPX")
    }

    private func section(_ title: String, rows: [SailSummary]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased())
                .font(.footnote.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(Tokens.inkSecondary(scheme))
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                if i > 0 { Divider().overlay(Tokens.hairline(scheme)).padding(.leading, 88) }
                NavigationLink(value: SailRoute.detail(row.id)) {
                    SailListRow(summary: row)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 72 pt row: 56 pt thumbnail, `Sat 5 Dec · Port Townsend Bay`, `53 min · 5.0 nm · 8.7 kt · 16 tacks`, boat and sail number.
struct SailListRow: View {
    let summary: SailSummary
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility sizes the (fixed) thumbnail goes on top so the text gets the full width.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            SailThumb(summary: summary, side: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(SailText.title(summary))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Tokens.inkPrimary(scheme))
                Text(SailText.statsLine(summary))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Tokens.inkBody(scheme))
                if let boat = SailText.boatLine(summary) {
                    Text(boat)
                        .font(.footnote)
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Tokens.inkSecondary(scheme))
            }
        }
        .contentShape(Rectangle())
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 72)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SailText.accessibility(summary))
        .accessibilityAddTraits(.isButton)
    }
}

/// One watch sync state (`Phone-Sync-Rows`): spinner / green check / amber mark, 17 Semibold title, 15 secondary detail.
/// Synced and failed rows take a tap (`Tap to sync now`); syncing and waiting do not.
struct WatchSyncRow: View {
    let row: WatchSync.Row
    let syncNow: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var parts: (title: String, detail: String, tappable: Bool) {
        switch row {
        case .syncing(let t, let d), .waiting(let t, let d): (t, d, false)
        case .synced(let t, let d), .failed(let t, let d): (t, d, true)
        }
    }

    var body: some View {
        let p = parts
        Button(action: syncNow) {
            HStack(alignment: .center, spacing: 14) {
                icon.frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                    Text(p.detail)
                        .font(.system(size: 15))
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(p.tappable)
        .accessibilityElement(children: .combine)
        .accessibilityHint(p.tappable ? "Asks your watch to send any sails now" : "")
    }

    @ViewBuilder private var icon: some View {
        switch row {
        case .syncing: ProgressView().tint(Color(red: 0.36, green: 0.66, blue: 0.91))
        case .synced: Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(Color(hex: "#3FC2A0"))
        case .waiting, .failed: Image(systemName: "exclamationmark.circle.fill").font(.system(size: 22)).foregroundStyle(Color(hex: "#FFB020"))
        }
    }
}
