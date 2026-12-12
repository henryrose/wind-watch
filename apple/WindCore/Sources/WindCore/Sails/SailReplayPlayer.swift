import SwiftUI

/// The Sail card with its 14 s replay (docs/design/sail-replays/HANDOFF.md §2; dossier
/// docs/capabilities/replays-swift.md §4.1). It shows the still until tapped, then drives `SailCard`'s
/// `time` from a `TimelineView(.animation)` for 14 s and comes back to the still; tapping again replays.
///
/// With Reduce Motion on it never animates: the still has a Play button that steps the replay in 2 s
/// jumps (0, 2, 4 … 14) and then returns to the still, so the counters and dots can still be followed.
///
///     SailReplayPlayer(model: SailCardModel(track)) { playing in … }
public struct SailReplayPlayer: View {
    public let model: SailCardModel
    var onPlayingChange: ((Bool) -> Void)?

    @State private var startedAt: Date?
    @State private var stepped: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: SailCardModel, autoplay: Bool = false, onPlayingChange: ((Bool) -> Void)? = nil) {
        self.model = model
        self.onPlayingChange = onPlayingChange
        _startedAt = State(initialValue: autoplay ? Date() : nil)
    }

    /// The Reduce Motion jump. nil is the still.
    public static let step: Double = 2

    /// Next Reduce Motion frame after `t`: still → 0 → 2 → … → 14 → still.
    public static func nextStep(after t: Double?) -> Double? {
        guard let t else { return 0 }
        if t >= SailCardLayout.duration { return nil }
        return Swift.min(SailCardLayout.duration, t + step)
    }

    /// Replay time for `elapsed` seconds since the tap, nil once the 14 s are over (back to the still).
    public static func time(elapsed: Double) -> Double? {
        elapsed < SailCardLayout.duration ? Swift.max(0, elapsed) : nil
    }

    public var isPlaying: Bool { reduceMotion ? stepped != nil : startedAt != nil }

    public var body: some View {
        Group {
            if reduceMotion {
                SailCard(model: model, time: stepped ?? SailCardLayout.duration)
                    .overlay(alignment: .bottomTrailing) { stepButton }
            } else if let start = startedAt {
                TimelineView(.animation) { context in
                    SailCard(model: model, time: Self.time(elapsed: context.date.timeIntervalSince(start)) ?? SailCardLayout.duration)
                }
                .task(id: start) {
                    try? await Task.sleep(for: .seconds(SailCardLayout.duration))
                    if startedAt == start { startedAt = nil }
                }
            } else {
                SailCard(model: model)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if !reduceMotion { startedAt = Date() } }
        .accessibilityAddTraits(.startsMediaSession)
        .accessibilityHint(reduceMotion ? "" : "Plays the 14 second replay")
        .onChange(of: isPlaying) { _, playing in onPlayingChange?(playing) }
    }

    private var stepButton: some View {
        Button {
            stepped = Self.nextStep(after: stepped)
        } label: {
            Label(stepped == nil ? "Play" : "Next", systemImage: stepped == nil ? "play.fill" : "forward.frame.fill")
                .font(.headline)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(12)
        .accessibilityLabel(stepped == nil ? "Play replay in steps" : "Next step, \(Int(stepped ?? 0)) seconds")
    }
}

#if DEBUG
#Preview("SailReplayPlayer · tap to play") {
    if let t = try? SailTrack.load(fixture: "sail-7Q2K") {
        SailReplayPlayer(model: SailCardModel(t)).frame(width: 360, height: 360)
    }
}
#endif
