import SwiftUI
import AVFoundation

/// AVCaptureSession のライブプレビューを SwiftUI で表示し、タップでピント位置を通知するブリッジ
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    /// プレビューレイヤー生成時に呼ばれる（RotationCoordinator 連携用）
    var onPreviewLayerReady: ((AVCaptureVideoPreviewLayer) -> Void)? = nil
    /// (画面上のタップ座標, カメラセンサーの正規化座標)
    var onTap: ((CGPoint, CGPoint) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap)
    }

    func makeUIView(context: Context) -> _PreviewView {
        let view = _PreviewView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        onPreviewLayerReady?(view.previewLayer)

        let tap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        view.addGestureRecognizer(tap)
        context.coordinator.previewView = view

        return view
    }

    func updateUIView(_ uiView: _PreviewView, context: Context) {
        context.coordinator.onTap = onTap
    }

    final class Coordinator: NSObject {
        var onTap: ((CGPoint, CGPoint) -> Void)?
        weak var previewView: _PreviewView?

        init(onTap: ((CGPoint, CGPoint) -> Void)?) {
            self.onTap = onTap
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = previewView else { return }
            let viewPoint = gesture.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: viewPoint)
            onTap?(viewPoint, devicePoint)
        }
    }
}

/// AVCaptureVideoPreviewLayer をルートレイヤとして持つ UIView
final class _PreviewView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}
