import SwiftUI
import Combine

/// AIによる移動量ガイドの状態とステップ計算を管理するクラス
@MainActor
final class MotionGuideManager: ObservableObject {
    @Published var isActive = false
    @Published var isPickingTarget = false
    @Published var isAnalyzing = false
    @Published var didDetectSubject = false

    @Published var totalFrames: Int = 10
    @Published var completedFrames: Int = 0

    /// 正規化座標（0.0〜1.0, 左上原点）
    @Published var currentSubjectPoint: CGPoint = CGPoint(x: 0.5, y: 0.5)
    @Published var targetPoint: CGPoint = CGPoint(x: 0.75, y: 0.5)

    var remainingFrames: Int {
        max(totalFrames - completedFrames, 0)
    }

    /// 次の1コマで目指すべき位置（正規化座標）
    var nextStepPoint: CGPoint? {
        guard isActive, remainingFrames > 0 else { return nil }
        let t = 1.0 / Double(remainingFrames)
        return CGPoint(
            x: currentSubjectPoint.x + (targetPoint.x - currentSubjectPoint.x) * t,
            y: currentSubjectPoint.y + (targetPoint.y - currentSubjectPoint.y) * t
        )
    }

    /// 現在の位置からゴールまでの等分割ポイント一覧（次コマ〜ゴール）
    var futureStepPoints: [CGPoint] {
        guard isActive, remainingFrames > 0 else { return [] }
        return (1...remainingFrames).map { step in
            let t = Double(step) / Double(remainingFrames)
            return CGPoint(
                x: currentSubjectPoint.x + (targetPoint.x - currentSubjectPoint.x) * t,
                y: currentSubjectPoint.y + (targetPoint.y - currentSubjectPoint.y) * t
            )
        }
    }

    /// ゴール選択モードを開始する（直近フレームがあればAIで被写体重心を自動検出）
    func beginTargetSelection(frameCount: Int, referenceImage: UIImage?) {
        totalFrames = max(frameCount, 2)
        completedFrames = 0
        isActive = false
        isPickingTarget = true

        guard let referenceImage else {
            currentSubjectPoint = CGPoint(x: 0.5, y: 0.5)
            didDetectSubject = false
            return
        }

        isAnalyzing = true
        didDetectSubject = false
        Task {
            let detected = await SubjectMaskGenerator.shared.detectSubjectCenter(in: referenceImage)
            self.didDetectSubject = (detected != nil)
            self.currentSubjectPoint = detected ?? CGPoint(x: 0.5, y: 0.5)
            self.isAnalyzing = false
        }
    }

    /// 画面タップでゴール位置を確定してガイドを開始する
    func confirmTarget(normalizedPoint: CGPoint) {
        targetPoint = normalizedPoint
        completedFrames = 0
        isPickingTarget = false
        isActive = true
    }

    /// 撮影後にAIで新しい被写体位置を検出し、次のコマのガイドを更新する
    /// - Returns: 目標フレーム数に到達した場合 true
    func advanceStep(withCapturedImage image: UIImage) async -> Bool {
        guard isActive else { return false }
        completedFrames += 1

        if completedFrames >= totalFrames {
            isActive = false
            return true
        }

        isAnalyzing = true
        if let detected = await SubjectMaskGenerator.shared.detectSubjectCenter(in: image) {
            currentSubjectPoint = detected
        } else if let next = nextStepPoint {
            // 検出できない場合は理論上の移動位置で補完
            currentSubjectPoint = next
        }
        isAnalyzing = false
        return false
    }

    func stop() {
        isActive = false
        isPickingTarget = false
        isAnalyzing = false
        completedFrames = 0
    }
}
