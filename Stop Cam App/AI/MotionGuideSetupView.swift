import SwiftUI

/// AI移動量ガイドの目標フレーム数を設定するシート
struct MotionGuideSetupView: View {
    @ObservedObject var guide: MotionGuideManager
    let referenceImage: UIImage?
    @Environment(\.dismiss) private var dismiss

    @State private var selectedFrames: Int = 10

    private let presets = [5, 10, 15, 24]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("目標フレーム数: \(selectedFrames) コマ", value: $selectedFrames, in: 2...60)

                    HStack(spacing: 10) {
                        ForEach(presets, id: \.self) { count in
                            Button("\(count)コマ") {
                                selectedFrames = count
                            }
                            .buttonStyle(.bordered)
                            .tint(selectedFrames == count ? .yellow : .secondary)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("何コマでゴールまで動かしますか？")
                } footer: {
                    Text("AIが現在の被写体位置を自動検出し、1コマごとの移動先の目印を画面上に表示します（半透明の画像は表示しません）。")
                }

                Section {
                    Button {
                        guide.beginTargetSelection(
                            frameCount: selectedFrames,
                            referenceImage: referenceImage
                        )
                        dismiss()
                    } label: {
                        HStack {
                            Spacer()
                            Label("画面でゴール地点を指定して開始", systemImage: "hand.tap.fill")
                                .fontWeight(.bold)
                            Spacer()
                        }
                    }
                }

                if guide.isActive || guide.isPickingTarget {
                    Section {
                        Button("現在のガイドを終了", role: .destructive) {
                            guide.stop()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("AI移動量ガイド")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
            .onAppear {
                selectedFrames = guide.totalFrames
            }
        }
    }
}
