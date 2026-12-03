import SwiftUI

/// アプリのメイン画面
/// カメラプレビュー・オニオンスキン・シャッターボタン・各種コントロールを統合する
struct MainView: View {

    // MARK: - State
    @StateObject private var camera = CameraViewModel()
    @StateObject private var frameStore = FrameStore()

    @State private var onionOpacity: Double = 0.4
    @State private var showOnionSkin = true
    @State private var permissionsGranted = false
    @State private var showFrameGrid = false
    @State private var isSaving = false
    @State private var toast: String? = nil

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
        .sheet(isPresented: $showFrameGrid) {
            FrameGridView(frameStore: frameStore)
        }
    }

    // MARK: - Camera View
    private var cameraView: some View {
        GeometryReader { _ in
            ZStack {
                // ライブカメラ映像
                CameraPreviewView(session: camera.session)
                    .ignoresSafeArea()

                // オニオンスキン（前フレーム半透明表示）
                if showOnionSkin {
                    OnionSkinOverlay(
                        image: frameStore.lastFrame,
                        opacity: onionOpacity
                    )
                    .ignoresSafeArea()
                }

                // UI 操作パネル
                VStack {
                    topBar
                    Spacer()
                    bottomControls
                }
                .padding(.horizontal)
                .padding(.vertical, 20)
            }
        }
    }

    // MARK: - Top Bar
    private var topBar: some View {
        HStack {
            // コマ数表示
            Label("\(frameStore.frameCount) コマ", systemImage: "photo.stack.fill")
                .font(.subheadline.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            // オニオンスキン ON/OFF トグル
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showOnionSkin.toggle()
                }
            } label: {
                Image(
                    systemName: showOnionSkin
                        ? "square.2.layers.3d.fill"
                        : "square.2.layers.3d"
                )
                .font(.title2)
                .foregroundColor(showOnionSkin ? .yellow : .white)
                .padding(12)
                .background(.ultraThinMaterial, in: Circle())
            }

            // フレーム一覧ボタン
            Button {
                showFrameGrid = true
            } label: {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.title2)
                    .foregroundColor(.white)
                    .padding(12)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
    }

    // MARK: - Bottom Controls
    private var bottomControls: some View {
        VStack(spacing: 16) {

            // トースト通知
            if let toast {
                Text(toast)
                    .font(.subheadline.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .transition(.move(edge: .bottom).combined(with: .opacity))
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
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                .transition(.opacity)
            }

            // シャッターボタン
            Button(action: captureFrame) {
                ZStack {
                    // 外リング
                    Circle()
                        .stroke(.white.opacity(0.6), lineWidth: 4)
                        .frame(width: 90, height: 90)
                    // 内円
                    Circle()
                        .fill(.white)
                        .frame(width: 76, height: 76)
                    // 保存中インジケーター
                    if isSaving {
                        ProgressView()
                            .tint(.black)
                            .scaleEffect(1.4)
                    }
                }
            }
            .disabled(isSaving)
            .scaleEffect(isSaving ? 0.92 : 1.0)
            .animation(.spring(response: 0.25), value: isSaving)
        }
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

    /// シャッター → フレーム追加 → 写真アプリ保存
    private func captureFrame() {
        isSaving = true
        camera.capturePhoto { image in
            guard let image else {
                isSaving = false
                showToast("❌ 撮影に失敗しました")
                return
            }

            // アプリ内フレームに追加（オニオンスキン更新）
            frameStore.addFrame(image)

            // 写真アプリの「StopCam」アルバムへ保存
            PhotoLibraryManager.shared.saveImage(image) { success in
                isSaving = false
                showToast(
                    success
                        ? "✅ フレーム \(frameStore.frameCount) を保存"
                        : "❌ 保存に失敗しました"
                )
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
