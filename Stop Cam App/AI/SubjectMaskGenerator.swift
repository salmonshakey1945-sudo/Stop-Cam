import UIKit
import Vision
import CoreImage
import ImageIO

/// Apple Vision Framework（オンデバイス）を使って被写体の切り抜き・重心検出を行うクラス
final class SubjectMaskGenerator {
    static let shared = SubjectMaskGenerator()
    private let ciContext = CIContext()

    private init() {}

    /// 画像から被写体のみを切り抜いた透明背景の UIImage を生成する
    func extractSubjectImage(from image: UIImage) async -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)

        return await Task.detached(priority: .userInitiated) { [ciContext] in
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(
                cgImage: cgImage,
                orientation: orientation,
                options: [:]
            )

            do {
                try handler.perform([request])
                guard let result = request.results?.first,
                      !result.allInstances.isEmpty else {
                    return nil
                }

                let maskedBuffer = try result.generateMaskedImage(
                    ofInstances: result.allInstances,
                    from: handler,
                    croppedToInstancesExtent: false
                )

                let ciImage = CIImage(cvPixelBuffer: maskedBuffer)
                guard let outputCG = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
                    return nil
                }
                return UIImage(cgImage: outputCG)
            } catch {
                return nil
            }
        }.value
    }

    /// 画像内の被写体の重心（正規化座標 0.0〜1.0、左上原点）を検出する
    func detectSubjectCenter(in image: UIImage) async -> CGPoint? {
        guard let cgImage = image.cgImage else { return nil }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)

        return await Task.detached(priority: .userInitiated) {
            let request = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(
                cgImage: cgImage,
                orientation: orientation,
                options: [:]
            )

            do {
                try handler.perform([request])
                guard let result = request.results?.first,
                      !result.allInstances.isEmpty else {
                    return nil
                }

                let maskBuffer = try result.generateScaledMaskForImage(
                    forInstances: result.allInstances,
                    from: handler
                )
                return Self.centroid(of: maskBuffer)
            } catch {
                return nil
            }
        }.value
    }

    /// マスクバッファから前景ピクセルの重心（左上原点 0.0〜1.0）を計算する
    private static func centroid(of pixelBuffer: CVPixelBuffer) -> CGPoint? {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let buffer = baseAddress.assumingMemoryBound(to: UInt8.self)

        var sumX: Double = 0
        var sumY: Double = 0
        var count: Double = 0

        // 高速化のため 4px おきにサンプリング
        let step = 4
        for y in stride(from: 0, to: height, by: step) {
            let row = buffer + y * bytesPerRow
            for x in stride(from: 0, to: width, by: step) {
                if row[x] > 128 {
                    sumX += Double(x)
                    sumY += Double(y)
                    count += 1
                }
            }
        }

        guard count > 0 else { return nil }
        return CGPoint(
            x: (sumX / count) / Double(width),
            y: (sumY / count) / Double(height)
        )
    }
}

private extension CGImagePropertyOrientation {
    init(_ uiOrientation: UIImage.Orientation) {
        switch uiOrientation {
        case .up:            self = .up
        case .upMirrored:    self = .upMirrored
        case .down:          self = .down
        case .downMirrored:  self = .downMirrored
        case .left:          self = .left
        case .leftMirrored:  self = .leftMirrored
        case .right:         self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default:    self = .up
        }
    }
}
