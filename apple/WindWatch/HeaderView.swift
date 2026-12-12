import SwiftUI
import WindCore

/// Location name (Bold 22, HANDOFF §6.4), trust line 13 with `· ends Fri 5am`, and the ⋯ button
/// (`ellipsis.circle` 22 pt in `ink.secondary`, 44 pt hit area) that opens the menu sheet
/// (docs/capabilities/nav-and-menu.md §3; it replaced the gear → Location settings). In 7 d the trust line
/// names both runs and the NBM end: `as of 09:00 · HRRR 15Z + NBM 13Z · ends Tue 9am` (§12a).
struct HeaderView: View {
    var range: ChartRange = .hours48
    @Binding var isMenuPresented: Bool
    /// The run-label popover; `WW_POPOVER=run` opens it at launch (screenshots).
    @State private var isRunPopoverShown = ProcessInfo.processInfo.environment["WW_POPOVER"] == "run"

    @Environment(ForecastSession.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The run in the trust line becomes a button with the popover (run-label); nil without a forecast.
    private var runLabel: ((Text) -> AnyView)? {
        guard let f = model.forecast else { return nil }
        let hint = Copy.runHint(model: f.forecastModel, runAt: f.runDate, tz: f.timeZone)
        return { [run = f.run] label in
            AnyView(RunLabelButton(label: label, run: run, hint: hint, isShown: $isRunPopoverShown))
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                // Brand eyebrow (HANDOFF §10a): portrait only; landscape has its own header.
                BrandLockup(tile: 17, type: 15, gap: 7, scheme: scheme)
                    .padding(.bottom, 4)
                // A location arrow marks "Current Location" (the name is the fix's place).
                (model.preferences.selected.isCurrentLocation
                    ? Text("\(Image(systemName: "location.fill")) \(model.locationName)")
                    : Text(model.locationName))
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.22)
                    .foregroundStyle(Tokens.inkPrimary(scheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                TrustLineView(
                    state: model.trustState,
                    forecast: model.forecast,
                    now: model.now,
                    // AX sizes drop the horizon suffix (`Phone-Table-LargeType`).
                    suffix: typeSize.isAccessibilitySize ? nil : model.forecast.map {
                        range == .days7 ? Derivations.weekEndLabel(forecast: $0) : Derivations.horizonWeekdayLabel(forecast: $0)
                    },
                    showsNBM: range == .days7,
                    runLabel: runLabel
                )
            }
            Spacer(minLength: 0)
            Button { isMenuPresented = true } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 22))
                    .foregroundStyle(Tokens.inkSecondary(scheme))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, -6)
            .accessibilityLabel("Menu")
        }
        .padding(.top, 6)
    }
}
