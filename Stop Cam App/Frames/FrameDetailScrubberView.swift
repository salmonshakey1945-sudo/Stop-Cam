import SwiftUI
import Combine

/// フレームを拡大表示し、下部のバーをスライドしてアニメーション確認できるビュー
struct FrameDetailScrubberView: View {
    @ObservedObject var frameStore: FrameStore
    @State var currentIndex: Int
    @Environment(\.dismiss) private var dismiss

    @State private var isPlaying = false
    @State private var fps: Double = 12
    @State private var pendingDeleteIndex: Int? = nil
    @State private var isEditingCurrentFrame = false

    private let timer = Timer.publish(every: 1.0 / 24.0, on: .main, in: .common).autoconnect()
    @State private var lastTickDate = Date()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if frameStore.frames.isEmpty {
                EmptyView()
            } else {
                let safeIndex = min(max(currentIndex, 0), frameStore.frames.count - 1)

                VStack(spacing: 0) {
                    // 上部バー（左上に閉じる・戻るボタン）
                    topBar(safeIndex: safeIndex)

                    Spacer()

                    // 中央：拡大フレーム表示
                    Image(uiImage: frameStore.frames[safeIndex])
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 16)

                    Spacer()

                    // 下部：スライドバー＆再生コントロール
                    bottomScrubberBar(safeIndex: safeIndex)
                }
            }
        }
        .onReceive(timer) { now in
            guard isPlaying, frameStore.frames.count > 1 else { return }
            let interval = 1.0 / fps
            if now.timeIntervalSince(lastTickDate) >= interval {
                lastTickDate = now
                currentIndex = (currentIndex + 1) % frameStore.frames.count
            }
        }
        .alert(
            "このフレームを削除しますか？",
            isPresented: Binding(
                get: { pendingDeleteIndex != nil },
                set: { if !$0 { pendingDeleteIndex = nil } }
            )
        ) {
            Button("はい", role: .destructive) {
                if let index = pendingDeleteIndex {
                    frameStore.removeFrame(at: index)
                    if frameStore.frames.isEmpty {
                        dismiss()
                    } else if index >= frameStore.frames.count {
                        currentIndex = frameStore.frames.count - 1
                    }
                }
                pendingDeleteIndex = nil
            }
            Button("いいえ", role: .cancel) {
                pendingDeleteIndex = nil
            }
        } message: {
            Text("写真アプリからも削除され、「最近削除した項目」に移動します。")
        }
        .fullScreenCover(isPresented: $isEditingCurrentFrame) {
            let safeIndex = min(max(currentIndex, 0), max(frameStore.frames.count - 1, 0))
            FrameDrawingEditorView(
                frameStore: frameStore,
                frameIndex: safeIndex
            )
        }
    }

    // MARK: - Top Bar
    private func topBar(safeIndex: Int) -> some View {
        HStack {
            // 左上：一覧に戻る（×）ボタン
            Button {
                isPlaying = false
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "xmark")
                        .font(.body.bold())
                    Text("一覧に戻る")
                        .font(.subheadline.bold())
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
            }

            Spacer()

            // フレーム番号表示
            Text("\(safeIndex + 1) / \(frameStore.frames.count)")
                .font(.headline.monospacedDigit())
                .foregroundColor(.white)

            Spacer()

            // 編集（ペン描き込み）ボタン
            Button {
                isPlaying = false
                isEditingCurrentFrame = true
            } label: {
                Label("編集", systemImage: "pencil.tip.crop.circle")
                    .font(.subheadline.bold())
                    .foregroundColor(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.yellow, in: Capsule())
            }

            // このフレームを削除ボタン
            Button(role: .destructive) {
                isPlaying = false
                pendingDeleteIndex = safeIndex
            } label: {
                Image(systemName: "trash")
                    .font(.body.bold())
                    .foregroundColor(.red)
                    .padding(10)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }

    // MARK: - Bottom Scrubber Bar
    private func bottomScrubberBar(safeIndex: Int) -> some View {
        VStack(spacing: 14) {
            // 再生・コマ送り・FPS 切替
            HStack(spacing: 24) {
                Button {
                    isPlaying = false
                    if safeIndex > 0 { currentIndex = safeIndex - 1 }
                } label: {
                    Image(systemName: "backward.frame.fill")
                        .font(.title2)
                        .foregroundColor(safeIndex > 0 ? .white : .gray)
                }
                .disabled(safeIndex == 0)

                Button {
                    lastTickDate = Date()
                    isPlaying.toggle()
                } label: {
                    Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 44))
                        .foregroundColor(.yellow)
                }
                .disabled(frameStore.frames.count <= 1)

                Button {
                    isPlaying = false
                    if safeIndex < frameStore.frames.count - 1 {
                        currentIndex = safeIndex + 1
                    }
                } label: {
                    Image(systemName: "forward.frame.fill")
                        .font(.title2)
                        .foregroundColor(safeIndex < frameStore.frames.count - 1 ? .white : .gray)
                }
                .disabled(safeIndex >= frameStore.frames.count - 1)

                // FPS 選択
                Menu {
                    ForEach([6.0, 8.0, 12.0, 24.0], id: \.self) { rate in
                        Button("\(Int(rate)) fps") {
                            fps = rate
                        }
                    }
                } label: {
                    Text("\(Int(fps)) fps")
                        .font(.subheadline.bold().monospacedDigit())
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.18), in: Capsule())
                }
            }

            // スライドバー（ドラッグでアニメーション確認）
            if frameStore.frames.count > 1 {
                HStack(spacing: 12) {
                    Text("1")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.white.opacity(0.7))

                    Slider(
                        value: Binding(
                            get: { Double(safeIndex) },
                            set: { newValue in
                                isPlaying = false
                                currentIndex = Int(newValue.rounded())
                            }
                        ),
                        in: 0...Double(frameStore.frames.count - 1),
                        step: 1
                    )
                    .tint(.yellow)

                    Text("\(frameStore.frames.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.white.opacity(0.7))
                }
            } else {
                Text("2枚以上撮影するとバーでアニメーション確認ができます")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.7))
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
}
