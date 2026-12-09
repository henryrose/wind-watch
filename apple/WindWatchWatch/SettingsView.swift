import SwiftUI
import WindCore

/// HANDOFF §7.4 / §8.3: `Locations` Rounded Bold 13 (4 pt side inset), then the iPhone's list
/// in the iPhone's order, Crown-scrolled: one full-width button per location (44 pt min, radius 12,
/// plates 14 % / 8 % white, padding 0 10) with a two-line label (name Semibold 14 · coordinates
/// Regular 10 secondary), a filled blue check on the selected row and an empty ring on the others.
/// Tapping selects; editing stays on the iPhone. Then `Model`: the same plates for HRRR and RRFS
/// (the iPhone's choice arrives with the location list; a tap here switches locally). Then the brand footer (HANDOFF §10a): round mark +
/// `Wind Watch 1.0` Rounded Bold 11 over `Weather data by Open-Meteo.com` Regular 10 secondary.
struct SettingsView: View {
    @Environment(ForecastSession.self) private var session
    @Environment(CurrentLocationProvider.self) private var locator

    private var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        ScrollView {
            content
        }
        .background(Tokens.groundWatch(.dark))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Locations")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Tokens.inkPrimary(.dark))
                .padding(.horizontal, 4)
            VStack(spacing: 5) {
                ForEach(session.preferences.locations) { location in
                    let selected = location.id == session.preferences.selectedID
                    plate(name: location.name, sub: subtitle(location), selected: selected, enabled: true,
                          glyph: location.isCurrentLocation) {
                        session.select(location.id)
                        if location.isCurrentLocation { locator.refresh(force: true) }
                    }
                    .accessibilityLabel(location.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                // The phone's list has no "Current Location": offer it here (the phone's next
                // edit sends its own list, which wins).
                if !session.preferences.hasCurrentLocation {
                    plate(name: SavedLocation.currentLocationName, sub: "Use this watch\u{2019}s location",
                          selected: false, enabled: !session.preferences.isFull, glyph: true) {
                        session.addCurrentLocation()
                        locator.refresh(force: true)
                    }
                    .accessibilityLabel("Use current location")
                }
            }
            Text("Model")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Tokens.inkPrimary(.dark))
                .padding(.horizontal, 4)
                .padding(.top, 6)
            VStack(spacing: 5) {
                ForEach(ForecastModel.allCases, id: \.self) { option in
                    let selected = option == session.preferences.model
                    plate(name: option.label, sub: option.detail, selected: selected, enabled: true) {
                        session.setModel(option)
                    }
                    .accessibilityLabel(option == .hrrr ? "H R R R" : "R R F S")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    BrandMark(size: 12, round: true)
                    Text("Wind Watch \(shortVersion)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Tokens.inkBody(.dark))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Wind Watch \(shortVersion)")
                Text("Weather data by Open-Meteo.com")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Tokens.inkSecondary(.dark))
            }
            .padding(.horizontal, 4)
            .padding(.top, 6)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 12)
    }

    /// Coordinates; for "Current Location" the watch's fix or what it is waiting for.
    private func subtitle(_ location: SavedLocation) -> String {
        guard location.isCurrentLocation else { return location.coordinateText }
        switch locator.status {
        case .denied: return "Location access off"
        case .outsideCoverage: return "Outside HRRR"
        default: break
        }
        if let fix = session.preferences.currentFix { return fix.name ?? fix.coordinateText }
        return locator.status == .failed ? "Location not found" : "Locating\u{2026}"
    }

    private func plate(name: String, sub: String, selected: Bool, enabled: Bool, glyph: Bool = false,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    (glyph ? Text("\(Image(systemName: "location.fill")) \(name)") : Text(name))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(enabled ? Tokens.inkPrimary(.dark) : Tokens.inkDisabled(.dark))
                    Text(sub)
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(enabled ? Tokens.inkSecondary(.dark) : Tokens.inkDisabled(.dark))
                }
                .lineLimit(1)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                mark(selected: selected)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Color.white.opacity(selected ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    /// Selected: `checkmark.circle.fill`, black check on the default blue (`bft.2`).
    /// Unselected: `circle` in `ink.secondary`. 14 pt.
    @ViewBuilder
    private func mark(selected: Bool) -> some View {
        if selected {
            Image(systemName: "checkmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Tokens.groundWatch(.dark), Beaufort.color(step: 2, scheme: .dark))
                .font(.system(size: 14, weight: .bold))
        } else {
            Image(systemName: "circle")
                .foregroundStyle(Tokens.inkSecondary(.dark))
                .font(.system(size: 14, weight: .medium))
        }
    }
}
