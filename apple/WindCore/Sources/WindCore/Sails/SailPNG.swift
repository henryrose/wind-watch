import Foundation

/// PNG clean-up for the share sheet (dossier docs/capabilities/replays-swift.md §5.3). Apple's encoders
/// (`pngData()`, `NSBitmapImageRep`) add an `eXIf` chunk (today only colour space and pixel size). The card
/// must carry nothing that could hold a place or a time, so the metadata chunks are dropped. Each PNG chunk
/// has its own CRC, so removing whole chunks leaves a valid file.
public enum SailPNG {
    /// Chunks removed: EXIF, the three text kinds, and the modification time.
    public static let droppedChunks: Set<String> = ["eXIf", "tEXt", "iTXt", "zTXt", "tIME"]

    /// `png` without metadata chunks; the input unchanged when it is not a well-formed PNG.
    public static func strippingMetadata(_ png: Data) -> Data {
        let b = [UInt8](png)
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard b.count >= 8, Array(b[0..<8]) == signature else { return png }
        var out = signature
        var i = 8
        while i + 12 <= b.count {
            let len = Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3])
            let end = i + 12 + len
            guard len >= 0, end <= b.count else { return png }
            let type = String(bytes: b[(i + 4)..<(i + 8)], encoding: .ascii) ?? ""
            if !droppedChunks.contains(type) { out.append(contentsOf: b[i..<end]) }
            i = end
            if type == "IEND" { break }
        }
        return Data(out)
    }
}
