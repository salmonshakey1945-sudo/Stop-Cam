import SwiftUI

private struct SelectedFrameItem: Identifiable {
    let id: Int
}

/// フレーム一覧をグリッド表示するシート
struct FrameGridView: View {
    @ObservedObject var frameStore: FrameStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedFrame: SelectedFrameItem? = nil
    @State private var pendingDeleteIndex: Int? = nil
    @State private var showClearConfirm = false
    @State private var showVideoExport = false

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 4)]

    var body: some View {
        NavigationStack {
            Group {
                if frameStore.frames.isEmpty {
                    // 空の状態
                    ContentUnavailableView(
                        "フレームがありません",
                        systemImage: "photo.stack",
                        description: Text("シャッターを押してコマを撮影しましょう")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(
                                Array(frameStore.frames.enumerated()), id: \.offset
                            ) { index, frame in
                                frameCell(image: frame, index: index)
                            }
                        }
                        .padding(4)
                    }
                }
            }
            .navigationTitle("\(frameStore.currentSceneName)（\(frameStore.frameCount) 枚）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !frameStore.frames.isEmpty {
                        Button("全削除", role: .destructive) {
                            showClearConfirm = true
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        if !frameStore.frames.isEmpty {
                            Button {
                                showVideoExport = true
                            } label: {
                                Label("動画書き出し", systemImage: "film")
                            }
                        }
                        Button("閉じる") { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $showVideoExport) {
                VideoExportView(
                    sceneName: frameStore.currentSceneName,
                    frames: frameStore.frames
                )
            }
            .fullScreenCover(item: $selectedFrame) { item in
                FrameDetailScrubberView(
                    frameStore: frameStore,
                    currentIndex: item.id
                )
            }
            // 個別フレーム削除の確認（はい / いいえ）
            .alert(
                "このフレームを削除しますか？",
                isPresented: Binding(
                    get: { pendingDeleteIndex != nil },
                    set: { if !$0 { pendingDeleteIndex = nil } }
                )
            ) {
                Button("はい", role: .destructive) {
                    if let index = pendingDeleteIndex {
                        withAnimation { frameStore.removeFrame(at: index) }
                    }
                    pendingDeleteIndex = nil
                }
                Button("いいえ", role: .cancel) {
                    pendingDeleteIndex = nil
                }
            } message: {
                Text("写真アプリからも削除され、「最近削除した項目」に移動します。")
            }
            // 全削除の確認（はい / いいえ）
            .alert("すべてのフレームを削除しますか？", isPresented: $showClearConfirm) {
                Button("はい", role: .destructive) {
                    withAnimation { frameStore.clear() }
                }
                Button("いいえ", role: .cancel) {}
            } message: {
                Text("このシーンの \(frameStore.frameCount) 枚の写真が写真アプリからも削除され、「最近削除した項目」に移動します。")
            }
        }
    }

    // MARK: - Frame Cell
    @ViewBuilder
    private func frameCell(image: UIImage, index: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(minWidth: 0, maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fill)
                .clipped()
                .cornerRadius(8)
                .contentShape(Rectangle())
                .onTapGesture {
                    selectedFrame = SelectedFrameItem(id: index)
                }

            // フレーム番号バッジ
            Text("\(index + 1)")
                .font(.caption.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 5))
                .padding(6)
                .allowsHitTesting(false)

            // 削除ボタン
            Button {
                pendingDeleteIndex = index
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.white, .red)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
