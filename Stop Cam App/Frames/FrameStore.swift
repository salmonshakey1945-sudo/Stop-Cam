import UIKit
import Combine

/// 撮影済みフレームを管理するクラス
class FrameStore: ObservableObject {
    @Published var frames: [UIImage] = []

    /// 直前のフレーム（オニオンスキン表示用）
    var lastFrame: UIImage? {
        frames.last
    }

    var frameCount: Int {
        frames.count
    }

    func addFrame(_ image: UIImage) {
        frames.append(image)
    }

    func removeFrame(at index: Int) {
        guard index >= 0, index < frames.count else { return }
        frames.remove(at: index)
    }

    func clear() {
        frames.removeAll()
    }
}
