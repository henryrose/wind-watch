import SwiftUI
import WindCore

/// `Boat & sail number` (replays-ios §3): two fields, boat ≤ 24 characters, sail number ≤ 8, `Save`. Empty clears.
/// The store trims and caps again and rewrites the track, so the card's header shows them.
struct SailEditSheet: View {
    let summary: SailSummary

    @Environment(SailLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var boat: String
    @State private var sailNo: String
    @FocusState private var focus: Field?

    private enum Field { case boat, sailNo }
    static let boatMax = 24
    static let sailNoMax = 8

    init(summary: SailSummary) {
        self.summary = summary
        _boat = State(initialValue: summary.boat ?? "")
        _sailNo = State(initialValue: summary.sailNo ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Boat") {
                    TextField("Boat", text: $boat, prompt: Text("ILCA 7"))
                        .multilineTextAlignment(.trailing)
                        .focused($focus, equals: .boat)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.next)
                        .onSubmit { focus = .sailNo }
                        .onChange(of: boat) { _, v in if v.count > Self.boatMax { boat = String(v.prefix(Self.boatMax)) } }
                        .accessibilityLabel("Boat")
                    }
                    LabeledContent("Sail number") {
                    TextField("Sail number", text: $sailNo, prompt: Text("212946"))
                        .multilineTextAlignment(.trailing)
                        .focused($focus, equals: .sailNo)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(save)
                        .onChange(of: sailNo) { _, v in if v.count > Self.sailNoMax { sailNo = String(v.prefix(Self.sailNoMax)) } }
                        .accessibilityLabel("Sail number")
                    }
                } footer: {
                    Text("Shown on this sail's card. Boat up to \(Self.boatMax) characters, sail number up to \(Self.sailNoMax).")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Tokens.ground(scheme))
            .navigationTitle("Boat & sail number")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).fontWeight(.semibold) }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { focus = .boat }
    }

    private func save() {
        Task { @MainActor in
            try? await library.update(summary.id, boat: boat, sailNo: sailNo)
            dismiss()
        }
    }
}
