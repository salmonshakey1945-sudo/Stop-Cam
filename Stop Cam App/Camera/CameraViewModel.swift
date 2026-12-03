import AVFoundation
import UIKit

/// カメラセッションの制御・写真撮影を担うViewModel
class CameraViewModel: NSObject, ObservableObject {

    // MARK: - Published
    @Published var isSessionRunning = false
    @Published var errorMessage: String? = nil

    // MARK: - Internal
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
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

        if session.canAddInput(input) {
            session.addInput(input)
        }

        // 写真出力
        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoDimensions = .init(width: 4032, height: 3024)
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

    // MARK: - Capture

    /// シャッターを切り、UIImage を completion で返す
    func capturePhoto(completion: @escaping (UIImage?) -> Void) {
        self.captureCompletion = completion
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
