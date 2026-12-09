#if canImport(AVFoundation) && (os(iOS) || os(macOS))
import AVFoundation
import CoreVideo
import SwiftUI

/// Writes the 14 s replay as an MP4 (HANDOFF §2 "Ship it from the phone"): steps `SailCard` through
/// `frame(at:)` at 30 fps, renders each frame with `ImageRenderer`, and appends it to an
/// `AVAssetWriter`: H.264, 1080×1080, no audio, target < 4 MB. The still PNG is `stillPNG()`.
///
///     let url = try await SailReplayExporter(model: SailCardModel(track)).export(to: tmpURL)
@MainActor
public struct SailReplayExporter {
    public let model: SailCardModel
    public var fps: Int32 = 30
    public var side: Int = 1080
    /// ~1.6 Mbit/s keeps 14 s of a mostly static square well under 4 MB.
    public var bitRate: Int = 1_600_000

    public init(model: SailCardModel) { self.model = model }

    public enum ExportError: Error { case cannotAddInput, writerFailed(String), renderFailed }

    /// The still (the replay's last frame) as PNG data.
    public func stillPNG() -> Data? {
        guard let cg = render(at: SailCardLayout.duration) else { return nil }
        #if os(iOS)
        return UIImage(cgImage: cg).pngData()
        #else
        let rep = NSBitmapImageRep(cgImage: cg)
        return rep.representation(using: .png, properties: [:])
        #endif
    }

    func render(at t: Double) -> CGImage? {
        let r = ImageRenderer(content: SailCard(model: model, time: t).frame(width: CGFloat(side), height: CGFloat(side)))
        r.scale = 1
        r.proposedSize = ProposedViewSize(width: CGFloat(side), height: CGFloat(side))
        return r.cgImage
    }

    public func export(to url: URL) async throws -> URL {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: side, AVVideoHeightKey: side,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitRate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: Int(fps) * 2,
            ],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: side, kCVPixelBufferHeightKey as String: side,
        ])
        guard writer.canAdd(input) else { throw ExportError.cannotAddInput }
        writer.add(input)
        guard writer.startWriting() else { throw ExportError.writerFailed(writer.error?.localizedDescription ?? "start") }
        writer.startSession(atSourceTime: .zero)

        let frames = Int((SailCardLayout.duration * Double(fps)).rounded())
        for k in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            guard let cg = render(at: Double(k) / Double(fps)), let pool = adaptor.pixelBufferPool else { throw ExportError.renderFailed }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let pb = buffer else { throw ExportError.renderFailed }
            CVPixelBufferLockBaseAddress(pb, [])
            let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: side, height: side, bitsPerComponent: 8,
                                bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            CVPixelBufferUnlockBaseAddress(pb, [])
            adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: fps))
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw ExportError.writerFailed(writer.error?.localizedDescription ?? "finish") }
        return url
    }
}
#endif
