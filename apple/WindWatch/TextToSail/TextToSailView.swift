import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WindCore

/// Text to Sail (docs/capabilities/text-to-sail-subscribe.md §3): what `/text2sail/` says, in four cards. The
/// white button opens Messages with `SAIL` to the number; subscribing happens entirely over SMS and the app never
/// knows the outcome. The carrier disclosure sits directly under the button. Without SMS (iPad, no SIM, or
/// `WW_NO_SMS=1`) the button copies the number instead. Every string comes from `Copy.TextToSail`, which a test
/// keeps identical to the web page.
struct TextToSailView: View {
    private typealias T = Copy.TextToSail

    @Environment(\.colorScheme) private var scheme
    @Environment(ForecastSession.self) private var session
    @State private var canSMS = true
    @State private var showsCopied = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private let linkColor = Color(hex: "#9BB7D4")

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BackHeader(title: "Text to Sail")
                if let sail = session.nextSail, let title = NextSailCopy.title(sail, now: session.now, tz: .current) {
                    NextSailBlock(sail: sail, title: title, canSMS: canSMS)
                }
                hero
                steps
                receive
                links.id("links")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .task {
            // Screenshots: WW_SCROLL=bottom opens the screen scrolled to the end.
            guard ProcessInfo.processInfo.environment["WW_SCROLL"] == "bottom" else { return }
            try? await Task.sleep(for: .milliseconds(300))
            proxy.scrollTo("links", anchor: .bottom)
        }
        }
        .background(Tokens.ground(scheme))
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .bottom) {
            if showsCopied {
                Text(T.copied)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tokens.inkPrimary(scheme))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Tokens.card(scheme), in: Capsule())
                    .overlay(Capsule().stroke(Tokens.hairline(scheme)))
                    .padding(.bottom, 24)
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .onAppear {
            canSMS = ProcessInfo.processInfo.environment["WW_NO_SMS"] != "1"
                && UIApplication.shared.canOpenURL(URL(string: "sms:")!)
        }
    }

    // MARK: Cards

    private var hero: some View {
        card(spacing: 12) {
            HStack(spacing: 10) {
                Image("TextToSailTile")
                    .resizable()
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                (Text("Text to ").fontWeight(.regular).foregroundColor(Tokens.inkSecondary(scheme))
                    + Text("Sail").fontWeight(.bold).foregroundColor(Tokens.inkPrimary(scheme)))
                    .font(.title3)
                    .accessibilityLabel("Text to Sail")
            }
            Text(T.headline)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Tokens.inkPrimary(scheme))
                .accessibilityAddTraits(.isHeader)
            Text(T.lede)
                .font(.subheadline)
                .foregroundStyle(Tokens.inkSecondary(scheme))
                .fixedSize(horizontal: false, vertical: true)
            button.padding(.top, 4)
            Text(T.fine)
                .font(.caption)
                .foregroundStyle(Tokens.inkSecondary(scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var button: some View {
        if canSMS {
            Link(destination: T.smsURL()) { buttonLabel(T.button, glyph: "message.fill") }
                .accessibilityHint("Opens Messages with SAIL filled in")
        } else {
            Button(action: copyNumber) { buttonLabel(T.copyNumber, glyph: "doc.on.doc") }
                .buttonStyle(.plain)
        }
    }

    /// Full width, at least 52 pt, white with dark ink; the label wraps rather than truncates at AX sizes.
    private func buttonLabel(_ text: String, glyph: String) -> some View {
        // The number never breaks: at AX sizes the glyph goes on top so the number gets the full width.
        let label = Text(text.replacingOccurrences(of: T.numberDisplay, with: T.numberDisplay.replacingOccurrences(of: " ", with: "\u{00A0}")))
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Image(systemName: glyph).accessibilityHidden(true)
            label
        }
        .font(.headline)
        .foregroundStyle(Color(hex: "#0B0E12"))
        .padding(.vertical, 14).padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var steps: some View {
        card(spacing: 14) {
            sectionLabel(T.stepsTitle)
            ForEach(Array(T.steps.enumerated()), id: \.offset) { i, step in
                StepRow(number: i + 1, step: step)
            }
            Link(T.allCommands, destination: T.commandsURL)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(linkColor)
        }
    }

    private var receive: some View {
        card(spacing: 10) {
            sectionLabel(T.receiveTitle)
            ForEach(T.receive, id: \.lead) { item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").foregroundStyle(Tokens.inkSecondary(scheme))
                    (Text(item.lead).fontWeight(.semibold).foregroundColor(Tokens.inkPrimary(scheme)) + Text(item.rest))
                        .foregroundStyle(Tokens.inkBody(scheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
            Text(T.receiveNote)
                .font(.footnote)
                .foregroundStyle(Tokens.inkSecondary(scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var links: some View {
        VStack(spacing: 0) {
            linkRow("All about Text to Sail", detail: "wind.watch/text2sail", url: T.webURL)
            Divider().overlay(Tokens.hairline(scheme)).padding(.leading, 16)
            linkRow("Terms", detail: nil, url: T.termsURL)
            Divider().overlay(Tokens.hairline(scheme)).padding(.leading, 16)
            linkRow("Privacy", detail: nil, url: T.privacyURL)
        }
        .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func linkRow(_ title: String, detail: String?, url: URL) -> some View {
        Link(destination: url) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text(title).foregroundStyle(Tokens.inkPrimary(scheme))
                    Spacer(minLength: 8)
                    if let detail { Text(detail).font(.subheadline).foregroundStyle(Tokens.inkSecondary(scheme)) }
                    arrow
                }
                .lineLimit(1)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).foregroundStyle(Tokens.inkPrimary(scheme))
                        if let detail { Text(detail).font(.subheadline).foregroundStyle(Tokens.inkSecondary(scheme)) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    arrow
                }
                .padding(.vertical, 10)
            }
            .font(.body.weight(.semibold))
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .accessibilityHint("Opens in Safari")
    }

    // MARK: Pieces

    private var arrow: some View {
        Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(Tokens.inkSecondary(scheme))
    }

    private func copyNumber() {
        // Only on an explicit tap; the pasteboard item expires after 60 s (dossier §5 #3).
        UIPasteboard.general.setItems([[UTType.plainText.identifier: T.numberDisplay]],
                                      options: [.expirationDate: Date().addingTimeInterval(60)])
        UIAccessibility.post(notification: .announcement, argument: T.copied)
        withAnimation { showsCopied = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { showsCopied = false }
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.footnote.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(Tokens.inkSecondary(scheme))
            .accessibilityAddTraits(.isHeader)
    }

    private func card<Content: View>(spacing: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: spacing) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

#Preview { NavigationStack { TextToSailView() }.environment(ForecastSession(bundleInfo: [:], environment: ["WW_FIXTURE": "1"], mirrorFixtureToGroup: false)).preferredColorScheme(.dark) }
