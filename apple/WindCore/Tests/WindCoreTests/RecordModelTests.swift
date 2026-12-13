import Foundation
import Testing
@testable import WindCore

/// replays-record 2/3 (dossier §3, §4.2, §6 slice 2): the Record page's state machine with a fake clock and engine.
@MainActor @Suite struct RecordModelTests {
    final class Clock { var t = Date(timeIntervalSince1970: 1_765_000_000) }

    /// Fixes are fed by the test; `stop` records what Health would get.
    final class ManualEngine: RecordEngine {
        var denial: RecordDenial?
        var stopped: Double?
        func start(at start: Date, onFix: @escaping @MainActor (SailRecording.Fix) -> Void) async throws {
            if let denial { throw denial }
        }
        func stop(distanceMeters: Double, end: Date) async { stopped = distanceMeters }
    }

    static func dir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("RecordModelTests-\(UUID().uuidString)", isDirectory: true)
    }

    func recording(_ engine: ManualEngine = ManualEngine(), clock: Clock = Clock(), dir: URL = dir()) async -> RecordModel {
        let m = RecordModel(directory: dir, engine: engine, tz: "America/Los_Angeles", now: { clock.t })
        await m.start(windFrom: 110)
        return m
    }

    /// `kt` for `seconds` from `from`, one fix a second, ~1 m apart northward.
    func feed(_ m: RecordModel, from: Double, seconds: Int, kt: Double) {
        for i in 0..<seconds {
            let t = from + Double(i)
            m.receive(.init(t: t, lat: 48.1 + t * 1e-5, lon: -122.77, kt: kt, heading: 0, hacc: 5))
        }
    }

    @Test func holdToStopCancelsOnEarlyRelease() async {
        let clock = Clock(), engine = ManualEngine()
        let m = await recording(engine, clock: clock)
        #expect(m.phase == .recording)
        m.holdBegan()
        clock.t += 1.0
        #expect(abs(m.holdProgress() - 1.0 / 1.5) < 1e-9)
        #expect(await m.holdCommitIfDue() == false)
        m.holdEnded() // released at 1.0 s
        #expect(m.holdProgress() == 0)    // the fill snaps back
        clock.t += 1.0
        #expect(await m.holdCommitIfDue() == false)
        #expect(m.phase == .recording)
        #expect(engine.stopped == nil)

        // Held the full 1.5 s: saved.
        m.holdBegan()
        clock.t += 1.5
        #expect(await m.holdCommitIfDue())
        guard case .saved(_, let synced) = m.phase else { Issue.record("not saved: \(m.phase)"); return }
        #expect(synced == false)
        #expect(engine.stopped != nil)
    }

    @Test func promptFiresOnceAtTenMinutes() async {
        let m = await recording()
        feed(m, from: 0, seconds: 60, kt: 5)
        feed(m, from: 60, seconds: 599, kt: 0.2)   // still since t = 60; 598 s at the last fix
        #expect(m.phase == .recording)
        feed(m, from: 659, seconds: 2, kt: 0.2)    // 600 s
        #expect(m.phase == .pausedPrompt)
        // Recording continues under the prompt; it does not fire again.
        feed(m, from: 661, seconds: 300, kt: 0.2)
        #expect(m.phase == .pausedPrompt)
        #expect(m.stats?.fixes == 961)
        // Keep recording: a new still period counts from scratch.
        m.keepRecording()
        #expect(m.phase == .recording)
        feed(m, from: 961, seconds: 500, kt: 0.2)
        #expect(m.phase == .recording)
        // Moving again, then still for ten more minutes: one more prompt.
        feed(m, from: 1461, seconds: 30, kt: 4)
        feed(m, from: 1491, seconds: 601, kt: 0.1)
        #expect(m.phase == .pausedPrompt)
    }

    @Test func stopAndSaveFromThePromptSavesAndRemembersTheLastSail() async throws {
        let d = Self.dir()
        let m = await recording(dir: d)
        feed(m, from: 0, seconds: 120, kt: 5)
        await m.stop()
        guard case .saved(let sail, _) = m.phase else { Issue.record("not saved"); return }
        #expect(sail.seconds == 119)
        #expect(sail.nm > 0)
        #expect(FileManager.default.fileExists(atPath: d.appendingPathComponent("\(sail.id).saved").path))
        m.done()
        #expect(m.phase == .idle)
        #expect(m.last == sail)
        // A new model (next launch) reads the last sail and finds nothing to recover.
        let again = RecordModel(directory: d, engine: ManualEngine())
        #expect(again.last == sail)
        again.recover()
        #expect(again.phase == .idle)
    }

    @Test func deniedStaysIdleWithNoFile() async throws {
        let engine = ManualEngine(); engine.denial = .health
        let d = Self.dir()
        let m = await recording(engine, dir: d)
        #expect(m.phase == .denied)
        #expect(try FileManager.default.contentsOfDirectory(atPath: d.path).isEmpty)
    }

    @Test func aCrashedRecordingIsOfferedThenSavedOrDiscarded() async throws {
        let d = Self.dir(), clock = Clock()
        let m = await recording(clock: clock, dir: d)
        feed(m, from: 0, seconds: 90, kt: 5)
        // "Crash": a new model over the same folder.
        let next = RecordModel(directory: d, engine: ManualEngine(), now: { clock.t })
        next.recover()
        guard case .recovered(let sail) = next.phase else { Issue.record("no recovery: \(next.phase)"); return }
        #expect(sail.seconds == 89)
        #expect(RecordCopy.recovered(sail).hasPrefix("Recovered sail · "))
        next.discardRecovered()
        #expect(next.phase == .idle)
        #expect(try FileManager.default.contentsOfDirectory(atPath: d.path).filter { $0.hasSuffix(".ndjson") }.isEmpty)
    }

    @Test func recoveryDropsFilesOlderThanAWeek() async throws {
        let d = Self.dir(), clock = Clock()
        let m = await recording(clock: clock, dir: d)
        feed(m, from: 0, seconds: 30, kt: 5)
        clock.t += 8 * 86_400
        let next = RecordModel(directory: d, engine: ManualEngine(), now: { clock.t })
        next.recover()
        #expect(next.phase == .idle)
        #expect(try FileManager.default.contentsOfDirectory(atPath: d.path).filter { $0.hasSuffix(".ndjson") }.isEmpty)
    }

    @Test func copy() {
        let s = RecordedSail(id: "x", start: ISO8601DateFormatter().date(from: "2026-12-05T19:04:09Z")!, tz: "America/Los_Angeles",
                             seconds: 3180, nm: 5.03, top: 8.7, tacks: 16, gybes: 1, turns: 20)
        #expect(RecordCopy.lastSail(s) == "Last sail Sat 5 Dec")
        #expect(RecordCopy.lastLine(s) == "53 min · 5.0 nm · 8.7 kt")
        #expect(RecordCopy.savedDate(s) == "Sat 5 Dec · 11:04")
        #expect(RecordCopy.turns(tacks: 16, gybes: 1, turns: 20) == "16 tacks · 1 gybe")
        #expect(RecordCopy.turns(tacks: nil, gybes: nil, turns: 20) == "≈ 20 tacks")
        #expect(RecordCopy.elapsed(681) == "11:21")
        #expect(RecordCopy.elapsed(3725) == "1:02:05")
    }

    @Test func fixtureEngineFeedsThe7Q2KFixes() async throws {
        let engine = FixtureRecordEngine(speed: 100_000)
        let m = RecordModel(directory: Self.dir(), engine: engine)
        await m.start(windFrom: 110)
        for _ in 0..<200 where (m.stats?.fixes ?? 0) < 100 { try await Task.sleep(for: .milliseconds(10)) }
        #expect((m.stats?.fixes ?? 0) >= 100)
        await m.stop()
        guard case .saved = m.phase else { Issue.record("not saved"); return }
    }
}
