import Foundation
import WatchConnectivity
import WidgetKit
import WindCore

/// The one `WCSessionDelegate` on each side (DESIGN §7, §14; replays-record §4.2–4.3). What arrives is routed by
/// `WatchSync.route` (WindCore, tested):
///
/// - **Location list, phone → watch** (application context). The iPhone is the editor: every local change pushes the
///   whole list plus the selected id, and the latest context is re-sent on activation so a newly paired watch catches
///   up. The watch applies whatever arrives, so the phone wins over a row picked on the wrist.
/// - **Sails, watch → phone.** The watch's `SyncSender` queues each saved recording with `transferFile` and reports
///   how many are waiting in its own application context. The phone builds each file into a sail (`SyncReceiver`) and
///   answers with `transferUserInfo` (`WatchSync.userInfo(id:ack:)`: saved, or rejected with the reason). Only that
///   answer lets the watch delete its copy; a finished transfer alone just holds off a resend for 5 min. Opening Sail
///   Replays and `Tap to sync now` send a message that makes the watch retry.
///
/// Compiled into the two apps only; the widget extension reads the shared defaults instead.
@MainActor
final class PhoneWatchSession: NSObject, WCSessionDelegate {
    private let session: ForecastSession
    private let wc: WCSession?
    #if os(iOS)
    private let sails: SailLibrary
    #else
    let sender: SyncSender
    #endif

    #if os(iOS)
    init(session: ForecastSession, sails: SailLibrary) {
        self.session = session
        self.sails = sails
        self.wc = WCSession.isSupported() ? WCSession.default : nil
        super.init()
        guard let wc else { return }
        wc.delegate = self
        wc.activate()
        session.onPreferencesChanged = { [weak self] prefs in self?.push(prefs) }
        sails.requestSync = { [weak self] in self?.syncNow() }
    }
    #else
    init(session: ForecastSession, recorder: RecordModel) {
        self.session = session
        self.wc = WCSession.isSupported() ? WCSession.default : nil
        self.sender = SyncSender(directory: recorder.directory)
        super.init()
        sender.transport = self
        sender.onSynced = { [weak recorder] id in recorder?.markSynced(id: id) }
        sender.onRejected = { [weak recorder] id, why in recorder?.markRejected(id: id, reason: why) }
        recorder.onSaved = { [weak self] _ in self?.sender.retry() }
        guard let wc else { return }
        wc.delegate = self
        wc.activate()
    }
    #endif

    #if os(iOS)
    /// Sends the preference to the watch; silently a no-op until the session is activated.
    func push(_ prefs: LocationSettings.Preferences) {
        guard let wc, wc.activationState == .activated else { return }
        try? wc.updateApplicationContext(LocationSettings.applicationContext(prefs))
    }

    /// `Tap to sync now`: ask the watch to retry (only while it is reachable; otherwise the row already says so).
    func syncNow() {
        guard let wc, wc.activationState == .activated, wc.isReachable else { return }
        wc.sendMessage([WatchSync.syncNowKey: true], replyHandler: nil, errorHandler: nil)
    }

    private func receive(_ url: URL, id: String, windFrom: Double?) async {
        let selected = session.preferences.selected.name
        let outcome = await sails.receiveFromWatch(url, windFrom: windFrom, locations: session.preferences.locations, fallbackVenue: selected)
        // No ack for an unreadable file: the watch sends it again.
        guard let ack = outcome.ack, let wc, wc.activationState == .activated else { return }
        wc.transferUserInfo(WatchSync.userInfo(id: id, ack: ack))
    }
    #else
    /// Watch side: persist, reload, and refetch when the active location changed.
    private func apply(_ prefs: LocationSettings.Preferences) {
        // The phone's list, with this watch's own GPS fix for "Current Location".
        LocationSettings.save(prefs.keepingFix(of: session.preferences), to: session.defaults)
        guard session.reloadPreferences() else { return }
        Task {
            if await session.refreshIfNeeded(force: true) {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    /// Foreground: anything saved and not yet on the phone goes again.
    func retry() { sender.retry() }
    #endif

    /// One context from the other side, already decoded off the main actor.
    private func route(_ routes: [WatchSync.Route], prefs: LocationSettings.Preferences?) {
        for r in routes {
            switch r {
            case .locations:
                #if os(watchOS)
                if let prefs { apply(prefs) }
                #endif
            case .pending(let n, let sending):
                #if os(iOS)
                Task { await sails.watchReported(pending: n, sending: sending) }
                #endif
                _ = (n, sending)
            default: break
            }
        }
    }

    // MARK: - WCSessionDelegate (called off the main actor; decode first, then hop)

    nonisolated func session(_ wcSession: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {
        guard state == .activated else { return }
        let received = wcSession.receivedApplicationContext
        let routes = WatchSync.route(context: received)
        let prefs = routes.contains(.locations) ? LocationSettings.preferences(fromApplicationContext: received) : nil
        Task { @MainActor in
            #if os(iOS)
            self.push(self.session.preferences)
            #else
            self.sender.retry()
            #endif
            self.route(routes, prefs: prefs)
        }
    }

    nonisolated func session(_ wcSession: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let routes = WatchSync.route(context: applicationContext)
        let prefs = routes.contains(.locations) ? LocationSettings.preferences(fromApplicationContext: applicationContext) : nil
        Task { @MainActor in self.route(routes, prefs: prefs) }
    }

    nonisolated func session(_ wcSession: WCSession, didReceiveMessage message: [String: Any]) {
        guard WatchSync.route(message: message) == .syncNow else { return }
        #if os(watchOS)
        Task { @MainActor in self.sender.retry() }
        #endif
    }

    nonisolated func sessionReachabilityDidChange(_ wcSession: WCSession) {
        #if os(watchOS)
        Task { @MainActor in self.sender.retry() }
        #endif
    }

    #if os(iOS)
    /// A recording from the watch. The system deletes `file.fileURL` when this returns, so it is moved first.
    nonisolated func session(_ wcSession: WCSession, didReceive file: WCSessionFile) {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("watch-\(UUID().uuidString).ndjson")
        guard (try? FileManager.default.moveItem(at: file.fileURL, to: tmp)) != nil
            || (try? FileManager.default.copyItem(at: file.fileURL, to: tmp)) != nil else { return }
        // Decoded here (plist values aren't Sendable); a file that isn't a recording is dropped.
        guard case .recording(let id, let wind) = WatchSync.route(fileMetadata: file.metadata) else {
            try? FileManager.default.removeItem(at: tmp)
            return
        }
        Task { @MainActor in await self.receive(tmp, id: id, windFrom: wind) }
    }

    nonisolated func sessionDidBecomeInactive(_ wcSession: WCSession) {}

    nonisolated func sessionDidDeactivate(_ wcSession: WCSession) {
        wcSession.activate() // a different watch was paired; re-activate for it
    }
    #else
    /// The phone's ack for one recording.
    nonisolated func session(_ wcSession: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard case .ack(let id, let ack) = WatchSync.route(userInfo: userInfo) else { return }
        Task { @MainActor in self.sender.acked(id: id, ack) }
    }

    nonisolated func session(_ wcSession: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: (any Error)?) {
        let id = fileTransfer.file.metadata?["id"] as? String
        let failed = error != nil
        Task { @MainActor in
            guard let id else { return }
            self.sender.finished(id: id, error: failed ? CocoaError(.fileWriteUnknown) : nil)
        }
    }
    #endif
}

#if os(watchOS)
extension PhoneWatchSession: RecordingTransport {
    var canSend: Bool {
        guard let wc else { return false }
        return wc.activationState == .activated && wc.isCompanionAppInstalled
    }

    var inFlight: Set<String> {
        Set(wc?.outstandingFileTransfers.compactMap { $0.file.metadata?["id"] as? String } ?? [])
    }

    func send(file: URL, metadata: [String: Any]) {
        _ = wc?.transferFile(file, metadata: metadata)
    }

    func publish(context: [String: Any]) {
        try? wc?.updateApplicationContext(context)
    }
}
#endif
