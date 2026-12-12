import SwiftUI
import WindCore

/// About, reading only (docs/capabilities/nav-and-menu.md §3, `Phone-About-Simplified`): title, the
/// model paragraph with `What's a model run? →` (Safari, /compare.html#reading), the Beaufort legend
/// (step · swatch bar · knots), Data, Privacy, and the version line. Temperature and Forecast model
/// moved to the menu sheet.
struct AboutView: View {
    @Environment(\.colorScheme) private var scheme

    static let contactEmail = "windwatch@wilder-roses.com"

    private var versionLine: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0", build = info?["CFBundleVersion"] as? String ?? "1"
        return "Wind Watch \(short) (\(build))"
    }

    /// Body copy on cards is a touch brighter than `ink.body` in the design (`#E6E9ED`).
    private var cardBody: Color { scheme == .dark ? Color(hex: "#E6E9ED") : Tokens.inkPrimary(scheme) }
    private let linkColor = Color(hex: "#9BB7D4")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BackHeader(title: "About")
                card(spacing: 8) {
                    sectionLabel("The models")
                    Text(Copy.modelParagraph)
                        .font(.system(size: 17))
                        .lineSpacing(3)
                        .foregroundStyle(cardBody)
                    Link("What's a model run? →", destination: Copy.modelRunURL)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(linkColor)
                        .padding(.top, 4)
                }
                card(spacing: 10) {
                    sectionLabel("Beaufort colours · sustained wind, knots")
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                        ForEach(legendRows, id: \.label) { row in
                            GridRow {
                                Text(row.label)
                                    .font(.system(size: 15, weight: .bold).monospacedDigit())
                                    .foregroundStyle(Tokens.inkPrimary(scheme))
                                    .frame(width: 36, alignment: .leading)
                                swatch(step: row.step)
                                Text(row.range)
                                    .font(.system(size: 15).monospacedDigit())
                                    .foregroundStyle(Tokens.inkSecondary(scheme))
                                    .frame(width: 70, alignment: .trailing)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Beaufort \(row.label), \(row.range) knots")
                        }
                    }
                    Text("Gusts are the white line with a cap over each bar. Arrows point where the wind is going.")
                        .font(.system(size: 13))
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                }
                card(spacing: 6) {
                    sectionLabel("Data")
                    HStack(spacing: 0) {
                        Text("Weather data by ")
                            .foregroundStyle(cardBody)
                        Link("Open-Meteo.com", destination: URL(string: "https://open-meteo.com")!)
                            .foregroundStyle(linkColor)
                        Text(" · CC BY 4.0")
                            .foregroundStyle(cardBody)
                    }
                    .font(.system(size: 15))
                    Text("Forecast models: NOAA HRRR, RRFS and NBM.")
                        .font(.system(size: 15))
                        .foregroundStyle(cardBody)
                    Text("Sunrise and twilight computed on device.")
                        .font(.system(size: 13))
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                }
                card(spacing: 6) {
                    sectionLabel("Privacy")
                    Text(Copy.privacy)
                        .font(.system(size: 15))
                        .foregroundStyle(cardBody)
                    Link("Privacy policy", destination: Copy.privacyURL)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(linkColor)
                }
                HStack(spacing: 0) {
                    Text("\(versionLine) · ").foregroundStyle(Tokens.inkSecondary(scheme))
                    Link(Self.contactEmail, destination: URL(string: "mailto:\(Self.contactEmail)")!)
                        .foregroundStyle(linkColor)
                }
                .font(.system(size: 13))
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Tokens.ground(scheme))
        .toolbar(.hidden, for: .navigationBar)
    }

    private struct LegendRow { let label: String; let step: Int; let range: String }

    private var legendRows: [LegendRow] {
        [LegendRow(label: "0–1", step: 1, range: "< 4")]
            + (2...9).map { LegendRow(label: "\($0)", step: $0, range: Beaufort.rangeText(step: $0)) }
            + [LegendRow(label: "10+", step: 10, range: "48+")]
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 13, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Tokens.inkSecondary(scheme))
    }

    /// Full-width 18 pt swatch bar, radius 5; `bft.10` keeps its 2 pt `bft.8` inset stroke.
    private func swatch(step: Int) -> some View {
        let token = Beaufort.colorToken(step: step)
        return RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(token.color(for: scheme))
            .overlay {
                if let stroke = token.strokeColor(for: scheme) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).inset(by: 1).stroke(stroke, lineWidth: 2)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 18)
    }

    private func card<Content: View>(spacing: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
