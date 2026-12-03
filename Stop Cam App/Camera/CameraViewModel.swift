import AVFoundation
import Combine
import UIKit

/// カメラセッションの制御・写真撮影・フォーカス・回転追従を担うViewModel
class CameraViewModel: NSObject, ObservableObject {

    // MARK: - Published
    @Published var isSessionRunning = false
    @Published var isFocusLocked = false
    @Published var errorMessage: String? = nil

    // MARK: - Internal
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private var currentDevice: AVCaptureDevice?
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var previewAngleObservation: NSKeyValueObservation?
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

        // 起動時から常時オートフォーカスをオフにし、勝手なピント追従を防ぐ
        configureSingleShotFocus(on: camera)

        session.commitConfiguration()

        DispatchQueue.main.async {
            self.setupRotationCoordinatorIfReady()
        }

        DispatchQueue.global(qos: .userInitiated).async {
            self.session.startRunning()
            DispatchQueue.main.async {
                self.isSessionRunning = self.session.isRunning
                self.setupRotationCoordinatorIfReady()
            }
        }
    }

    func stopSession() {
        session.stopRunning()
        DispatchQueue.main.async { self.isSessionRunning = false }
    }

    // MARK: - Orientation (RotationCoordinator)

    /// プレビューレイヤーを登録し、回転追従を開始する
    func attachPreviewLayer(_ layer: AVCaptureVideoPreviewLayer) {
        self.previewLayer = layer
        setupRotationCoordinatorIfReady()
    }

    private func setupRotationCoordinatorIfReady() {
        guard let device = currentDevice, let previewLayer else { return }
        if rotationCoordinator != nil { return }

        let coordinator = AVCaptureDevice.RotationCoordinator(
            device: device,
            previewLayer: previewLayer
        )
        self.rotationCoordinator = coordinator

        updatePreviewRotation(angle: coordinator.videoRotationAngleForHorizonLevelPreview)

        previewAngleObservation = coordinator.observe(
            \.videoRotationAngleForHorizonLevelPreview,
            options: [.initial, .new]
        ) { [weak self] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async {
                self?.updatePreviewRotation(angle: angle)
            }
        }
    }

    private func updatePreviewRotation(angle: CGFloat) {
        guard let connection = previewLayer?.connection else { return }
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    // MARK: - Focus & Lock

    private func configureSingleShotFocus(on device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5)
            }
            if device.isFocusModeSupported(.autoFocus) {
                device.focusMode = .autoFocus
            }
            device.unlockForConfiguration()
        } catch {
            // ロック失敗時は無視
        }
    }

    /// 指定した正規化座標（0.0〜1.0）にピント・露出を合わせる
    func focus(at devicePoint: CGPoint) {
        guard !isFocusLocked, let device = currentDevice else { return }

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

    /// ピント・露出・ホワイトバランスの固定を切り替える
    func toggleFocusLock() {
        setFocusLocked(!isFocusLocked)
    }

    func setFocusLocked(_ locked: Bool) {
        guard let device = currentDevice else { return }

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try device.lockForConfiguration()
                if locked {
                    if device.isFocusModeSupported(.locked) {
                        device.focusMode = .locked
                    }
                    if device.isExposureModeSupported(.locked) {
                        device.exposureMode = .locked
                    }
                    if device.isWhiteBalanceModeSupported(.locked) {
                        device.whiteBalanceMode = .locked
                    }
                } else {
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    }
                    if device.isExposureModeSupported(.autoExpose) {
                        device.exposureMode = .autoExpose
                    }
                    if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                        device.whiteBalanceMode = .continuousAutoWhiteBalance
                    }
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.isFocusLocked = locked
                }
            } catch {
                // ロック失敗時は無視
            }
        }
    }

    // MARK: - Capture

    /// シャッターを切り、現在の端末の向きに合わせて撮影し UIImage を返す
    func capturePhoto(completion: @escaping (UIImage?) -> Void) {
        self.captureCompletion = completion

        if let connection = photoOutput.connection(with: .video),
           let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture,
           connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }

        let settings = AVCapturePhotoSettings()
        settings.flashMode = .off
        photoOutput.capturePhoto(with: settings, delegate: self)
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
