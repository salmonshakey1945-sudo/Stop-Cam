import SwiftUI

/// カメラ上に「どこまで動かすべきか」の目印（矢印・ドット・円）を描画するオーバーレイ
/// ※ 被写体の半透明画像は一切表示しない
struct MotionGuideOverlay: View {
    @ObservedObject var guide: MotionGuideManager
    let viewSize: CGSize

    var body: some View {
        ZStack {
            if guide.isPickingTarget {
                targetPickerOverlay
            } else if guide.isActive {
                activeGuideCanvas
            }
        }
        .frame(width: viewSize.width, height: viewSize.height)
    }

    // MARK: - ゴール位置選択モード
    private var targetPickerOverlay: some View {
        ZStack {
            Color.black.opacity(0.25)

            // 現在のAI検出位置を表示
            let current = denormalize(guide.currentSubjectPoint)
            Circle()
                .fill(Color.green)
                .frame(width: 14, height: 14)
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .position(current)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if guide.isAnalyzing {
                        ProgressView().tint(.yellow)
                        Text("AIが被写体位置を検出中...")
                    } else {
                        Image(systemName: "hand.tap.fill")
                            .foregroundColor(.yellow)
                        Text("画面をタップして「\(guide.totalFrames)コマ後のゴール地点」を指定")
                    }
                }
                .font(.subheadline.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())

                if !guide.isAnalyzing {
                    Text(
                        guide.didDetectSubject
                            ? "✅ 緑の点＝AIが検出した現在の被写体"
                            : "⚠️ 1枚以上撮影してから使うとAIが被写体を自動検出します"
                    )
                    .font(.caption.bold())
                    .foregroundColor(guide.didDetectSubject ? .green : .yellow)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                }
            }
            .padding(.top, 64)

                Spacer()
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onEnded { value in
                    let nx = min(max(value.location.x / max(viewSize.width, 1), 0.02), 0.98)
                    let ny = min(max(value.location.y / max(viewSize.height, 1), 0.02), 0.98)
                    guide.confirmTarget(normalizedPoint: CGPoint(x: nx, y: ny))
                }
        )
    }

    // MARK: - ガイド描画（目印のみ）
    private var activeGuideCanvas: some View {
        let current = denormalize(guide.currentSubjectPoint)
        let goal = denormalize(guide.targetPoint)
        let steps = guide.futureStepPoints.map { denormalize($0) }
        let next = steps.first

        return ZStack {
            // 軌道点線
            Path { path in
                path.move(to: current)
                path.addLine(to: goal)
            }
            .stroke(
                Color.white.opacity(0.6),
                style: StrokeStyle(lineWidth: 2, dash: [6, 6])
            )

            // 中間ステップの小さなドット
            ForEach(Array(steps.enumerated()), id: \.offset) { idx, pt in
                if idx > 0 && idx < steps.count - 1 {
                    Circle()
                        .fill(Color.white.opacity(0.75))
                        .frame(width: 8, height: 8)
                        .position(pt)
                }
            }

            // 現在の被写体重心マーカー（緑）
            Circle()
                .fill(Color.green)
                .frame(width: 12, height: 12)
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .position(current)

            // ゴール地点マーカー（赤＋旗）
            ZStack {
                Circle()
                    .stroke(Color.red, lineWidth: 2.5)
                    .frame(width: 28, height: 28)
                Image(systemName: "flag.fill")
                    .font(.caption.bold())
                    .foregroundColor(.red)
            }
            .position(goal)

            // 次の1コマで動かす目印（黄色・矢印＋ターゲット円）
            if let next {
                ArrowShape(from: current, to: next)
                    .stroke(Color.yellow, style: StrokeStyle(lineWidth: 3, lineCap: .round))

                ZStack {
                    Circle()
                        .stroke(Color.yellow, lineWidth: 2.5)
                        .frame(width: 34, height: 34)
                    Circle()
                        .fill(Color.yellow.opacity(0.35))
                        .frame(width: 14, height: 14)
                    Text("次")
                        .font(.caption2.bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.yellow, in: Capsule())
                        .offset(y: -26)
                }
                .position(next)
            }
        }
        .allowsHitTesting(false)
    }

    private func denormalize(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x * viewSize.width, y: p.y * viewSize.height)
    }
}

/// 2点間を結ぶ矢印シェイプ
private struct ArrowShape: Shape {
    let from: CGPoint
    let to: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = hypot(dx, dy)
        guard length > 4 else { return path }

        path.move(to: from)
        path.addLine(to: to)

        let angle = atan2(dy, dx)
        let arrowLen: CGFloat = min(14, length * 0.4)
        let spread: CGFloat = .pi / 6

        let p1 = CGPoint(
            x: to.x - arrowLen * cos(angle - spread),
            y: to.y - arrowLen * sin(angle - spread)
        )
        let p2 = CGPoint(
            x: to.x - arrowLen * cos(angle + spread),
            y: to.y - arrowLen * sin(angle + spread)
        )

        path.move(to: to)
        path.addLine(to: p1)
        path.move(to: to)
        path.addLine(to: p2)
        return path
    }
}
