import Foundation
import SwiftUI
import Testing
@testable import WindCore

/// run-label 1/1: `Copy.runHint` says exactly what the web's `runHint` says (device wording), read from the one
/// shared file `fixtures/run-hints.json` (web/test/derive.test.js reads it too).
struct CopyTests {
    struct Hints: Decodable {
        struct Case: Decodable { let model: String; let runAt: String; let tz: String; let run: String; let text: String }
        let cases: [Case]
    }

    static func hints() throws -> Hints {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../").standardized
        return try JSONDecoder().decode(Hints.self, from: Data(contentsOf: repo.appendingPathComponent("fixtures/run-hints.json")))
    }

    @Test func runHintMatchesWebFixtures() throws {
        let cases = try Self.hints().cases
        #expect(cases.count == 4)
        let iso = ISO8601DateFormatter()
        for c in cases {
            let runAt = try #require(iso.date(from: c.runAt))
            let tz = try #require(TimeZone(identifier: c.tz))
            let model = ForecastModel(payloadModel: c.model)
            #expect(Copy.runHint(model: model, runAt: runAt, tz: tz) == c.text, "\(c.run)")
            #expect(Forecast.runLabel(latest: runAt, model: model.label) == c.run)
        }
    }

    /// About's model paragraph and the popover end on the same sentence.
    @Test func modelParagraphEndsLikeTheHint() throws {
        #expect(Copy.modelParagraph.hasSuffix(Copy.asOfSentence))
        let c = try #require(try Self.hints().cases.first)
        #expect(c.text.hasSuffix(Copy.asOfSentence))
    }
}

/// The iPhone trust line splits around the run so only `HRRR 15Z` is tappable; the watch keeps one Text.
@MainActor
struct TrustRunSplitTests {
    @Test func splitsAroundTheRun() throws {
        let f = try Fixture.forecast()
        let now = f.start.addingTimeInterval(30 * 60)
        let line = TrustLineView(state: .fresh, forecast: f, now: now, suffix: "ends Fri 5am", runLabel: { AnyView($0) })
        let split = try #require(line.runSplit)
        #expect(split.run == f.run && split.run.hasPrefix("HRRR "))
        #expect(split.before + split.run == TrustLine.text(state: .fresh, forecast: f, now: now))
        _ = line.body
        // No run on the line (first run, offline text) → no split; the watch passes no runLabel at all.
        #expect(TrustLineView(state: .firstRun, forecast: nil, now: now, runLabel: { AnyView($0) }).runSplit == nil)
        _ = TrustLineView(state: .fresh, forecast: f, now: now, compact: true).body
    }
}
