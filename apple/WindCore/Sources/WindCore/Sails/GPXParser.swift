import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

// GPX import (docs/capabilities/replays-swift.md §4.1, slice 3): `<trkpt lat lon><time>` → `SailBuilder.Fix`.
// Every `<trkseg>` in a file is read in document order; several files of one outing go to
// `SailBuilder.build(gpx:)` together, which stitches them the way web/tools/build-sails.mjs does.
//
// GPX files are untrusted XML (replays-swift §5 #1). A GPX never needs a DTD, so any `<!DOCTYPE` or `<!ENTITY`
// is refused before the parser sees a byte (no entity expansion, internal or external). External entities
// stay off as well. Inputs are capped at 20 MB and 200 000 track points.

public enum GPXParser {
    public enum ParseError: Error, Equatable {
        case tooLarge
        case doctypeNotAllowed
        case tooManyPoints
        case noTrackPoints
        case malformed(String)
    }

    public static let maxBytes = 20 * 1024 * 1024
    public static let maxPoints = 200_000

    /// Fixes in document order: position and time only (`kt` / `heading` nil). Points without a time are skipped.
    public static func parse(_ data: Data) throws -> [SailBuilder.Fix] { try parse(data, maxPoints: maxPoints) }

    static func parse(_ data: Data, maxPoints: Int) throws -> [SailBuilder.Fix] {
        guard data.count <= maxBytes else { throw ParseError.tooLarge }
        if containsDeclaration(data) { throw ParseError.doctypeNotAllowed }
        let delegate = Delegate(maxPoints: maxPoints)
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.shouldProcessNamespaces = false
        parser.delegate = delegate
        let ok = parser.parse()
        if delegate.overflow { throw ParseError.tooManyPoints }
        if !ok { throw ParseError.malformed(parser.parserError.map { String(describing: $0) } ?? "unreadable XML") }
        guard !delegate.fixes.isEmpty else { throw ParseError.noTrackPoints }
        return delegate.fixes
    }

    /// `<!DOCTYPE` or `<!ENTITY` anywhere, case-insensitively.
    static func containsDeclaration(_ data: Data) -> Bool {
        let needles = ["<!doctype", "<!entity"].map { Array($0.utf8) }
        return data.withUnsafeBytes { (buf: UnsafeRawBufferPointer) -> Bool in
            let b = buf.bindMemory(to: UInt8.self)
            guard b.count >= 8 else { return false }
            var i = 0
            while i < b.count - 1 {
                if b[i] == 0x3C, b[i + 1] == 0x21 { // "<!"
                    for n in needles where i + n.count <= b.count {
                        var hit = true
                        for k in 2..<n.count where b[i + k] | 0x20 != n[k] { hit = false; break }
                        if hit { return true }
                    }
                }
                i += 1
            }
            return false
        }
    }

    static func date(_ s: String) -> Date? {
        let text = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let plain = ISO8601DateFormatter()
        if let d = plain.date(from: text) { return d }
        let frac = ISO8601DateFormatter()
        frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return frac.date(from: text)
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var fixes: [SailBuilder.Fix] = []
        var overflow = false
        let maxPoints: Int
        init(maxPoints: Int) { self.maxPoints = maxPoints }
        private var point: (lat: Double, lon: Double)?
        private var inTime = false
        private var time = ""
        private var seen = 0

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            switch local(name) {
            case "trkpt":
                seen += 1
                if seen > maxPoints { overflow = true; parser.abortParsing(); return }
                if let la = attributes["lat"].flatMap(Double.init), let lo = attributes["lon"].flatMap(Double.init),
                   (-90...90).contains(la), (-180...180).contains(lo) { point = (la, lo) } else { point = nil }
                time = ""
            case "time" where point != nil:
                inTime = true
                time = ""
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inTime && time.count < 64 { time += string }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch local(name) {
            case "time": inTime = false
            case "trkpt":
                if let p = point, let d = GPXParser.date(time) { fixes.append(.init(t: d.timeIntervalSince1970, lat: p.lat, lon: p.lon)) }
                point = nil
            default: break
            }
        }

        private func local(_ name: String) -> Substring { name.split(separator: ":").last ?? Substring(name) }
    }
}
