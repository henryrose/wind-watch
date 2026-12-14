import SwiftUI
import WindCore

/// The ⋯ menu (docs/capabilities/nav-and-menu.md §3, `Phone-Menu`): Locations · Sail Replays · Text
/// to Sail, a rule, then Temperature (`°F | °C`) and Forecast model (`HRRR | RRFS`) inline, and About;
/// the version caption under it. A row calls `onSelect` and the parent dismisses the sheet before it
/// pushes the route (pushing from inside a dismissing sheet is unreliable). Shown at the medium and
/// large detents with a grabber.
///
/// `sailCount` comes from the sail library (replays-ios); `nextSail` is the next sail's `Thu 3 pm`
/// (text-to-sail-upcoming), nil when there is none, so that subtitle reads `Hear about sails by text`.
///
/// Signed in to a sails account (replays-share 5), a `Sails account · (360) 555-0142` row sits above About: it opens
/// `Sign out` and `Delete account…` (confirmed). Fixture: `WW_SAILS_ACCOUNT=signedin WW_SCREEN=menu`.
struct MenuSheet: View {
    var sailCount: Int?
    var nextSail: String?
    let onSelect: (MenuRoute) -> Void

    @Environment(ForecastSession.self) private var session
    @Environment(SailsAccount.self) private var account
    @Environment(SailLibrary.self) private var library
    @State private var isConfirmingAccountDelete = false
    @State private var accountMessage: String?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Shared with the watch through the App Group defaults.
    @AppStorage(TemperatureUnit.storageKey, store: .windShared) private var unit: TemperatureUnit = .fahrenheit

    private var versionLine: String {
        let info = Bundle.main.infoDictionary
        return Copy.versionLine(short: info?["CFBundleShortVersionString"] as? String ?? "1.0",
                                build: info?["CFBundleVersion"] as? String ?? "1")
    }

    var body: some View {
        List {
            Section {
                row(.locations, subtitle: MenuSubtitle.locations(selectedName: session.locationName))
                row(.replays, subtitle: MenuSubtitle.replays(count: sailCount))
                row(.textToSail, subtitle: MenuSubtitle.textToSail(nextSail: nextSail))
            }
            Section {
                setting("Temperature", caption: "Wind is always knots.") {
                    SegmentedPicker(unit: $unit)
                }
                setting("Forecast model", caption: session.preferences.model.detail) {
                    SegmentedPicker(model: Binding(get: { session.preferences.model }, set: { session.setModel($0) }))
                }
                if account.isAvailable, let phone = account.phoneDisplay { accountRow(phone) }
                row(.about, subtitle: nil)
            } footer: {
                Text(versionLine)
                    .font(.caption)
                    .foregroundStyle(Tokens.inkSecondary(scheme))
                    .padding(.top, 6)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(14)
        .scrollContentBackground(.hidden)
        .background(Tokens.ground(scheme))
        .contentMargins(.top, 18, for: .scrollContent)
        .alert(SailsCopy.deleteTitle, isPresented: $isConfirmingAccountDelete) {
            Button(SailsCopy.deleteConfirm, role: .destructive) { deleteAccount() }
            Button(SailsCopy.deleteCancel, role: .cancel) {}
        } message: {
            Text(SailsCopy.deleteBody)
        }
        .alert(accountMessage ?? "", isPresented: Binding(get: { accountMessage != nil }, set: { if !$0 { accountMessage = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.ground(scheme))
    }

    /// 52 pt row: 20 pt glyph (`title3`), 17 Regular title (`body`) over the 13 subtitle (`footnote`), chevron;
    /// text styles so they grow with Dynamic Type. VoiceOver reads title + subtitle.
    private func row(_ route: MenuRoute, subtitle: String?) -> some View {
        Button { onSelect(route) } label: {
            HStack(spacing: 14) {
                Image(systemName: route.systemImage)
                    .font(.title3)
                    .foregroundStyle(Tokens.inkSecondary(scheme))
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(route.title)
                        .font(.body)
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                    if let subtitle {
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(Tokens.inkSecondary(scheme))
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tokens.inkDisabled(scheme))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Tokens.card(scheme))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// `Sails account` over the number; a menu with `Sign out` and `Delete account…`.
    private func accountRow(_ phone: String) -> some View {
        Menu {
            Button(SailsCopy.signOut) { Task { await account.signOut() } }
            Button(SailsCopy.deleteAccount, role: .destructive) { isConfirmingAccountDelete = true }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle")
                    .font(.title3)
                    .foregroundStyle(Tokens.inkSecondary(scheme))
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SailsCopy.accountTitle)
                        .font(.body)
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                    Text(phone)
                        .font(.footnote)
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                }
                Spacer(minLength: 8)
                Image(systemName: "ellipsis")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tokens.inkDisabled(scheme))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Tokens.card(scheme))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(SailsCopy.accountTitle), \(phone)")
    }

    private func deleteAccount() {
        Task { @MainActor in
            do {
                if try await account.deleteAccount(library: library) {
                    accountMessage = "Account deleted. You're still on the Text to Sail list: text STOP to leave it."
                }
            } catch {
                accountMessage = SailsCopy.message(error)
            }
        }
    }

    /// A title with its control inline right; at accessibility sizes the control wraps under the title.
    private func setting<Control: View>(_ title: String, caption: String, @ViewBuilder control: () -> Control) -> some View {
        let label = VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.body)
                .foregroundStyle(Tokens.inkPrimary(scheme))
            Text(caption)
                .font(.footnote)
                .foregroundStyle(Tokens.inkSecondary(scheme))
        }
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    label
                    control()
                }
                .padding(.vertical, 8)
            } else {
                HStack(spacing: 12) {
                    label
                    Spacer(minLength: 8)
                    control()
                }
                .frame(minHeight: 52)
            }
        }
        .padding(.leading, 42)
        .listRowBackground(Tokens.card(scheme))
    }
}
