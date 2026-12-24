import SwiftUI
import UIKit

/// 描画ツール種別
enum DrawingTool {
    case pen
    case eraser
    case eyedropper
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
    @State private var showResetDrawingConfirm = false
    @State private var isSaving = false

    // スポイト中の拡大ルーペ表示用
    @State private var eyedropperScreenPoint: CGPoint? = nil
    @State private var eyedropperPreviewColor: Color = .clear

    // MARK: - Viewport Transform State (2本指で拡大・傾け・移動)
    @State private var zoomScale: CGFloat = 1.0
    @State private var rotationAngle: Angle = .zero
    @State private var panOffset: CGSize = .zero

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
                        .zIndex(10)

                    HStack(spacing: 0) {
                        // 左側：縦並びツールバー（固定）
                        leftToolSidebar
                            .zIndex(10)

                        // 中央：描画キャンバス ＋ ツールボタン横に浮かぶ設定パネル
                        ZStack(alignment: .topLeading) {
                            canvasArea(baseImage: baseImage)

                            floatingToolOptions
                                .zIndex(10)
                        }
                    }
                    // 下部以外の全体アラート（描き込みリセット確認）
                }
            }
        }
        .alert("描き込みをリセットしますか？", isPresented: $showResetDrawingConfirm) {
            Button("はい", role: .destructive) {
                strokes.removeAll()
                currentStroke = nil
                frameStore.resetFrameToOriginal(at: frameIndex)
            }
            Button("いいえ", role: .cancel) {}
        } message: {
            Text(
                frameStore.hasOriginalFrame(at: frameIndex)
                    ? "保存済みの描き込みも含め、撮影時の元の写真に戻します。"
                    : "現在描き込んでいる線をすべて消去します。"
            )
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

            // 拡大・傾き・位置リセットボタン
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

            // 描き込みリセット（撮影時の元画像に戻す）
            let canResetDrawing = !strokes.isEmpty || frameStore.hasOriginalFrame(at: frameIndex)
            Button {
                showResetDrawingConfirm = true
            } label: {
                Label("リセット", systemImage: "trash.slash")
                    .font(.caption.bold())
                    .foregroundColor(canResetDrawing ? .red : .gray)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.14), in: Capsule())
            }
            .disabled(!canResetDrawing)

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
        .background(Color.black.opacity(0.92))
    }

    // MARK: - Left Vertical Tool Sidebar (固定)
    private var leftToolSidebar: some View {
        VStack(spacing: 16) {
            // ペン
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
                verticalToolButton(
                    title: "ペン",
                    icon: "pencil.tip",
                    isSelected: activeTool == .pen
                )
            }

            // 消しゴム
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
                verticalToolButton(
                    title: "消しゴム",
                    icon: "eraser.fill",
                    isSelected: activeTool == .eraser
                )
            }

            // スポイト
            Button {
                activeTool = .eyedropper
            } label: {
                verticalToolButton(
                    title: "スポイト",
                    icon: "eyedropper",
                    isSelected: activeTool == .eyedropper
                )
            }

            Spacer()
        }
        .padding(.top, 20)
        .padding(.horizontal, 10)
        .frame(width: 78)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.92))
    }

    private func verticalToolButton(title: String, icon: String, isSelected: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title3)
            Text(title)
                .font(.caption2.bold())
        }
        .foregroundColor(isSelected ? .black : .white)
        .frame(width: 58, height: 58)
        .background(
            isSelected ? Color.yellow : Color.white.opacity(0.14),
            in: RoundedRectangle(cornerRadius: 12)
        )
    }

    // MARK: - Canvas Area
    private func canvasArea(baseImage: UIImage) -> some View {
        GeometryReader { geo in
            let fittedSize = aspectFitSize(imageSize: baseImage.size, in: geo.size)

            ZStack {
                Color.black

                // 変換（拡大・傾け・2本指移動）を適用する画像＋描画レイヤー
                ZStack {
                    Image(uiImage: baseImage)
                        .resizable()
                        .frame(width: fittedSize.width, height: fittedSize.height)

                    if showPreviousFrame, let prev = previousFrame {
                        Image(uiImage: prev)
                            .resizable()
                            .opacity(0.35)
                            .frame(width: fittedSize.width, height: fittedSize.height)
                            .allowsHitTesting(false)
                    }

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
                }
                .frame(width: fittedSize.width, height: fittedSize.height)
                .scaleEffect(zoomScale)
                .rotationEffect(rotationAngle)
                .offset(panOffset)
                .allowsHitTesting(false)

                // 1本指描画 ＋ 2本指（拡大・回転・移動）を同時に扱う透明タッチオーバーレイ
                CanvasTouchOverlay(
                    onDrawBegan: { screenPoint in
                        guard let pt = toNormalizedPoint(
                            screenPoint: screenPoint,
                            containerSize: geo.size,
                            fittedSize: fittedSize
                        ) else { return }

                        if activeTool == .eyedropper {
                            eyedropperScreenPoint = screenPoint
                            if let picked = sampleColor(from: baseImage, at: pt) {
                                penColor = picked
                                eyedropperPreviewColor = picked
                            }
                            return
                        }

                        let widthPx = (activeTool == .eraser) ? eraserWidth : penWidth
                        currentStroke = DrawingStroke(
                            points: [pt],
                            color: penColor,
                            lineWidthRatio: widthPx / max(fittedSize.width, 1),
                            opacity: penOpacity,
                            isEraser: (activeTool == .eraser)
                        )
                    },
                    onDrawMoved: { screenPoint in
                        guard let pt = toNormalizedPoint(
                            screenPoint: screenPoint,
                            containerSize: geo.size,
                            fittedSize: fittedSize
                        ) else { return }

                        if activeTool == .eyedropper {
                            eyedropperScreenPoint = screenPoint
                            if let picked = sampleColor(from: baseImage, at: pt) {
                                penColor = picked
                                eyedropperPreviewColor = picked
                            }
                            return
                        }

                        currentStroke?.points.append(pt)
                    },
                    onDrawEnded: { screenPoint in
                        if activeTool == .eyedropper {
                            if let pt = toNormalizedPoint(
                                screenPoint: screenPoint,
                                containerSize: geo.size,
                                fittedSize: fittedSize
                            ), let picked = sampleColor(from: baseImage, at: pt) {
                                penColor = picked
                            }
                            eyedropperScreenPoint = nil
                            activeTool = .pen
                            showPenOptions = true
                            return
                        }

                        if let finished = currentStroke {
                            strokes.append(finished)
                            currentStroke = nil
                        }
                    },
                    onDrawCancelled: {
                        currentStroke = nil
                        eyedropperScreenPoint = nil
                    },
                    onPinchChanged: { scaleDelta, anchor in
                        let newScale = min(max(zoomScale * scaleDelta, 0.5), 6.0)
                        let actualRatio = newScale / max(zoomScale, 0.0001)
                        let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                        let vx = center.x + panOffset.width - anchor.x
                        let vy = center.y + panOffset.height - anchor.y
                        panOffset = CGSize(
                            width: anchor.x + vx * actualRatio - center.x,
                            height: anchor.y + vy * actualRatio - center.y
                        )
                        zoomScale = newScale
                    },
                    onRotateChanged: { angleDeltaRadians, anchor in
                        let rad = CGFloat(angleDeltaRadians)
                        let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                        let vx = center.x + panOffset.width - anchor.x
                        let vy = center.y + panOffset.height - anchor.y
                        let cosA = cos(rad)
                        let sinA = sin(rad)
                        let rx = vx * cosA - vy * sinA
                        let ry = vx * sinA + vy * cosA
                        panOffset = CGSize(
                            width: anchor.x + rx - center.x,
                            height: anchor.y + ry - center.y
                        )
                        rotationAngle += Angle(radians: Double(angleDeltaRadians))
                    },
                    onTwoFingerPanChanged: { translationDelta in
                        panOffset = CGSize(
                            width: panOffset.width + translationDelta.x,
                            height: panOffset.height + translationDelta.y
                        )
                    }
                )

                // スポイトで選択中の色を指の上にピン型（しずく型）で表示
                if activeTool == .eyedropper, let pt = eyedropperScreenPoint {
                    EyedropperPinView(color: eyedropperPreviewColor)
                        .position(x: pt.x, y: pt.y - 44)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .clipped()
        }
    }

    // MARK: - Floating Tool Options (ボタン横に半透明黒背景で表示)
    @ViewBuilder
    private var floatingToolOptions: some View {
        if activeTool == .pen && showPenOptions {
            VStack(alignment: .leading, spacing: 12) {
                // カラーサークル ＋ シーン別パレット
                HStack(spacing: 10) {
                    ColorPicker("", selection: $penColor, supportsOpacity: false)
                        .labelsHidden()
                        .frame(width: 34, height: 34)

                    Button {
                        frameStore.addPaletteHex(penColor.toHexString())
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundColor(.yellow)
                    }

                    Divider().frame(height: 22).background(Color.white.opacity(0.3))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(
                                Array(frameStore.currentPaletteHexes.enumerated()),
                                id: \.offset
                            ) { idx, hex in
                                let c = Color(hex: hex)
                                Circle()
                                    .fill(c)
                                    .frame(width: 26, height: 26)
                                    .overlay(
                                        Circle().stroke(Color.white.opacity(0.75), lineWidth: 1.5)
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

                // 太さスライダー
                HStack(spacing: 8) {
                    Text("太さ \(Int(penWidth))")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: 58, alignment: .leading)
                    Slider(value: $penWidth, in: 2...60)
                        .tint(.yellow)
                }

                // 濃さ（透明度）スライダー
                HStack(spacing: 8) {
                    Text("濃さ \(Int(penOpacity * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: 64, alignment: .leading)
                    Slider(value: $penOpacity, in: 0.05...1.0)
                        .tint(.yellow)
                }
            }
            .padding(14)
            .frame(maxWidth: 320)
            .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .padding(.top, 16)
            .padding(.leading, 12)
            .transition(.opacity)
        } else if activeTool == .eraser && showEraserOptions {
            HStack(spacing: 8) {
                Text("太さ \(Int(eraserWidth))")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.white)
                    .frame(width: 58, alignment: .leading)
                Slider(value: $eraserWidth, in: 4...80)
                    .tint(.yellow)
            }
            .padding(14)
            .frame(width: 240)
            .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .padding(.top, 90)
            .padding(.leading, 12)
            .transition(.opacity)
        } else if activeTool == .eyedropper {
            Text("画像の上をタップして色を抽出")
                .font(.caption.bold())
                .foregroundColor(.yellow)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.78), in: Capsule())
                .overlay(
                    Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1)
                )
                .padding(.top, 168)
                .padding(.leading, 12)
                .transition(.opacity)
        }
    }

    // MARK: - Helpers

    /// スクリーン座標（拡大・回転・移動後）を画像の正規化座標（0.0〜1.0）に逆変換する
    private func toNormalizedPoint(
        screenPoint: CGPoint,
        containerSize: CGSize,
        fittedSize: CGSize
    ) -> CGPoint? {
        guard fittedSize.width > 0, fittedSize.height > 0, zoomScale > 0 else { return nil }

        let center = CGPoint(x: containerSize.width / 2, y: containerSize.height / 2)
        let dx = screenPoint.x - center.x - panOffset.width
        let dy = screenPoint.y - center.y - panOffset.height

        let rad = -CGFloat(rotationAngle.radians)
        let cosA = cos(rad)
        let sinA = sin(rad)
        let rx = dx * cosA - dy * sinA
        let ry = dx * sinA + dy * cosA

        let lx = rx / zoomScale + fittedSize.width / 2
        let ly = ry / zoomScale + fittedSize.height / 2

        let nx = min(max(lx / fittedSize.width, 0), 1)
        let ny = min(max(ly / fittedSize.height, 0), 1)
        return CGPoint(x: nx, y: ny)
    }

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

// MARK: - 1本指描画 ＋ 2本指（拡大・回転・移動）ジェスチャー受け取りビュー
private struct CanvasTouchOverlay: UIViewRepresentable {
    let onDrawBegan: (CGPoint) -> Void
    let onDrawMoved: (CGPoint) -> Void
    let onDrawEnded: (CGPoint) -> Void
    let onDrawCancelled: () -> Void
    let onPinchChanged: (CGFloat, CGPoint) -> Void
    let onRotateChanged: (CGFloat, CGPoint) -> Void
    let onTwoFingerPanChanged: (CGPoint) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> TouchCanvasUIView {
        let view = TouchCanvasUIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.coordinator = context.coordinator

        let pan = UIPanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTwoFingerPan(_:))
        )
        pan.minimumNumberOfTouches = 2
        pan.maximumNumberOfTouches = 2
        pan.delegate = context.coordinator

        let pinch = UIPinchGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handlePinch(_:))
        )
        pinch.delegate = context.coordinator

        let rotate = UIRotationGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleRotate(_:))
        )
        rotate.delegate = context.coordinator

        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(pinch)
        view.addGestureRecognizer(rotate)
        return view
    }

    func updateUIView(_ uiView: TouchCanvasUIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: CanvasTouchOverlay
        var isTwoFingerActive = false

        init(parent: CanvasTouchOverlay) {
            self.parent = parent
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        @objc func handleTwoFingerPan(_ gesture: UIPanGestureRecognizer) {
            switch gesture.state {
            case .began:
                isTwoFingerActive = true
                parent.onDrawCancelled()
            case .changed:
                let delta = gesture.translation(in: gesture.view)
                gesture.setTranslation(.zero, in: gesture.view)
                parent.onTwoFingerPanChanged(delta)
            case .ended, .cancelled, .failed:
                isTwoFingerActive = false
            default:
                break
            }
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .began:
                isTwoFingerActive = true
                parent.onDrawCancelled()
            case .changed:
                let scale = gesture.scale
                let anchor = gesture.location(in: gesture.view)
                gesture.scale = 1.0
                parent.onPinchChanged(scale, anchor)
            case .ended, .cancelled, .failed:
                isTwoFingerActive = false
            default:
                break
            }
        }

        @objc func handleRotate(_ gesture: UIRotationGestureRecognizer) {
            switch gesture.state {
            case .began:
                isTwoFingerActive = true
                parent.onDrawCancelled()
            case .changed:
                let angle = gesture.rotation
                let anchor = gesture.location(in: gesture.view)
                gesture.rotation = 0
                parent.onRotateChanged(angle, anchor)
            case .ended, .cancelled, .failed:
                isTwoFingerActive = false
            default:
                break
            }
        }
    }

    final class TouchCanvasUIView: UIView {
        weak var coordinator: Coordinator?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let coordinator, !coordinator.isTwoFingerActive else { return }
            let allCount = event?.allTouches?.count ?? touches.count
            if allCount > 1 {
                coordinator.parent.onDrawCancelled()
                return
            }
            if let touch = touches.first {
                coordinator.parent.onDrawBegan(touch.location(in: self))
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let coordinator, !coordinator.isTwoFingerActive else { return }
            let allCount = event?.allTouches?.count ?? touches.count
            if allCount > 1 {
                coordinator.parent.onDrawCancelled()
                return
            }
            if let touch = touches.first {
                coordinator.parent.onDrawMoved(touch.location(in: self))
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let coordinator, !coordinator.isTwoFingerActive else { return }
            if let touch = touches.first {
                coordinator.parent.onDrawEnded(touch.location(in: self))
            }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            coordinator?.parent.onDrawCancelled()
        }
    }
}

// MARK: - スポイト色プレビュー（しずく型ピン）
private struct EyedropperPinView: View {
    let color: Color

    var body: some View {
        ZStack(alignment: .top) {
            PinTeardropShape()
                .fill(Color.white)
                .frame(width: 64, height: 84)
                .shadow(color: .black.opacity(0.45), radius: 5, y: 2)

            Circle()
                .fill(color)
                .frame(width: 50, height: 50)
                .overlay(Circle().stroke(Color.black.opacity(0.15), lineWidth: 1))
                .padding(.top, 7)
        }
    }
}

private struct PinTeardropShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.width / 2
        let center = CGPoint(x: rect.midX, y: r)
        let tip = CGPoint(x: rect.midX, y: rect.maxY)

        var path = Path()
        path.addArc(
            center: center,
            radius: r,
            startAngle: .degrees(35),
            endAngle: .degrees(145),
            clockwise: true
        )
        path.addLine(to: tip)
        path.closeSubpath()
        return path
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
