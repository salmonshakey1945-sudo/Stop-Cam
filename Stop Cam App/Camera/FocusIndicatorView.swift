import SwiftUI

/// タップした位置に表示する黄色のフォーカス枠
struct FocusIndicatorView: View {
    let position: CGPoint
    @State private var scale: CGFloat = 1.35

    var body: some View {
        ZStack {
            Rectangle()
                .stroke(Color.yellow, lineWidth: 1.5)
                .frame(width: 74, height: 74)

            // 4辺の中央の小さな目盛り
            FocusTickMarks()
                .stroke(Color.yellow, lineWidth: 1.5)
                .frame(width: 74, height: 74)
        }
        .scaleEffect(scale)
        .position(position)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.2)) {
                scale = 1.0
            }
        }
    }
}

private struct FocusTickMarks: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tick: CGFloat = 6

        // 上
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + tick))
        // 下
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - tick))
        // 左
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + tick, y: rect.midY))
        // 右
        path.move(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX - tick, y: rect.midY))

        return path
    }
}
