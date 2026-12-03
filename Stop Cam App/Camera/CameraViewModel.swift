import AVFoundation
import Combine
import UIKit

/// カメラセッションの制御・写真撮影・フォーカスを担うViewModel
class CameraViewModel: NSObject, ObservableObject {

    // MARK: - Published
    @Published var isSessionRunning = false
    @Published var errorMessage: String? = nil

    // MARK: - Internal
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private var currentDevice: AVCaptureDevice?
    private var captureCompletion: ((UIImage?) -> Void)?

    // MARK: - Setup

    /// カメラセッションを初期化して起動する（バックグラウンドスレッドで実行）
    func setupSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        // カメラ入力
        guard
            let camera = AVCaptureDevice.default(
                .builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: camera)
        else {
            DispatchQueue.main.async {
                self.errorMessage = "カメラにアクセスできません"
            }
            session.commitConfiguration()
            return
        }

        self.currentDevice = camera

        if session.canAddInput(input) {
            session.addInput(input)
        }

        // 写真出力
        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }

        session.commitConfiguration()

        DispatchQueue.global(qos: .userInitiated).async {
            self.session.startRunning()
            DispatchQueue.main.async {
                self.isSessionRunning = self.session.isRunning
            }
        }
    }

    func stopSession() {
        session.stopRunning()
        DispatchQueue.main.async { self.isSessionRunning = false }
    }

    // MARK: - Focus

    /// 指定した正規化座標（0.0〜1.0）にピント・露出を合わせる
    func focus(at devicePoint: CGPoint) {
        guard let device = currentDevice else { return }

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    }
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                    if device.isExposureModeSupported(.autoExpose) {
                        device.exposureMode = .autoExpose
                    }
                }
                device.unlockForConfiguration()
            } catch {
                // ロック失敗時は無視
            }
        }
    }

    // MARK: - Capture

    /// シャッターを切り、現在の端末の向きに合わせて撮影し UIImage を返す
    func capturePhoto(completion: @escaping (UIImage?) -> Void) {
        self.captureCompletion = completion

        if let connection = photoOutput.connection(with: .video) {
            let angle = Self.currentVideoRotationAngle()
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        }

        let settings = AVCapturePhotoSettings()
        settings.flashMode = .off
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    /// 現在の画面向きに対応する videoRotationAngle を返す
    static func currentVideoRotationAngle() -> CGFloat {
        let orientation = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.effectiveGeometry.interfaceOrientation ?? .landscapeRight

        switch orientation {
        case .portrait:           return 90
        case .portraitUpsideDown: return 270
        case .landscapeRight:     return 0
        case .landscapeLeft:      return 180
        default:                  return 0
        }
    }

    // MARK: - Permission

    /// カメラ権限を要求する
    func requestCameraPermission(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        default:
            DispatchQueue.main.async { completion(false) }
        }
    }
}

// MARK: - AVCapturePhotoCaptureDelegate
extension CameraViewModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        guard
            error == nil,
            let data = photo.fileDataRepresentation(),
            let image = UIImage(data: data)
        else {
            captureCompletion?(nil)
            captureCompletion = nil
            return
        }
        captureCompletion?(image)
        captureCompletion = nil
    }
}
