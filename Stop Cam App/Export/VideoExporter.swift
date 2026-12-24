import AVFoundation
import UIKit

/// フレーム配列から指定した FPS の MP4 動画を書き出すクラス
final class VideoExporter {
    enum ExportError: LocalizedError {
        case emptyFrames
        case writerSetupFailed
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .emptyFrames:
                return "書き出すフレームがありません"
            case .writerSetupFailed:
                return "動画書き出しの初期化に失敗しました"
            case .failed(let msg):
                return msg
            }
        }
    }

    /// 画像配列から MP4 ファイルを一時ディレクトリに生成し、URL を返す
    static func exportMP4(
        frames: [UIImage],
        fps: Int,
        progressHandler: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard let first = frames.first, !frames.isEmpty else {
            throw ExportError.emptyFrames
        }

        let safeFPS = max(1, min(fps, 60))
        let targetSize = evenVideoSize(from: first.size, maxDimension: 1920)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("StopCam_\(UUID().uuidString).mp4")

        try? FileManager.default.removeItem(at: outputURL)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(targetSize.width),
            AVVideoHeightKey: Int(targetSize.height)
        ]

        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        writerInput.expectsMediaDataInRealTime = false

        let pixelBufferAttrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32ARGB),
            kCVPixelBufferWidthKey as String: Int(targetSize.width),
            kCVPixelBufferHeightKey as String: Int(targetSize.height)
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: writerInput,
            sourcePixelBufferAttributes: pixelBufferAttrs
        )

        guard writer.canAdd(writerInput) else {
            throw ExportError.writerSetupFailed
        }
        writer.add(writerInput)

        guard writer.startWriting() else {
            throw ExportError.failed(writer.error?.localizedDescription ?? "書き出し開始に失敗しました")
        }
        writer.startSession(atSourceTime: .zero)

        let frameDuration = CMTime(value: 1, timescale: CMTimeScale(safeFPS))
        let total = frames.count

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let queue = DispatchQueue(label: "com.stopcam.videoexport")
            var frameIndex = 0
            var isFinished = false

            writerInput.requestMediaDataWhenReady(on: queue) {
                while writerInput.isReadyForMoreMediaData && !isFinished {
                    if frameIndex >= total {
                        isFinished = true
                        writerInput.markAsFinished()
                        writer.finishWriting {
                            if writer.status == .completed {
                                continuation.resume()
                            } else {
                                let msg = writer.error?.localizedDescription ?? "書き出しに失敗しました"
                                continuation.resume(throwing: ExportError.failed(msg))
                            }
                        }
                        return
                    }

                    let presentationTime = CMTimeMultiply(frameDuration, multiplier: Int32(frameIndex))
                    let image = frames[frameIndex]

                    if let pool = adaptor.pixelBufferPool,
                       let buffer = makePixelBuffer(from: image, size: targetSize, pool: pool) {
                        adaptor.append(buffer, withPresentationTime: presentationTime)
                    }

                    frameIndex += 1
                    let progress = Double(frameIndex) / Double(total)
                    DispatchQueue.main.async {
                        progressHandler(progress)
                    }
                }
            }
        }

        return outputURL
    }

    /// H.264 対応のため幅・高さを 2 の倍数に揃える（長辺最大 maxDimension）
    private static func evenVideoSize(from size: CGSize, maxDimension: CGFloat) -> CGSize {
        guard size.width > 0, size.height > 0 else {
            return CGSize(width: 1280, height: 720)
        }
        let scale = min(1.0, maxDimension / max(size.width, size.height))
        var w = Int((size.width * scale).rounded())
        var h = Int((size.height * scale).rounded())
        if w % 2 != 0 { w -= 1 }
        if h % 2 != 0 { h -= 1 }
        return CGSize(width: max(w, 2), height: max(h, 2))
    }

    /// UIImage を指定サイズの CVPixelBuffer に描画して返す
    private static func makePixelBuffer(
        from image: UIImage,
        size: CGSize,
        pool: CVPixelBufferPool
    ) -> CVPixelBuffer? {
        var pixelBufferOut: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBufferOut)
        guard status == kCVReturnSuccess, let pixelBuffer = pixelBufferOut else {
            return nil
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return nil
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: baseAddress,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else {
            return nil
        }

        context.setFillColor(UIColor.black.cgColor)
        context.fill(CGRect(origin: .zero, size: size))

        // UIKit 座標系（左上原点）で UIImage を正しく描画
        UIGraphicsPushContext(context)
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        image.draw(in: CGRect(origin: .zero, size: size))
        UIGraphicsPopContext()

        return pixelBuffer
    }
}
