#if canImport(AVFoundation) && (os(iOS) || os(macOS))
import AVFoundation
import CoreVideo
import SwiftUI

/// Writes the 14 s replay as an MP4 (HANDOFF §2 "Ship it from the phone"): steps `SailCard` through
/// `frame(at:)` at 30 fps, renders each frame with `ImageRenderer`, and appends it to an
/// `AVAssetWriter`: H.264 High, 1080×1080, 30 fps × 14 s = 420 frames, no audio, target < 2.5 MB. The still PNG
/// is `stillPNG()`. Nothing that could carry a location is written: `ImageRenderer` output has no EXIF and the
/// writer gets no `AVMetadataItem`s (security §5.3). `ImageRenderer` needs the main actor, so the export runs
/// there and yields between frames; `progress` gets 0…1 for the share sheet.
///
///     let url = try await SailReplayExporter(model: SailCardModel(track)).exportMP4(to: tmpURL) { p in … }
@MainActor
public struct SailReplayExporter {
    public let model: SailCardModel
    public var fps: Int32 = 30
    public var side: Int = 1080
    /// ~1.2 Mbit/s keeps 14 s of a mostly static square under 2.5 MB.
    public var bitRate: Int = 1_200_000

    public init(model: SailCardModel) { self.model = model }

    public enum ExportError: Error { case cannotAddInput, writerFailed(String), renderFailed }

    /// The still of `track` as PNG data.
    public static func stillPNG(_ track: SailTrack) -> Data? { SailReplayExporter(model: SailCardModel(track)).stillPNG() }

    /// The still (the replay's last frame) as PNG data.
    public func stillPNG() -> Data? {
        guard let cg = render(at: SailCardLayout.duration) else { return nil }
        #if os(iOS)
        let png = UIImage(cgImage: cg).pngData()
        #else
        let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        #endif
        return png.map(SailPNG.strippingMetadata)
    }

    func render(at t: Double) -> CGImage? {
        let r = ImageRenderer(content: SailCard(model: model, time: t).frame(width: CGFloat(side), height: CGFloat(side)))
        r.scale = 1
        r.proposedSize = ProposedViewSize(width: CGFloat(side), height: CGFloat(side))
        return r.cgImage
    }

    /// Same as `exportMP4(to:progress:)` without progress.
    public func export(to url: URL) async throws -> URL { try await exportMP4(to: url, progress: nil) }

    public func exportMP4(to url: URL, progress: ((Double) -> Void)?) async throws -> URL {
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
            // Cancelling the task (the share sheet's Cancel) stops the export; the partial file is removed.
            if Task.isCancelled {
                writer.cancelWriting()
                try? FileManager.default.removeItem(at: url)
                throw CancellationError()
            }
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
            progress?(Double(k + 1) / Double(frames))
            await Task.yield()
        }
        input.markAsFinished()
        // The last frame lasts its 1/30 s, so the file is exactly 14 s.
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames), timescale: fps))
        await writer.finishWriting()
        if writer.status != .completed { throw ExportError.writerFailed(writer.error?.localizedDescription ?? "finish") }
        return url
    }
}
#endif
