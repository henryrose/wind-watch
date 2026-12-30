import Foundation
import Testing
@testable import WindCore

/// replays-record 3/3 (§4.2–4.3, §6 slice 3): `PhoneWatchSession`'s routing, the watch's sender with a fake session, the
/// phone's receiver (a malformed file is discarded without throwing) and the list's sync row.
@MainActor
@Suite struct WatchSyncTests {
    final class FakeTransport: RecordingTransport {
        var canSend = true
        var inFlight: Set<String> = []
        var sent: [(URL, [String: Any])] = []
        var contexts: [[String: Any]] = []
        func send(file: URL, metadata: [String: Any]) {
            sent.append((file, metadata))
            if let id = metadata["id"] as? String { inFlight.insert(id) }
        }
        func publish(context: [String: Any]) { contexts.append(context) }
    }

    static func sail(_ id: String, start: Date, windFrom: Double? = 110) -> RecordedSail {
        RecordedSail(id: id, start: start, tz: "America/Los_Angeles", seconds: 3180, nm: 5, top: 8.7, tacks: 16, gybes: 1, turns: 17, windFrom: windFrom)
    }

    /// A saved recording the way `RecordModel` leaves it: `<id>.ndjson` + `<id>.saved`.
    static func saved(_ dir: URL, id: String, start: Date) throws {
        _ = try SailRecordingTests.writeFixture(to: dir, id: id)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        try e.encode(sail(id, start: start)).write(to: dir.appendingPathComponent("\(id).saved"))
    }

    // MARK: Routing

    @Test func routesContextsMessagesAndFiles() throws {
        let prefs = LocationSettings.fixture(count: 3)
        #expect(WatchSync.route(context: LocationSettings.applicationContext(prefs)) == [.locations])
        let x = WatchSync.Sending(id: "a", start: Date(timeIntervalSince1970: 1_765_000_000), tz: "UTC", seconds: 60, bytes: 10)
        #expect(WatchSync.route(context: WatchSync.context(pending: 2, sending: x)) == [.pending(2, x)])
        #expect(WatchSync.route(context: WatchSync.context(pending: 0, sending: nil)) == [.pending(0, nil)])
        #expect(WatchSync.route(context: [:]) == [])
        #expect(WatchSync.route(message: [WatchSync.syncNowKey: true]) == .syncNow)
        #expect(WatchSync.route(message: ["other": 1]) == .ignore)
        let m = WatchSync.metadata(for: Self.sail("r1", start: x.start), bytes: 1234)
        #expect(WatchSync.route(fileMetadata: m) == .recording(id: "r1", windFrom: 110))
        #expect(WatchSync.route(fileMetadata: WatchSync.metadata(for: Self.sail("r2", start: x.start, windFrom: nil), bytes: 1)) == .recording(id: "r2", windFrom: nil))
        #expect(WatchSync.route(fileMetadata: nil) == .ignore)
        #expect(WatchSync.route(fileMetadata: ["kind": "other", "id": "x"]) == .ignore)
        #expect(WatchSync.route(userInfo: WatchSync.userInfo(id: "r1", ack: .saved)) == .ack(id: "r1", .saved))
        #expect(WatchSync.route(userInfo: WatchSync.userInfo(id: "r1", ack: .rejected("why"))) == .ack(id: "r1", .rejected("why")))
        #expect(WatchSync.route(userInfo: [WatchSync.ackKey: "r1", WatchSync.ackResultKey: "maybe"]) == .ignore)
        #expect(WatchSync.route(userInfo: [:]) == .ignore)
    }

    // MARK: Watch: sender

    @Test func senderQueuesSavedRecordingsOnceAndCleansUpOnlyAfterThePhonesAck() throws {
        let dir = SailRecordingTests.tempDir()
        let t0 = Date(timeIntervalSince1970: 1_765_000_000)
        try Self.saved(dir, id: "older", start: t0)
        try Self.saved(dir, id: "newer", start: t0.addingTimeInterval(86_400))
        _ = try SailRecordingTests.writeFixture(to: dir, id: "crashed") // no .saved: recovery's, not the sender's
        let t = FakeTransport()
        let sender = SyncSender(directory: dir, transport: t)
        var synced: [String] = []
        sender.onSynced = { synced.append($0) }

        #expect(sender.waiting().map(\.sail.id) == ["older", "newer"])
        sender.retry()
        #expect(t.sent.map { $0.1["id"] as? String } == ["older", "newer"])
        #expect((t.sent[0].1["bytes"] as? Int ?? 0) > 1000)
        #expect(WatchSync.route(context: t.contexts.last!) == [.pending(2, WatchSync.Sending(id: "older", start: t0, tz: "America/Los_Angeles", seconds: 3180, bytes: t.sent[0].1["bytes"] as! Int))])
        sender.retry() // both in flight: nothing new is queued
        #expect(t.sent.count == 2)

        // The transfer landing is not the phone keeping it: nothing is deleted, and it isn't re-sent for 5 min.
        sender.finished(id: "older", error: nil, now: t0)
        t.inFlight.remove("older")
        #expect(synced.isEmpty)
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("older.ndjson").path))
        #expect(sender.waiting().map(\.sail.id) == ["older", "newer"])
        sender.retry(now: t0.addingTimeInterval(60))
        #expect(t.sent.count == 2)
        sender.retry(now: t0.addingTimeInterval(SyncSender.resendAfter + 1)) // no ack: the phone may never have saved it
        #expect(t.sent.count == 3 && t.sent.last.map { $0.1["id"] as? String } == "older")

        sender.acked(id: "older", .saved)
        #expect(synced == ["older"])
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("older.done").path))
        for ext in ["ndjson", "saved", "sent"] {
            #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("older.\(ext)").path))
        }
        #expect(sender.waiting().map(\.sail.id) == ["newer"])
        #expect(t.contexts.last?[WatchSync.pendingKey] as? Int == 1)

        sender.finished(id: "newer", error: URLError(.timedOut)) // failed: kept for the next retry
        #expect(synced == ["older"])
        #expect(sender.waiting().map(\.sail.id) == ["newer"])
        t.inFlight = []
        sender.retry()
        #expect(t.sent.last.map { $0.1["id"] as? String } == "newer")

        // Too short on the phone: finished on the watch too, with the reason for the Saved screen.
        var rejected: [(String, String)] = []
        sender.onRejected = { rejected.append(($0, $1)) }
        sender.acked(id: "newer", .rejected("It never got 100 m from where you started"))
        #expect(rejected.map(\.0) == ["newer"] && rejected.first?.1 == "It never got 100 m from where you started")
        #expect(synced == ["older"])
        #expect(sender.waiting().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("newer.ndjson").path))
        sender.acked(id: "../x", .saved) // a path in the id is ignored
        #expect(synced == ["older"])
    }

    @Test func senderDoesNothingWithoutASession() throws {
        let dir = SailRecordingTests.tempDir()
        try Self.saved(dir, id: "a", start: Date())
        let t = FakeTransport()
        t.canSend = false
        SyncSender(directory: dir, transport: t).retry()
        #expect(t.sent.isEmpty && t.contexts.isEmpty)
    }

    @Test func savingARecordingHandsItToTheSender() async throws {
        let dir = SailRecordingTests.tempDir()
        let model = RecordModel(directory: dir, engine: FixtureRecordEngine(speed: 1_000_000))
        var handed: RecordedSail?
        model.onSaved = { handed = $0 }
        await model.start(windFrom: 110)
        try await Task.sleep(for: .milliseconds(200))
        await model.stop()
        let sail = try #require(handed)
        #expect(sail.windFrom == 110)
        let t = FakeTransport()
        let sender = SyncSender(directory: dir, transport: t)
        sender.onSynced = { model.markSynced(id: $0) }
        sender.retry()
        #expect(t.sent.map { $0.1["id"] as? String } == [sail.id])
        sender.finished(id: sail.id, error: nil)
        #expect(model.phase == .saved(sail, sync: .waiting)) // delivered, not yet kept
        sender.acked(id: sail.id, .saved)
        #expect(model.phase == .saved(sail, sync: .synced))
        model.recover() // nothing left to offer
        #expect(model.phase == .saved(sail, sync: .synced))
    }

    // MARK: iPhone: receiver

    @Test func receiverImportsAWatchSailAndDiscardsAMalformedFile() async throws {
        let dir = SailRecordingTests.tempDir()
        let store = SailStore(directory: dir.appendingPathComponent("sails"))
        let now = Date(timeIntervalSince1970: 1_765_100_000)
        let url = try SailRecordingTests.writeFixture(to: dir.appendingPathComponent("in"), id: "rec-1")
        let pt = SavedLocation(id: UUID(), name: "Port Townsend Bay", lat: 48.11, lon: -122.76, tz: "America/Los_Angeles")
        let meta = WatchSync.metadata(for: Self.sail("rec-1", start: now), bytes: 1)
        guard case .recording(_, let wind) = WatchSync.route(fileMetadata: meta) else { Issue.record("not a recording"); return }
        let outcome = await SyncReceiver.receive(url, windFrom: wind, store: store, locations: [pt], fallbackVenue: "Marrowstone Pt",
                                                 now: now, thumbnail: SailStoreTests.fakeThumb)
        #expect(outcome.ack == .saved)
        let row = outcome.summary
        #expect(row?.source == .watch)
        #expect(row?.venue == "Port Townsend Bay")
        #expect(row?.tacks != nil) // windFrom from the metadata splits tacks from gybes
        #expect(!FileManager.default.fileExists(atPath: url.path))

        let bad = dir.appendingPathComponent("in/bad.ndjson")
        try Data("not a recording\n[1,2\n".utf8).write(to: bad)
        let none = await SyncReceiver.receive(bad, windFrom: nil, store: store, locations: [], fallbackVenue: "X",
                                              now: now.addingTimeInterval(60), thumbnail: SailStoreTests.fakeThumb)
        #expect(none == .unreadable && none.ack == nil) // no ack: the watch sends it again
        #expect(!FileManager.default.fileExists(atPath: bad.path))
        #expect(await store.all().count == 1)
        let s = await store.syncState()
        #expect(s.lastFailure == now.addingTimeInterval(60))
        #expect(WatchSync.row(s, now: now.addingTimeInterval(120)) == .failed(title: "Couldn't read a sail from your watch", detail: "Tap to sync now"))
    }

    /// The bug behind this test: a short recording reached the phone, was thrown away without a word, and the watch had
    /// already deleted its copy and said `On your iPhone`.
    @Test func receiverRejectsARecordingThatNeverLeftTheDockWithTheReason() async throws {
        let dir = SailRecordingTests.tempDir()
        let store = SailStore(directory: dir.appendingPathComponent("sails"))
        let now = Date(timeIntervalSince1970: 1_765_100_000)
        let start = Date(timeIntervalSince1970: 1_765_000_000)
        // Ten minutes shuffling round the dock: never more than ~40 m from the start.
        let fixes = (0..<120).map { i in
            SailRecording.Fix(t: Double(i) * 5, lat: 48.1100 + 0.0003 * sin(Double(i) / 6), lon: -122.7600 + 0.0003 * cos(Double(i) / 6),
                              kt: 1.5, heading: 90, hacc: 5)
        }
        let w = try SailRecording.Writer(directory: dir.appendingPathComponent("in"), header: .init(id: "dock-1", start: start, tz: "America/Los_Angeles"))
        for f in fixes { try w.append(f) }
        try w.close()
        let url = w.url
        let outcome = await SyncReceiver.receive(url, windFrom: 110, store: store, locations: [], fallbackVenue: "X",
                                                 now: now, thumbnail: SailStoreTests.fakeThumb)
        #expect(outcome == .rejected("It never got 100 m from where you started"))
        #expect(outcome.ack == .rejected("It never got 100 m from where you started"))
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(await store.all().isEmpty)
        let s = await store.syncState()
        #expect(WatchSync.row(s, now: now.addingTimeInterval(30))
                == .failed(title: "A sail from your watch was too short for a replay", detail: "It never got 100 m from where you started"))
    }

    // MARK: Rows

    @Test func listRowsMatchThePhoneSyncRowsArtboard() {
        let now = Date(timeIntervalSince1970: 1_765_100_000)
        let start = ISO8601DateFormatter().date(from: "2026-12-05T19:04:09Z")!
        let x = WatchSync.Sending(id: "a", start: start, tz: "America/Los_Angeles", seconds: 53 * 60, bytes: 1_200_000)
        #expect(WatchSync.row(.init(), now: now) == nil)
        #expect(WatchSync.row(.init(pendingFromWatch: 1, sending: x), now: now)
                == .syncing(title: "Syncing from your watch…", detail: "Sat 5 Dec · 53 min · 1.2 MB · about 20 s"))
        #expect(WatchSync.row(.init(pendingFromWatch: 1), now: now)
                == .waiting(title: "1 sail waiting on your watch", detail: "Open Wind Watch on the watch with your iPhone nearby"))
        #expect(WatchSync.row(.init(pendingFromWatch: 2, lastSync: now), now: now)
                == .waiting(title: "2 sails waiting on your watch", detail: "Open Wind Watch on the watch with your iPhone nearby"))
        #expect(WatchSync.row(.init(lastSync: now.addingTimeInterval(-120)), now: now)
                == .synced(title: "Synced 2 min ago", detail: "Tap to sync now"))
        #expect(WatchSync.ago(now.addingTimeInterval(-10), now: now) == "just now")
        #expect(WatchSync.ago(now.addingTimeInterval(-7200), now: now) == "2 h ago")
        #expect(WatchSync.ago(now.addingTimeInterval(-86_400), now: now) == "1 day ago")
    }
}
