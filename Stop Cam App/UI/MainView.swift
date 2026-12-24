import SwiftUI

/// アプリのメイン画面
/// iPadカメラアプリ風レイアウト（左：ファインダー、右：操作バー）を縦横どちらでも維持する
struct MainView: View {

    // MARK: - State
    @StateObject private var camera = CameraViewModel()
    @StateObject private var frameStore = FrameStore()
    @StateObject private var motionGuide = MotionGuideManager()

    @State private var onionOpacity: Double = 0.4
    @State private var onionSaturation: Double = 1.0
    @State private var onionBrightness: Double = 0.0
    @State private var onionTint: OnionTintOption = .none
    @State private var showOnionSkin = true
    @State private var showGrid = true
    @State private var useAISubjectOnly = false

    @State private var subjectOnlyLastFrame: UIImage? = nil
    @State private var isExtractingSubject = false

    @State private var permissionsGranted = false
    @State private var showFrameGrid = false
    @State private var showSettings = false
    @State private var showSceneList = false
    @State private var showMotionGuideSetup = false
    @State private var isSaving = false
    @State private var toast: String? = nil

    private let profileInfo = ProvisioningProfileInfo.current()

    // タップフォーカス表示用
    @State private var focusPoint: CGPoint? = nil
    @State private var focusID = UUID()
    @State private var focusHideWorkItem: DispatchWorkItem? = nil

    // MARK: - Body
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if permissionsGranted {
                cameraView
            } else {
                permissionDeniedView
            }
        }
        .onAppear { requestPermissions() }
        .onDisappear { camera.stopSession() }
        .onChange(of: frameStore.lastFrame) { _, _ in
            updateSubjectMaskIfNeeded()
        }
        .onChange(of: useAISubjectOnly) { _, _ in
            updateSubjectMaskIfNeeded()
        }
        .sheet(isPresented: $showFrameGrid) {
            FrameGridView(frameStore: frameStore)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(
                showGrid: $showGrid,
                showOnionSkin: $showOnionSkin,
                useAISubjectOnly: $useAISubjectOnly,
                onionOpacity: $onionOpacity,
                onionSaturation: $onionSaturation,
                onionBrightness: $onionBrightness,
                onionTint: $onionTint
            )
        }
        .sheet(isPresented: $showSceneList) {
            SceneListView(frameStore: frameStore)
        }
        .sheet(isPresented: $showMotionGuideSetup) {
            MotionGuideSetupView(
                guide: motionGuide,
                referenceImage: frameStore.lastFrame
            )
        }
    }

    // MARK: - Camera View (iPad Camera Layout)
    private var cameraView: some View {
        HStack(spacing: 0) {
            // 左：カメラファインダー領域
            viewfinderArea

            // 右：縦型コントロールバー（縦画面でも右側固定）
            rightControlBar
        }
    }

    // MARK: - Viewfinder Area
    private var viewfinderArea: some View {
        GeometryReader { geo in
            ZStack {
                // ライブカメラ映像（タップでピント合わせ）
                CameraPreviewView(
                    session: camera.session,
                    onPreviewLayerReady: { layer in
                        camera.attachPreviewLayer(layer)
                    },
                    onTap: { viewPoint, devicePoint in
                        handleFocusTap(viewPoint: viewPoint, devicePoint: devicePoint)
                    }
                )
                .frame(width: geo.size.width, height: geo.size.height)

                // オニオンスキン（通常 or AI被写体のみ）
                if showOnionSkin {
                    let displayImage = useAISubjectOnly
                        ? (subjectOnlyLastFrame ?? frameStore.lastFrame)
                        : frameStore.lastFrame

                    OnionSkinOverlay(
                        image: displayImage,
                        opacity: onionOpacity,
                        saturation: onionSaturation,
                        brightness: onionBrightness,
                        tintOption: onionTint
                    )
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }

                // 縦横2本ずつのガイド線（三分割グリッド）
                if showGrid {
                    GridOverlay()
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                // AI移動量ガイド（目印のみ描画）
                if motionGuide.isActive || motionGuide.isPickingTarget {
                    MotionGuideOverlay(guide: motionGuide, viewSize: geo.size)
                }

                // タップ時の黄色フォーカス枠
                if let focusPoint {
                    FocusIndicatorView(position: focusPoint)
                        .id(focusID)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .overlay {
            viewfinderControlsOverlay
        }
    }

    // MARK: - Viewfinder Controls Overlay (セーフエリア内に配置)
    private var viewfinderControlsOverlay: some View {
        VStack {
            HStack(spacing: 8) {
                // シーン切替 ＋ コマ数表示ボタン
                Button {
                    showSceneList = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "folder.fill")
                            .foregroundColor(.yellow)
                        Text(frameStore.currentSceneName)
                            .fontWeight(.bold)
                        Text("・ \(frameStore.frameCount) コマ")
                        Image(systemName: "chevron.down")
                            .font(.caption.bold())
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .font(.subheadline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                }

                if useAISubjectOnly {
                    Label(
                        isExtractingSubject ? "AI抽出中" : "AI被写体",
                        systemImage: "person.crop.rectangle"
                    )
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                }

                Spacer()

                if motionGuide.isActive {
                    HStack(spacing: 6) {
                        Text("🎯 残り \(motionGuide.remainingFrames) コマ")
                            .font(.caption.bold())
                        Button {
                            motionGuide.stop()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                        }
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.yellow, in: Capsule())
                }

                if camera.isFocusLocked {
                    Label("AE/AF固定中", systemImage: "lock.fill")
                        .font(.caption.bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.yellow, in: Capsule())
                }

                // 署名の残り日数バッジ
                if let profileInfo {
                    Label(profileInfo.shortRemainingText, systemImage: "key.fill")
                        .font(.caption.bold())
                        .foregroundColor(profileInfo.isExpiringSoon ? .black : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            profileInfo.isExpiringSoon ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(.ultraThinMaterial),
                            in: Capsule()
                        )
                }
            }
            .padding(.top, 12)
            .padding(.horizontal, 16)

            Spacer()

            if let toast {
                Text(toast)
                    .font(.subheadline.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .transition(.opacity)
                    .padding(.bottom, 8)
            }

            // 不透明度スライダー（オニオンスキン ON かつフレームが 1 枚以上のとき表示）
            if showOnionSkin && frameStore.frameCount > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "circle.dotted")
                        .foregroundColor(.white)
                    Slider(value: $onionOpacity, in: 0.05...0.85)
                        .tint(.yellow)
                    Image(systemName: "circle.fill")
                        .foregroundColor(.white)
                }
                .frame(maxWidth: 320)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                .padding(.bottom, 16)
            }
        }
    }

    // MARK: - Right Control Bar
    private var rightControlBar: some View {
        VStack {
            // 上部ボタン群
            VStack(spacing: 18) {
                // オニオンスキン ON/OFF
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showOnionSkin.toggle()
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(
                            systemName: showOnionSkin
                                ? "square.2.layers.3d.fill"
                                : "square.2.layers.3d"
                        )
                        .font(.title2)
                        Text("前フレーム")
                            .font(.caption2)
                    }
                    .foregroundColor(showOnionSkin ? .yellow : .white)
                }

                // ピント・露出固定（AE/AFロック）
                Button {
                    camera.toggleFocusLock()
                } label: {
                    VStack(spacing: 4) {
                        Image(
                            systemName: camera.isFocusLocked
                                ? "lock.fill"
                                : "lock.open"
                        )
                        .font(.title2)
                        Text(camera.isFocusLocked ? "固定中" : "ピント固定")
                            .font(.caption2)
                    }
                    .foregroundColor(camera.isFocusLocked ? .yellow : .white)
                }

                // AI移動量ガイド
                Button {
                    showMotionGuideSetup = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.title2)
                        Text("AIガイド")
                            .font(.caption2)
                    }
                    .foregroundColor(
                        (motionGuide.isActive || motionGuide.isPickingTarget) ? .yellow : .white
                    )
                }

                // 設定ボタン（グリッド有無・前フレーム色彩・AI被写体設定）
                Button {
                    showSettings = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "gearshape.fill")
                            .font(.title2)
                        Text("設定")
                            .font(.caption2)
                    }
                    .foregroundColor(.white)
                }
            }
            .padding(.top, 28)

            Spacer()

            // 中央：シャッターボタン（iPadカメラ風）
            Button(action: captureFrame) {
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.85), lineWidth: 4)
                        .frame(width: 82, height: 82)
                    Circle()
                        .fill(.white)
                        .frame(width: 68, height: 68)
                    if isSaving {
                        ProgressView()
                            .tint(.black)
                            .scaleEffect(1.3)
                    }
                }
            }
            .disabled(isSaving)
            .scaleEffect(isSaving ? 0.92 : 1.0)
            .animation(.spring(response: 0.25), value: isSaving)

            Spacer()

            // 下部：直近フレームのサムネイル（タップで一覧表示）
            Button {
                showFrameGrid = true
            } label: {
                Group {
                    if let lastFrame = frameStore.lastFrame {
                        Image(uiImage: lastFrame)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Color.white.opacity(0.15)
                            Image(systemName: "photo.stack")
                                .font(.title3)
                                .foregroundColor(.white)
                        }
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(.white.opacity(0.5), lineWidth: 1.5)
                )
            }
            .padding(.bottom, 32)
        }
        .frame(width: 112)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.92))
    }

    // MARK: - Permission Denied View
    private var permissionDeniedView: some View {
        VStack(spacing: 20) {
            Image(systemName: "camera.fill")
                .font(.system(size: 64))
                .foregroundColor(.white.opacity(0.6))
            Text("カメラ・写真へのアクセスが必要です")
                .font(.title3.bold())
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
            Button("設定を開く") {
                guard let url = URL(string: UIApplication.openSettingsURLString)
                else { return }
                UIApplication.shared.open(url)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(40)
    }

    // MARK: - Logic

    /// カメラ権限 → 写真権限 → アルバム作成 → セッション開始 の順に処理
    private func requestPermissions() {
        camera.requestCameraPermission { cameraOK in
            guard cameraOK else { return }
            PhotoLibraryManager.shared.requestPermission { photoOK in
                guard photoOK else { return }
                PhotoLibraryManager.shared.setupAlbum { _ in
                    permissionsGranted = true
                    camera.setupSession()
                }
            }
        }
    }

    /// AI被写体抽出がONのとき、直近フレームから背景を除いた画像を生成する
    private func updateSubjectMaskIfNeeded() {
        guard useAISubjectOnly, let source = frameStore.lastFrame else {
            subjectOnlyLastFrame = nil
            return
        }

        isExtractingSubject = true
        Task {
            let extracted = await SubjectMaskGenerator.shared.extractSubjectImage(from: source)
            await MainActor.run {
                self.subjectOnlyLastFrame = extracted
                self.isExtractingSubject = false
            }
        }
    }

    /// タップ位置にピントを合わせ、黄色枠を表示する
    private func handleFocusTap(viewPoint: CGPoint, devicePoint: CGPoint) {
        if camera.isFocusLocked {
            showToast("🔒 ピント固定中（解除すると変更できます）")
            return
        }

        camera.focus(at: devicePoint)

        focusHideWorkItem?.cancel()
        focusPoint = viewPoint
        focusID = UUID()

        let workItem = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.25)) {
                focusPoint = nil
            }
        }
        focusHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }

    /// シャッター → フレーム追加 → 写真アプリ保存 → AIガイド更新
    private func captureFrame() {
        isSaving = true
        camera.capturePhoto { image in
            guard let image else {
                isSaving = false
                showToast("❌ 撮影に失敗しました")
                return
            }

            // アプリ内フレームに追加（オニオンスキン更新）
            let fileName = frameStore.addFrame(image)

            // AI移動量ガイドがONなら次のコマへ進める
            if motionGuide.isActive {
                Task {
                    let reachedGoal = await motionGuide.advanceStep(withCapturedImage: image)
                    if reachedGoal {
                        await MainActor.run {
                            showToast("🏁 目標フレーム数に到達しました！")
                        }
                    }
                }
            }

            // 写真アプリの「StopCam」アルバムへ保存し、アセットIDを紐付ける
            PhotoLibraryManager.shared.saveImage(image) { assetID in
                isSaving = false
                if let assetID {
                    frameStore.attachAssetID(assetID, toFileName: fileName)
                    showToast("✅ フレーム \(frameStore.frameCount) を保存")
                } else {
                    showToast("❌ 保存に失敗しました")
                }
            }
        }
    }

    /// 一時メッセージを表示して自動で消す
    private func showToast(_ message: String) {
        withAnimation { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { toast = nil }
        }
    }
}
