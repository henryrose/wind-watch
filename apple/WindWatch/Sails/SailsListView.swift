import SwiftUI
import WindCore

/// Sail Replays (§3, `Phone-Replays-List`): the sync row (`Import GPX…`; the watch states arrive with replays-record),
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
                    SailsEmptyView { importing = true }
                } else {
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
        .task { await library.refresh() }
        .gpxImport(isPresented: $importing)
    }

    /// `Phone-Sync-Rows`: `Import GPX…` here; the watch's sync states arrive with replays-record.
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
