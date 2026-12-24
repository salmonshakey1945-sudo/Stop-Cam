import SwiftUI

/// シーン単位で FPS を指定して動画（MP4）を書き出すシート
struct VideoExportView: View {
    let sceneName: String
    let frames: [UIImage]
    @Environment(\.dismiss) private var dismiss

    @State private var fps: Int = 12
    @State private var isExporting = false
    @State private var progress: Double = 0.0
    @State private var resultMessage: String? = nil
    @State private var isError = false

    private let fpsPresets = [6, 8, 12, 15, 24, 30]

    private var estimatedDurationText: String {
        guard !frames.isEmpty, fps > 0 else { return "0.0 秒" }
        let sec = Double(frames.count) / Double(fps)
        return String(format: "%.1f 秒", sec)
    }

    var body: some View {
        NavigationStack {
            Form {
                // シーン情報
                Section("書き出し対象") {
                    HStack {
                        Text("シーン")
                        Spacer()
                        Text(sceneName)
                            .fontWeight(.bold)
                    }
                    HStack {
                        Text("フレーム数")
                        Spacer()
                        Text("\(frames.count) コマ")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("動画の長さ（予想）")
                        Spacer()
                        Text(estimatedDurationText)
                            .fontWeight(.bold)
                            .foregroundColor(.yellow)
                    }
                }

                // FPS 設定
                Section {
                    Stepper("フレームレート: \(fps) fps", value: $fps, in: 1...60)

                    HStack(spacing: 8) {
                        ForEach(fpsPresets, id: \.self) { preset in
                            Button("\(preset)") {
                                fps = preset
                            }
                            .buttonStyle(.bordered)
                            .tint(fps == preset ? .yellow : .secondary)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("FPS（1秒あたりのコマ数）")
                } footer: {
                    Text("数字が小さいほどゆっくり・カクカクしたコマ撮り感になり、大きいほど滑らかな動きになります（標準は 8〜12 fps）。")
                }

                // 書き出しボタン＆進捗
                Section {
                    if isExporting {
                        VStack(alignment: .leading, spacing: 8) {
                            ProgressView(value: progress)
                                .tint(.yellow)
                            Text("動画を書き出し中... \(Int(progress * 100))%")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    } else {
                        Button {
                            startExport()
                        } label: {
                            HStack {
                                Spacer()
                                Label("写真アプリに動画を書き出す", systemImage: "film.fill")
                                    .fontWeight(.bold)
                                Spacer()
                            }
                        }
                        .disabled(frames.isEmpty)
                    }

                    if let resultMessage {
                        Text(resultMessage)
                            .font(.subheadline.bold())
                            .foregroundColor(isError ? .red : .green)
                    }
                }
            }
            .navigationTitle("動画書き出し")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                        .disabled(isExporting)
                }
            }
        }
    }

    private func startExport() {
        guard !frames.isEmpty else { return }
        isExporting = true
        progress = 0.0
        resultMessage = nil
        isError = false

        Task {
            do {
                let videoURL = try await VideoExporter.exportMP4(frames: frames, fps: fps) { p in
                    self.progress = p
                }

                PhotoLibraryManager.shared.saveVideo(at: videoURL) { success in
                    try? FileManager.default.removeItem(at: videoURL)
                    isExporting = false
                    if success {
                        isError = false
                        resultMessage = "✅ 写真アプリ（StopCamアルバム）に保存しました"
                    } else {
                        isError = true
                        resultMessage = "❌ 写真アプリへの保存に失敗しました"
                    }
                }
            } catch {
                await MainActor.run {
                    isExporting = false
                    isError = true
                    resultMessage = "❌ \(error.localizedDescription)"
                }
            }
        }
    }
}
