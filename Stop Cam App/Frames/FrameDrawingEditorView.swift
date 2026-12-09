import SwiftUI
import UIKit

/// 描画ツール種別
enum DrawingTool {
    case pen
    case eraser
    case eyedropper
    case pan
}

/// 1本のストローク（正規化座標 0.0〜1.0 で保持）
struct DrawingStroke: Identifiable {
    let id = UUID()
    var points: [CGPoint]
    var color: Color
    /// 画像幅に対する割合（例: 0.015）
    var lineWidthRatio: CGFloat
    var opacity: Double
    var isEraser: Bool
}

/// フレームに FX（煙・砂ぼこり等）を描き込むペン編集画面
struct FrameDrawingEditorView: View {
    @ObservedObject var frameStore: FrameStore
    let frameIndex: Int
    @Environment(\.dismiss) private var dismiss

    // MARK: - Drawing State
    @State private var strokes: [DrawingStroke] = []
    @State private var currentStroke: DrawingStroke? = nil

    @State private var activeTool: DrawingTool = .pen
    @State private var showPenOptions = true
    @State private var showEraserOptions = true

    @State private var penColor: Color = .white
    @State private var penWidth: CGFloat = 14
    @State private var penOpacity: Double = 0.8
    @State private var eraserWidth: CGFloat = 24

    @State private var showPreviousFrame = false
    @State private var isSaving = false

    // MARK: - Viewport Transform State (拡大・傾け・移動)
    @State private var zoomScale: CGFloat = 1.0
    @GestureState private var pinchScale: CGFloat = 1.0

    @State private var rotationAngle: Angle = .zero
    @GestureState private var gestureRotation: Angle = .zero

    @State private var panOffset: CGSize = .zero
    @GestureState private var gesturePan: CGSize = .zero

    private var isTransformed: Bool {
        abs(zoomScale - 1.0) > 0.01 || abs(rotationAngle.degrees) > 0.5 || panOffset != .zero
    }

    private var baseImage: UIImage? {
        guard frameIndex >= 0, frameIndex < frameStore.frames.count else { return nil }
        return frameStore.frames[frameIndex]
    }

    private var previousFrame: UIImage? {
        guard frameIndex > 0, frameIndex - 1 < frameStore.frames.count else { return nil }
        return frameStore.frames[frameIndex - 1]
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let baseImage {
                VStack(spacing: 0) {
                    topBar

                    canvasArea(baseImage: baseImage)

                    bottomToolBar
                }
            }
        }
    }

    // MARK: - Top Bar
    private var topBar: some View {
        HStack(spacing: 12) {
            Button("キャンセル") {
                dismiss()
            }
            .foregroundColor(.white)

            Spacer()

            // 前フレーム（描き込み済み）表示トグル
            if previousFrame != nil {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showPreviousFrame.toggle()
                    }
                } label: {
                    Label("前フレーム", systemImage: showPreviousFrame ? "eye.fill" : "eye.slash")
                        .font(.subheadline.bold())
                        .foregroundColor(showPreviousFrame ? .black : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            showPreviousFrame ? Color.yellow : Color.white.opacity(0.18),
                            in: Capsule()
                        )
                }
            }

            // 拡大・傾きリセットボタン
            if isTransformed {
                Button {
                    withAnimation(.spring(response: 0.25)) {
                        zoomScale = 1.0
                        rotationAngle = .zero
                        panOffset = .zero
                    }
                } label: {
                    Label("表示リセット", systemImage: "arrow.counterclockwise")
                        .font(.caption.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.18), in: Capsule())
                }
            }

            // 元に戻す（Undo）
            Button {
                if !strokes.isEmpty {
                    strokes.removeLast()
                }
            } label: {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.title2)
                    .foregroundColor(strokes.isEmpty ? .gray : .white)
            }
            .disabled(strokes.isEmpty)

            Spacer()

            // 完了ボタン
            Button {
                saveAndClose()
            } label: {
                if isSaving {
                    ProgressView().tint(.yellow)
                } else {
                    Text("完了")
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(Color.yellow, in: Capsule())
                }
            }
            .disabled(isSaving)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.9))
    }

    // MARK: - Canvas Area
    private func canvasArea(baseImage: UIImage) -> some View {
        GeometryReader { geo in
            let fittedSize = aspectFitSize(imageSize: baseImage.size, in: geo.size)
            let totalScale = min(max(zoomScale * pinchScale, 0.5), 6.0)
            let totalRotation = rotationAngle + gestureRotation
            let totalOffset = CGSize(
                width: panOffset.width + gesturePan.width,
                height: panOffset.height + gesturePan.height
            )

            ZStack {
                Color.black

                // 変換（拡大・傾け・移動）をまとめて適用するキャンバスグループ
                ZStack {
                    // 1. 元のフレーム写真
                    Image(uiImage: baseImage)
                        .resizable()
                        .frame(width: fittedSize.width, height: fittedSize.height)

                    // 2. 前のフレーム（描き込み済み・半透明）
                    if showPreviousFrame, let prev = previousFrame {
                        Image(uiImage: prev)
                            .resizable()
                            .opacity(0.35)
                            .frame(width: fittedSize.width, height: fittedSize.height)
                            .allowsHitTesting(false)
                    }

                    // 3. 描き込みレイヤー（.position を使わないため座標ズレが起きない）
                    Canvas { context, size in
                        context.drawLayer { layerContext in
                            let allStrokes = strokes + (currentStroke.map { [$0] } ?? [])
                            for stroke in allStrokes {
                                guard !stroke.points.isEmpty else { continue }
                                let path = buildPath(from: stroke.points, size: size)
                                let style = StrokeStyle(
                                    lineWidth: stroke.lineWidthRatio * size.width,
                                    lineCap: .round,
                                    lineJoin: .round
                                )

                                if stroke.isEraser {
                                    layerContext.blendMode = .clear
                                    layerContext.stroke(path, with: .color(.black), style: style)
                                } else {
                                    layerContext.blendMode = .normal
                                    layerContext.stroke(
                                        path,
                                        with: .color(stroke.color.opacity(stroke.opacity)),
                                        style: style
                                    )
                                }
                            }
                        }
                    }
                    .frame(width: fittedSize.width, height: fittedSize.height)
                    .contentShape(Rectangle())
                    .gesture(drawingGesture(canvasSize: fittedSize, baseImage: baseImage))
                }
                .frame(width: fittedSize.width, height: fittedSize.height)
                .scaleEffect(totalScale)
                .rotationEffect(totalRotation)
                .offset(totalOffset)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .simultaneousGesture(pinchAndRotateGesture)
        }
    }

    // MARK: - Gestures

    /// 1本指での描画・スポイト・表示移動ジェスチャー
    private func drawingGesture(canvasSize: CGSize, baseImage: UIImage) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if activeTool == .pan {
                    // 表示移動ツール時は親のオフセットを動かすためここでは何もしない
                    return
                }

                let nx = min(max(value.location.x / max(canvasSize.width, 1), 0), 1)
                let ny = min(max(value.location.y / max(canvasSize.height, 1), 0), 1)
                let pt = CGPoint(x: nx, y: ny)

                if activeTool == .eyedropper {
                    if let picked = sampleColor(from: baseImage, at: pt) {
                        penColor = picked
                    }
                    return
                }

                if currentStroke == nil {
                    let widthPx = (activeTool == .eraser) ? eraserWidth : penWidth
                    currentStroke = DrawingStroke(
                        points: [pt],
                        color: penColor,
                        lineWidthRatio: widthPx / max(canvasSize.width, 1),
                        opacity: penOpacity,
                        isEraser: (activeTool == .eraser)
                    )
                } else {
                    currentStroke?.points.append(pt)
                }
            }
            .onEnded { value in
                if activeTool == .pan {
                    return
                }

                if activeTool == .eyedropper {
                    let nx = min(max(value.location.x / max(canvasSize.width, 1), 0), 1)
                    let ny = min(max(value.location.y / max(canvasSize.height, 1), 0), 1)
                    if let picked = sampleColor(from: baseImage, at: CGPoint(x: nx, y: ny)) {
                        penColor = picked
                    }
                    activeTool = .pen
                    showPenOptions = true
                    return
                }

                if let finished = currentStroke {
                    strokes.append(finished)
                    currentStroke = nil
                }
            }
    }

    /// 2本指での拡大縮小・傾け（回転）＋ 移動ツール時の1本指パン
    private var pinchAndRotateGesture: some Gesture {
        let zoomRotate = SimultaneousGesture(
            MagnifyGesture()
                .updating($pinchScale) { value, state, _ in
                    state = value.magnification
                }
                .onEnded { value in
                    zoomScale = min(max(zoomScale * value.magnification, 0.5), 6.0)
                    currentStroke = nil
                },
            RotateGesture()
                .updating($gestureRotation) { value, state, _ in
                    state = value.rotation
                }
                .onEnded { value in
                    rotationAngle += value.rotation
                    currentStroke = nil
                }
        )

        let pan = DragGesture(minimumDistance: 2)
            .updating($gesturePan) { value, state, _ in
                if activeTool == .pan {
                    state = value.translation
                }
            }
            .onEnded { value in
                if activeTool == .pan {
                    panOffset = CGSize(
                        width: panOffset.width + value.translation.width,
                        height: panOffset.height + value.translation.height
                    )
                }
            }

        return SimultaneousGesture(zoomRotate, pan)
    }

    // MARK: - Bottom Tool Bar
    private var bottomToolBar: some View {
        VStack(spacing: 12) {
            // 固定ツールバー（ペン / 消しゴム / スポイト / 表示移動）
            HStack(spacing: 12) {
                Button {
                    if activeTool == .pen {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showPenOptions.toggle()
                        }
                    } else {
                        activeTool = .pen
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showPenOptions = true
                        }
                    }
                } label: {
                    toolLabel(
                        title: "ペン",
                        icon: "pencil.tip",
                        isSelected: activeTool == .pen,
                        chevron: activeTool == .pen ? (showPenOptions ? "chevron.down" : "chevron.up") : nil
                    )
                }

                Button {
                    if activeTool == .eraser {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showEraserOptions.toggle()
                        }
                    } else {
                        activeTool = .eraser
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showEraserOptions = true
                        }
                    }
                } label: {
                    toolLabel(
                        title: "消しゴム",
                        icon: "eraser.fill",
                        isSelected: activeTool == .eraser,
                        chevron: activeTool == .eraser ? (showEraserOptions ? "chevron.down" : "chevron.up") : nil
                    )
                }

                Button {
                    activeTool = .eyedropper
                } label: {
                    toolLabel(
                        title: "スポイト",
                        icon: "eyedropper",
                        isSelected: activeTool == .eyedropper,
                        chevron: nil
                    )
                }

                Button {
                    activeTool = .pan
                } label: {
                    toolLabel(
                        title: "移動",
                        icon: "hand.draw",
                        isSelected: activeTool == .pan,
                        chevron: nil
                    )
                }

                Spacer()

                if activeTool == .eyedropper {
                    Text("画像をタップして色を抽出")
                        .font(.caption.bold())
                        .foregroundColor(.yellow)
                } else if activeTool == .pan {
                    Text("ドラッグで位置調整・2本指で拡大/回転")
                        .font(.caption.bold())
                        .foregroundColor(.yellow)
                }
            }

            // ペン詳細オプション（ペン再タップで開閉）
            if activeTool == .pen && showPenOptions {
                VStack(spacing: 10) {
                    // パレット ＋ カラーサークル
                    HStack(spacing: 12) {
                        ColorPicker("", selection: $penColor, supportsOpacity: false)
                            .labelsHidden()
                            .frame(width: 36, height: 36)

                        Button {
                            frameStore.addPaletteHex(penColor.toHexString())
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                                .foregroundColor(.yellow)
                        }

                        Divider().frame(height: 24)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(
                                    Array(frameStore.currentPaletteHexes.enumerated()),
                                    id: \.offset
                                ) { idx, hex in
                                    let c = Color(hex: hex)
                                    Circle()
                                        .fill(c)
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.5)
                                        )
                                        .onTapGesture {
                                            penColor = c
                                        }
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                frameStore.removePaletteHex(at: idx)
                                            } label: {
                                                Label("パレットから削除", systemImage: "trash")
                                            }
                                        }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    // 太さ ＋ 透明度スライダー
                    HStack(spacing: 20) {
                        HStack(spacing: 8) {
                            Text("太さ \(Int(penWidth))")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.white.opacity(0.8))
                                .frame(width: 56, alignment: .leading)
                            Slider(value: $penWidth, in: 2...60)
                                .tint(.yellow)
                        }

                        HStack(spacing: 8) {
                            Text("濃さ \(Int(penOpacity * 100))%")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.white.opacity(0.8))
                                .frame(width: 64, alignment: .leading)
                            Slider(value: $penOpacity, in: 0.05...1.0)
                                .tint(.yellow)
                        }
                    }
                }
                .transition(.opacity)
            } else if activeTool == .eraser && showEraserOptions {
                HStack(spacing: 8) {
                    Text("消しゴム太さ \(Int(eraserWidth))")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 110, alignment: .leading)
                    Slider(value: $eraserWidth, in: 4...80)
                        .tint(.yellow)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.92))
    }

    private func toolLabel(title: String, icon: String, isSelected: Bool, chevron: String?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title)
                .font(.subheadline.bold())
            if let chevron {
                Image(systemName: chevron)
                    .font(.caption2.bold())
            }
        }
        .foregroundColor(isSelected ? .black : .white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(isSelected ? Color.yellow : Color.white.opacity(0.16), in: Capsule())
    }

    // MARK: - Helpers

    private func aspectFitSize(imageSize: CGSize, in containerSize: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else {
            return containerSize
        }
        let scale = min(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
        return CGSize(
            width: imageSize.width * scale,
            height: imageSize.height * scale
        )
    }

    private func buildPath(from normalizedPoints: [CGPoint], size: CGSize) -> Path {
        var path = Path()
        guard let first = normalizedPoints.first else { return path }
        let start = CGPoint(x: first.x * size.width, y: first.y * size.height)
        path.move(to: start)
        if normalizedPoints.count == 1 {
            path.addLine(to: CGPoint(x: start.x + 0.1, y: start.y + 0.1))
        } else {
            for pt in normalizedPoints.dropFirst() {
                path.addLine(to: CGPoint(x: pt.x * size.width, y: pt.y * size.height))
            }
        }
        return path
    }

    /// 画像の指定座標からピクセル色を抽出（スポイト）
    private func sampleColor(from image: UIImage, at normalizedPoint: CGPoint) -> Color? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let px = normalizedPoint.x * size.width
        let py = normalizedPoint.y * size.height

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format)
        let pixelImage = renderer.image { _ in
            image.draw(in: CGRect(x: -px, y: -py, width: size.width, height: size.height))
        }

        guard let cgImg = pixelImage.cgImage,
              let data = cgImg.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return nil }

        return Color(
            red: Double(ptr[0]) / 255.0,
            green: Double(ptr[1]) / 255.0,
            blue: Double(ptr[2]) / 255.0
        )
    }

    /// 描き込みを元画像に合成して保存し、画面を閉じる
    private func saveAndClose() {
        guard let baseImage else {
            dismiss()
            return
        }
        if strokes.isEmpty {
            dismiss()
            return
        }

        isSaving = true
        let imageSize = baseImage.size
        let capturedStrokes = strokes

        Task.detached(priority: .userInitiated) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = baseImage.scale
            let renderer = UIGraphicsImageRenderer(size: imageSize, format: format)

            let rendered = renderer.image { ctx in
                baseImage.draw(in: CGRect(origin: .zero, size: imageSize))

                let cg = ctx.cgContext
                cg.beginTransparencyLayer(auxiliaryInfo: nil)
                cg.setLineCap(.round)
                cg.setLineJoin(.round)

                for stroke in capturedStrokes {
                    guard !stroke.points.isEmpty else { continue }
                    cg.beginPath()
                    let first = CGPoint(
                        x: stroke.points[0].x * imageSize.width,
                        y: stroke.points[0].y * imageSize.height
                    )
                    cg.move(to: first)
                    if stroke.points.count == 1 {
                        cg.addLine(to: CGPoint(x: first.x + 0.5, y: first.y + 0.5))
                    } else {
                        for pt in stroke.points.dropFirst() {
                            cg.addLine(to: CGPoint(
                                x: pt.x * imageSize.width,
                                y: pt.y * imageSize.height
                            ))
                        }
                    }

                    cg.setLineWidth(stroke.lineWidthRatio * imageSize.width)
                    if stroke.isEraser {
                        cg.setBlendMode(.clear)
                        cg.setStrokeColor(UIColor.black.cgColor)
                    } else {
                        cg.setBlendMode(.normal)
                        let uiColor = UIColor(stroke.color).withAlphaComponent(stroke.opacity)
                        cg.setStrokeColor(uiColor.cgColor)
                    }
                    cg.strokePath()
                }

                cg.endTransparencyLayer()
            }

            await MainActor.run {
                frameStore.updateFrame(at: frameIndex, with: rendered)
                isSaving = false
                dismiss()
            }
        }
    }
}

// MARK: - Color Hex Helpers
private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    func toHexString() -> String {
        let uiColor = UIColor(self)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(
            format: "#%02X%02X%02X",
            Int(round(r * 255)),
            Int(round(g * 255)),
            Int(round(b * 255))
        )
    }
}
