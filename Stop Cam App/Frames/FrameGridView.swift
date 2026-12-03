import SwiftUI

private struct SelectedFrameItem: Identifiable {
    let id: Int
}

/// フレーム一覧をグリッド表示するシート
struct FrameGridView: View {
    @ObservedObject var frameStore: FrameStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedFrame: SelectedFrameItem? = nil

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
                            frameStore.clear()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
            .fullScreenCover(item: $selectedFrame) { item in
                FrameDetailScrubberView(
                    frameStore: frameStore,
                    currentIndex: item.id
                )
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
                withAnimation { frameStore.removeFrame(at: index) }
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
