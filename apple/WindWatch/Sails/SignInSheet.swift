import SwiftUI
import WindCore

/// "Sign in to get a link" (replays-share §4.6, §6 slice 5): the mobile number, the 6-digit code iOS fills from the
/// text, then a display name for a new number. `onDone` runs once the account is signed in and named; the detail
/// screen then publishes the sail.
///
/// Fixtures: `WW_SHEET=signin` opens it; `WW_SIGNIN_STEP=code|name` starts at that step (number (360) 555-0142).
struct SignInSheet: View {
    var onDone: () -> Void

    enum Step { case phone, code, name }

    @Environment(SailsAccount.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var step: Step
    @State private var phone: String
    @State private var code = ""
    @State private var name = ""
    @State private var busy = false
    @State private var error: String?
    @State private var resendAt: Date?
    @FocusState private var focused: Bool

    init(onDone: @escaping () -> Void, initialStep: Step? = nil) {
        self.onDone = onDone
        let env = ProcessInfo.processInfo.environment
        let fixtureStep: Step? = switch env["WW_SIGNIN_STEP"] { case "code": .code; case "name": .name; default: nil }
        let start = initialStep ?? fixtureStep ?? .phone
        _step = State(initialValue: start)
        _phone = State(initialValue: start == .phone ? "" : SailsPhone.display(SailsAccount.fixturePhone))
        _resendAt = State(initialValue: start == .code ? Date().addingTimeInterval(SailsCopy.sendAgainDelay) : nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch step {
                    case .phone: phoneStep
                    case .code: codeStep
                    case .name: nameStep
                    }
                    if let error {
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(Tokens.trustAmber(scheme))
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }
                .padding(20)
            }
            .background(Tokens.ground(scheme))
            .navigationTitle(SailsCopy.sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Tokens.ground(scheme))
        .onAppear { focused = true }
    }

    // MARK: Step 1 · number

    private var phoneStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            lead(SailsCopy.phoneLead)
            field(SailsCopy.phoneLabel) {
                TextField(SailsCopy.phoneLabel, text: $phone, prompt: Text("(360) 555-0142"))
                    .textContentType(.telephoneNumber)
                    .keyboardType(.phonePad)
                    .focused($focused)
                    .onChange(of: phone) { _, v in
                        let f = SailsPhone.formatAsTyped(v)
                        if f != v { phone = f }
                        error = nil
                    }
            }
            primary(SailsCopy.phoneButton, enabled: SailsPhone.e164(phone) != nil, action: sendCode)
            Text(SailsCopy.phoneFinePrint)
                .font(.footnote)
                .foregroundStyle(Tokens.inkSecondary(scheme))
        }
    }

    // MARK: Step 2 · code

    private var codeStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            lead(SailsCopy.codeLead(SailsPhone.e164(phone) ?? phone))
            CodeBoxes(code: $code, focused: $focused, scheme: scheme)
                .onChange(of: code) { _, v in
                    let digits = String(v.filter(\.isNumber).prefix(6))
                    if digits != v { code = digits }
                    error = nil
                    if digits.count == 6 { verify() }
                }
                .disabled(busy)
            if busy { ProgressView().frame(maxWidth: .infinity) }
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let wait = resendAt.map { max(0, Int($0.timeIntervalSince(ctx.date).rounded(.up))) } ?? 0
                Button(SailsCopy.sendAgain) { resend() }
                    .font(.subheadline.weight(.semibold))
                    .disabled(wait > 0 || busy)
                    .accessibilityHint(wait > 0 ? "Available in \(wait) seconds" : "")
            }
        }
    }

    // MARK: Step 3 · name

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            lead(SailsCopy.nameLead)
            field(SailsCopy.nameLabel) {
                TextField(SailsCopy.nameLabel, text: $name, prompt: Text("henry"))
                    .textContentType(.nickname)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($focused)
                    .onSubmit(saveName)
                    .onChange(of: name) { _, v in
                        if v.count > SailsCopy.nameRange.upperBound { name = String(v.prefix(SailsCopy.nameRange.upperBound)) }
                        error = nil
                    }
            }
            Text(SailsCopy.nameHelper)
                .font(.footnote)
                .foregroundStyle(Tokens.inkSecondary(scheme))
            primary(SailsCopy.nameButton,
                    enabled: SailsCopy.nameRange.contains(name.trimmingCharacters(in: .whitespaces).count),
                    action: saveName)
        }
    }

    // MARK: Pieces

    private func lead(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(Tokens.inkBody(scheme))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func field<F: View>(_ label: String, @ViewBuilder _ content: () -> F) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Tokens.inkSecondary(scheme))
            content()
                .font(.title3)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Tokens.hairline(scheme), lineWidth: 1))
        }
    }

    private func primary(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(.black) }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(Color.black)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled || busy)
        .opacity(enabled ? 1 : 0.45)
    }

    // MARK: Actions

    private func run(_ body: @escaping @MainActor () async throws -> Void) {
        busy = true
        error = nil
        Task { @MainActor in
            defer { busy = false }
            do { try await body() } catch { self.error = SailsCopy.message(error) }
        }
    }

    private func sendCode() {
        run {
            try await account.startSignIn(phone: phone)
            code = ""
            resendAt = Date().addingTimeInterval(SailsCopy.sendAgainDelay)
            step = .code
        }
    }

    private func resend() {
        run {
            try await account.startSignIn(phone: phone)
            code = ""
            resendAt = Date().addingTimeInterval(SailsCopy.sendAgainDelay)
        }
    }

    private func verify() {
        let entered = code
        run {
            do {
                try await account.verify(phone: phone, code: entered)
            } catch {
                code = ""
                throw error
            }
            if account.needsName { step = .name } else { finish() }
        }
    }

    private func saveName() {
        run {
            try await account.setName(name)
            finish()
        }
    }

    private func finish() {
        dismiss()
        onDone()
    }
}

/// Six boxes over one hidden field (`.oneTimeCode`, so iOS offers the code from Messages).
private struct CodeBoxes: View {
    @Binding var code: String
    var focused: FocusState<Bool>.Binding
    let scheme: ColorScheme

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .focused(focused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .accessibilityLabel("Six-digit code")
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { i in
                    let chars = Array(code)
                    let active = i == min(chars.count, 5) && focused.wrappedValue
                    Text(i < chars.count ? String(chars[i]) : "")
                        .font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(active ? Tokens.nowBar(scheme) : Tokens.hairline(scheme), lineWidth: active ? 2 : 1))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused.wrappedValue = true }
    }
}
