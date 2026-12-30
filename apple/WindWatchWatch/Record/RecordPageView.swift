import SwiftUI
import WatchKit
import WindCore

/// The Record page (replays-record §3, canvas `Watch-Record-*`): the first of four vertical pages, left of the strip.
/// Artboard px ÷ 2 = pt (46 mm, 416 × 496 px). One view per `RecordModel.Phase`; haptics on the transitions.
struct RecordPageView: View {
    @Environment(RecordModel.self) private var model
    @Environment(ForecastSession.self) private var session

    var body: some View {
        Group {
            switch model.phase {
            case .idle, .requesting: RecordIdleView(denied: false)
            case .denied: RecordIdleView(denied: true)
            case .recording, .saving: RecordingView()
            case .pausedPrompt: PausedPromptView()
            case .saved(let sail, let sync): SavedView(sail: sail, sync: sync, recovered: false)
            case .recovered(let sail): SavedView(sail: sail, sync: .waiting, recovered: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(edges: .bottom)
        .background(Tokens.groundWatch(.dark))
        .onChange(of: model.phase) { old, new in
            switch new {
            case .pausedPrompt: WKInterfaceDevice.current().play(.notification)
            case .saved where old == .saving: WKInterfaceDevice.current().play(.success)
            default: break
            }
        }
    }
}

enum RecordStyle {
    static let green = Color(hex: "#3FC2A0")   // bft.3
    static let red = Color(hex: "#FF453A")
    static let amber = Color(hex: "#FFB340")
    static let card = Color(hex: "#1A1D22")
    static let cardStroke = Color.white.opacity(0.10)

    static func status(_ text: String, color: Color = Tokens.inkSecondary(.dark), dot: Bool = false) -> some View {
        HStack(spacing: 5) {
            if dot { Circle().fill(color).frame(width: 8, height: 8) }
            Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
    }

    /// A full-width pill (Keep recording / Stop and save / Done / Save / Discard).
    static func pill(_ title: String, filled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(filled ? Color.black : Tokens.inkPrimary(.dark))
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(Capsule().fill(filled ? green : card))
                .overlay(Capsule().stroke(filled ? .clear : cardStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: Idle (and denied)

struct RecordIdleView: View {
    let denied: Bool
    @Environment(RecordModel.self) private var model
    @Environment(ForecastSession.self) private var session

    var body: some View {
        VStack(spacing: 0) {
            RecordStyle.status(RecordCopy.idleTitle)
            Spacer(minLength: 4)
            Button {
                Task { await model.start(windFrom: session.hero.map { Double($0.dirFrom) }) }
            } label: {
                ZStack {
                    Circle().fill((denied ? Tokens.inkDisabled(.dark) : RecordStyle.green).opacity(0.18)).frame(width: 98, height: 98)
                    Circle().fill(denied ? Tokens.inkDisabled(.dark) : RecordStyle.green).frame(width: 88, height: 88)
                    Text(RecordCopy.start)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                }
            }
            .buttonStyle(.plain)
            .disabled(model.phase == .requesting)
            .accessibilityLabel("Start recording a sail")
            Spacer(minLength: 4)
            Group {
                if denied {
                    Text(RecordCopy.denied)
                        .font(.system(size: 11))
                        .foregroundStyle(Tokens.inkSecondary(.dark))
                } else if let last = model.last {
                    VStack(spacing: 1) {
                        Text(RecordCopy.lastSail(last)).foregroundStyle(Tokens.inkSecondary(.dark))
                        Text(RecordCopy.lastLine(last)).foregroundStyle(Tokens.inkBody(.dark))
                    }
                    .font(.system(size: 12))
                } else {
                    VStack(spacing: 1) {
                        Text(RecordCopy.noSailsTitle).foregroundStyle(Tokens.inkSecondary(.dark))
                        Text(RecordCopy.noSailsBody).foregroundStyle(Tokens.inkBody(.dark))
                    }
                    .font(.system(size: 12))
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 14)
    }
}

// MARK: Recording

struct RecordingView: View {
    @Environment(RecordModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let s = model.stats
        VStack(spacing: 0) {
            RecordStyle.status(RecordCopy.recording, color: RecordStyle.green, dot: true)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(s?.speed.map { String(format: "%.1f", $0) } ?? "–")
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.inkPrimary(.dark))
                Text("kn")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Tokens.inkSecondary(.dark))
            }
            .padding(.top, 6)
            if dimmed {
                // Always-on: speed and elapsed only.
                label("up", RecordCopy.elapsed(s?.elapsed ?? 0))
                    .font(.system(size: 14, weight: .semibold))
            } else {
                HStack(spacing: 12) {
                    label("hdg", s?.heading.map { "\(Int($0.rounded()) % 360)°" } ?? "–")
                    label("up", RecordCopy.elapsed(s?.elapsed ?? 0))
                }
                .font(.system(size: 14, weight: .semibold))
                if let s {
                    Text("\(String(format: "%.1f", s.nm)) nm   top \(String(format: "%.1f", s.top?.kt ?? 0))   \(RecordCopy.liveTacks(s))")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(Tokens.inkSecondary(.dark))
                        .padding(.top, 3)
                }
                Spacer(minLength: 4)
                HoldToStop()
            }
            if dimmed { Spacer(minLength: 0) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 8)
        .padding(.bottom, 14)
    }

    private func label(_ key: String, _ value: String) -> Text {
        Text("\(key) ").foregroundStyle(Tokens.inkSecondary(.dark)) + Text(value).foregroundStyle(Tokens.inkBody(.dark)).monospacedDigit()
    }
}

/// 300 × 64 px pill: hold 1.5 s, the red fill sweeps left → right; an early release cancels and the fill snaps back.
struct HoldToStop: View {
    @Environment(RecordModel.self) private var model
    /// Screenshots: `WW_HOLD=0.4` draws the pill 40 % filled.
    private let frozen: Double? = ProcessInfo.processInfo.environment["WW_HOLD"].flatMap(Double.init)

    var body: some View {
        TimelineView(.animation(paused: model.holdStarted == nil)) { ctx in
            let p = frozen ?? model.holdProgress(at: ctx.date)
            ZStack(alignment: .leading) {
                Capsule().fill(RecordStyle.card)
                GeometryReader { g in
                    Rectangle().fill(RecordStyle.red.opacity(0.28)).frame(width: g.size.width * p)
                }
                .clipShape(Capsule())
                Capsule().stroke(RecordStyle.cardStroke, lineWidth: 1)
                Text(RecordCopy.holdToStop)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Tokens.inkPrimary(.dark))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(width: 150, height: 32)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard model.holdStarted == nil else { return }
                    model.holdBegan()
                    Task {
                        try? await Task.sleep(for: .seconds(RecordModel.holdDuration))
                        if await model.holdCommitIfDue() { WKInterfaceDevice.current().play(.click) }
                    }
                }
                .onEnded { _ in model.holdEnded() }
        )
        .accessibilityLabel(RecordCopy.holdToStop)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { Task { await model.stop() } }
    }
}

// MARK: Paused?

struct PausedPromptView: View {
    @Environment(RecordModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            RecordStyle.status(RecordCopy.pausedTitle, color: RecordStyle.amber)
            Spacer(minLength: 4)
            Text(RecordCopy.pausedLead)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Tokens.inkPrimary(.dark))
                .fixedSize(horizontal: false, vertical: true)
            Text(RecordCopy.pausedBody)
                .font(.system(size: 12))
                .foregroundStyle(Tokens.inkSecondary(.dark))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Spacer(minLength: 6)
            VStack(spacing: 8) {
                RecordStyle.pill(RecordCopy.keepRecording, filled: true) { model.keepRecording() }
                RecordStyle.pill(RecordCopy.stopAndSave) { Task { await model.stop() } }
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 8)
        .padding(.bottom, 14)
    }
}

// MARK: Saved (and recovered)

struct SavedView: View {
    let sail: RecordedSail
    let sync: RecordModel.SavedSync
    let recovered: Bool
    @Environment(RecordModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                RecordStyle.status(recovered ? RecordCopy.recoveredTitle : RecordCopy.saved)
                Text(recovered ? RecordCopy.recovered(sail) : RecordCopy.savedDate(sail))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Tokens.inkBody(.dark))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 4) {
                    tile("TIME", "\(sail.mins)", "min")
                    tile("DIST", String(format: "%.1f", sail.nm), "nm")
                    tile("TOP", String(format: "%.1f", sail.top), "kt")
                }
                Text(RecordCopy.turns(tacks: sail.tacks, gybes: sail.gybes, turns: sail.turns))
                    .font(.system(size: 12))
                    .foregroundStyle(Tokens.inkSecondary(.dark))
                if !recovered { syncLine }
                if recovered {
                    RecordStyle.pill(RecordCopy.save, filled: true) { model.saveRecovered() }
                    RecordStyle.pill(RecordCopy.discard) { model.discardRecovered() }
                } else {
                    RecordStyle.pill(RecordCopy.done) { model.done() }
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
    }

    private var syncLine: some View {
        HStack(alignment: .center, spacing: 6) {
            switch sync {
            case .synced:
                Text("✓ " + RecordCopy.synced).foregroundStyle(RecordStyle.green)
            case .rejected(let why):
                VStack(spacing: 1) {
                    Text(RecordCopy.rejected).foregroundStyle(Tokens.inkBody(.dark))
                    Text(why).foregroundStyle(Tokens.inkSecondary(.dark))
                }
            case .waiting:
                Circle()
                    .stroke(Tokens.inkSecondary(.dark), style: StrokeStyle(lineWidth: 1, dash: [2.5, 2.5]))
                    .frame(width: 8, height: 8)
                Text(RecordCopy.syncing).foregroundStyle(Tokens.inkSecondary(.dark))
            }
        }
        .font(.system(size: 12))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ label: String, _ value: String, _ unit: String) -> some View {
        VStack(spacing: 0) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .kerning(0.6)
                .foregroundStyle(Tokens.inkSecondary(.dark))
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value).font(.system(size: 18, weight: .heavy, design: .rounded))
                Text(unit).font(.system(size: 9, weight: .semibold)).foregroundStyle(Tokens.inkSecondary(.dark))
            }
            .foregroundStyle(Tokens.inkPrimary(.dark))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 8).fill(RecordStyle.card))
    }
}

// MARK: Fixtures

enum RecordFixture {
    /// `WW_PAGE=record WW_STATE=idle|recording|paused|stopped|synced|rejected|denied|playing` under `WW_FIXTURE=1`.
    /// `playing` runs the 7Q2K fixes at 60× from the start; the others freeze a state for screenshots.
    @MainActor static func model(environment env: [String: String]) -> RecordModel {
        let fixture = env["WW_FIXTURE"] == "1"
        let dir = recordingsDirectory(fixture: fixture)
        let state = env["WW_STATE"]
        let engine: RecordEngine = fixture ? FixtureRecordEngine(denial: state == "denied" ? .health : nil) : SailRecorder()
        let model = RecordModel(directory: dir, engine: engine)
        guard fixture else {
            model.recover()
            return model
        }
        let raw = SailFixtures.rawRecording7Q2K
        let fixes = raw?.fixes ?? []
        let start = raw?.header.start ?? Date()
        func stats(until t: Double) -> RecordingStats {
            var s = RecordingStats(start: start, windFrom: 110)
            for f in fixes where f.t <= t { s.add(f) }
            return s
        }
        var all = stats(until: .infinity)
        all.finish()
        let sail = RecordedSail(id: "fixture", tz: raw?.header.tz ?? "America/Los_Angeles", stats: all)
        switch state {
        case "recording": model.setFixture(phase: .recording, stats: stats(until: 681), last: sail)
        case "paused": model.setFixture(phase: .pausedPrompt, stats: stats(until: 681), last: sail)
        case "stopped": model.setFixture(phase: .saved(sail, sync: .waiting), stats: all, last: sail)
        case "synced": model.setFixture(phase: .saved(sail, sync: .synced), stats: all, last: sail)
        case "rejected": model.setFixture(phase: .saved(sail, sync: .rejected(WatchSync.reason(for: SailBuilder.BuildError.neverLeftTheDock)!)),
                                          stats: all, last: sail)
        case "recovered": model.setFixture(phase: .recovered(sail), last: sail)
        case "denied": model.setFixture(phase: .denied, last: sail)
        case "empty": model.setFixture(phase: .idle)
        default: model.setFixture(phase: .idle, last: sail)
        }
        return model
    }

    /// The watch's App Group `WindWatch/recordings/` (a temporary folder for fixtures).
    static func recordingsDirectory(fixture: Bool) -> URL {
        if fixture {
            return FileManager.default.temporaryDirectory.appendingPathComponent("recordings-fixture-\(UUID().uuidString)", isDirectory: true)
        }
        let prefix = Bundle.main.object(forInfoDictionaryKey: "WWBundlePrefix") as? String
        return AppGroupStore(groupID: prefix.map(AppGroupStore.groupID(bundlePrefix:))).directory
            .appendingPathComponent("recordings", isDirectory: true)
    }
}
