import SwiftUI
import UniformTypeIdentifiers
import WindCore

/// GPX import (replays-ios §3 "Import", §6 slice 3). `.gpxImport(isPresented:)` opens the Files picker (`.gpx`,
/// several at once), reads and builds the files off the main actor (`SailImport.prepare`) behind a spinner, then
/// shows `GPXImportSheet`: `Import 3 files as one sail?`, the stitched preview (thumbnail + stats line), `Venue`
/// (prefilled from a saved location within 5 nm), `Boat`, `Sail number`, `Import`. Failures show the §3 strings.
///
/// Fixtures: `WW_SCREEN=import` opens the list with the importer already holding the bundled `sail-7Q2K.gpx`;
/// `WW_IMPORT=error` holds a 90 s track instead (the "too short" sheet).
enum GPXImportPhase: Identifiable {
    case reading(Int)
    case preview(SailImport.Draft)
    case failed(String)
    case duplicate(SailSummary)

    var id: String {
        switch self {
        case .reading: "reading"
        case .preview(let d): "preview-\(d.track.id)"
        case .failed(let m): "failed-\(m)"
        case .duplicate(let s): "duplicate-\(s.id)"
        }
    }
}

extension UTType {
    /// GPX files: Files may know them as `com.topografix.gpx`, or only by extension.
    static let gpx = UTType("com.topografix.gpx") ?? UTType(filenameExtension: "gpx", conformingTo: .xml) ?? .xml
}

struct GPXImportModifier: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(ForecastSession.self) private var model
    @Environment(SailLibrary.self) private var library
    @State private var phase: GPXImportPhase?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.gpx], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls) where !urls.isEmpty: read(urls)
                case .success: break
                case .failure: phase = .failed(SailImport.Failure.noPositions(file: nil).message)
                }
            }
            .sheet(item: $phase) { p in
                GPXImportSheet(phase: p, onImport: save, onChooseAgain: chooseAgain, onClose: { phase = nil })
                    .presentationDetents([.large])
                    .transformEnvironment(\.dynamicTypeSize) { size in
                        if let forced = model.typeSizeOverride { size = forced }
                    }
            }
            .task { preloadFixture() }
    }

    /// Security-scoped reads (Files hands out URLs outside the sandbox), then the build off the main actor.
    private func read(_ urls: [URL]) {
        phase = .reading(urls.count)
        let files: [SailImport.File] = urls.map { url in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return .init(name: url.lastPathComponent, data: (try? Data(contentsOf: url, options: .mappedIfSafe)) ?? Data())
        }
        prepare(files)
    }

    private func prepare(_ files: [SailImport.File]) {
        let locations = model.preferences.locations
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<SailImport.Draft, SailImport.Failure> in
                do throws(SailImport.Failure) { return .success(try SailImport.prepare(files, locations: locations)) }
                catch { return .failure(error) }
            }.value
            switch result {
            case .success(let d): phase = .preview(d)
            case .failure(let f): phase = .failed(f.message)
            }
        }
    }

    private func save(_ draft: SailImport.Draft, venue: String, boat: String, sailNo: String) async {
        do {
            let r = try await library.importSail(SailImport.finish(draft, venue: venue, boat: boat, sailNo: sailNo))
            phase = r.isNew ? nil : .duplicate(r.summary)
        } catch {
            phase = .failed("Couldn't save this sail on the iPhone.")
        }
    }

    private func chooseAgain() {
        phase = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            isPresented = true
        }
    }

    private func preloadFixture() {
        let env = ProcessInfo.processInfo.environment
        guard env["WW_SCREEN"] == "import", phase == nil else { return }
        if env["WW_IMPORT"] == "error" {
            // 90 s heading out at ~5 kt: moving, but under the 2 minutes a sail needs.
            let f = ISO8601DateFormatter()
            let start = Date(timeIntervalSince1970: 1_796_000_000)
            var s = #"<?xml version="1.0"?><gpx version="1.1"><trk><trkseg>"#
            for i in 0..<46 {
                s += #"<trkpt lat="\#(48.11 + Double(i) * 0.00007)" lon="-122.77"><time>\#(f.string(from: start.addingTimeInterval(Double(i) * 2)))</time></trkpt>"#
            }
            prepare([.init(name: "short.gpx", data: Data((s + "</trkseg></trk></gpx>").utf8))])
        } else if let data = SailFixtures.gpx7Q2K {
            prepare([.init(name: "sail-7Q2K.gpx", data: data)])
        }
    }
}

extension View {
    /// Files picker → preview sheet → `SailLibrary.importSail`.
    func gpxImport(isPresented: Binding<Bool>) -> some View { modifier(GPXImportModifier(isPresented: isPresented)) }
}

struct GPXImportSheet: View {
    let phase: GPXImportPhase
    let onImport: (SailImport.Draft, String, String, String) async -> Void
    let onChooseAgain: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var venue = ""
    @State private var boat = ""
    @State private var sailNo = ""
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .reading(let n): reading(n)
                case .preview(let d): preview(d)
                case .failed(let m): failed(m)
                case .duplicate(let s): duplicate(s)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Tokens.ground(scheme))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onClose).disabled(saving) }
            }
        }
    }

    private func reading(_ n: Int) -> some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text(n > 1 ? "Reading \(n) files…" : "Reading the file…")
                .font(.subheadline)
                .foregroundStyle(Tokens.inkSecondary(scheme))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Import GPX")
    }

    private func preview(_ d: SailImport.Draft) -> some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    SailThumbnail(track: d.track)
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(SailImport.title(fileCount: d.fileCount))
                            .font(.headline)
                            .foregroundStyle(Tokens.inkPrimary(scheme))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(SailImport.previewLine(d.track))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(Tokens.inkBody(scheme))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
            Section {
                LabeledContent("Venue") {
                    TextField("Venue", text: $venue, prompt: Text("Where you sailed"))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.words)
                        .accessibilityLabel("Venue")
                }
                LabeledContent("Boat") {
                    TextField("Boat", text: $boat, prompt: Text("ILCA 7"))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.words)
                        .onChange(of: boat) { _, v in if v.count > SailStore.maxBoat { boat = String(v.prefix(SailStore.maxBoat)) } }
                        .accessibilityLabel("Boat")
                }
                LabeledContent("Sail number") {
                    TextField("Sail number", text: $sailNo, prompt: Text("212946"))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .onChange(of: sailNo) { _, v in if v.count > SailStore.maxSailNo { sailNo = String(v.prefix(SailStore.maxSailNo)) } }
                        .accessibilityLabel("Sail number")
                }
            } footer: {
                Text("The first and last stretch near the dock are left off the card. The sail stays on this iPhone.")
            }
            Section {
                Button {
                    saving = true
                    Task { await onImport(d, venue, boat, sailNo); saving = false }
                } label: {
                    HStack { Spacer(); if saving { ProgressView() } else { Text("Import").font(.headline) }; Spacer() }
                }
                .disabled(saving || venue.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .navigationTitle("Import GPX")
        .onAppear { if venue.isEmpty { venue = d.suggestedVenue } }
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Tokens.inkSecondary(scheme))
                .accessibilityHidden(true)
            Text(message)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Tokens.inkPrimary(scheme))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("Pick the .gpx files your watch or plotter exported for one outing.")
                .font(.subheadline)
                .foregroundStyle(Tokens.inkBody(scheme))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onChooseAgain) {
                Text("Choose other files…")
                    .font(.headline)
                    .foregroundStyle(Tokens.inkPrimary(scheme))
                    .frame(maxWidth: 280, minHeight: 48)
                    .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Import GPX")
    }

    private func duplicate(_ s: SailSummary) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Tokens.inkSecondary(scheme))
                .accessibilityHidden(true)
            Text("Already on this iPhone")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Tokens.inkPrimary(scheme))
            Text(SailText.title(s))
                .font(.subheadline)
                .foregroundStyle(Tokens.inkBody(scheme))
                .multilineTextAlignment(.center)
            Button(action: onClose) {
                Text("Done")
                    .font(.headline)
                    .foregroundStyle(Tokens.inkPrimary(scheme))
                    .frame(maxWidth: 280, minHeight: 48)
                    .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Import GPX")
    }
}
