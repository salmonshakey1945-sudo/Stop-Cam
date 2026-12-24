import SwiftUI

/// シーン（フォルダ）の作成・切り替え・名前変更・削除を行うシート
struct SceneListView: View {
    @ObservedObject var frameStore: FrameStore
    @Environment(\.dismiss) private var dismiss

    @State private var showNewSceneAlert = false
    @State private var newSceneName = ""

    @State private var renamingScene: SceneFolder? = nil
    @State private var renameText = ""
    @State private var deletingScene: SceneFolder? = nil
    @State private var exportingScene: SceneFolder? = nil

    var body: some View {
        NavigationStack {
            List {
                ForEach(frameStore.scenes) { scene in
                    sceneRow(scene)
                }
            }
            .navigationTitle("シーン一覧")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("閉じる") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newSceneName = "シーン \(frameStore.scenes.count + 1)"
                        showNewSceneAlert = true
                    } label: {
                        Label("新規シーン", systemImage: "folder.badge.plus")
                    }
                }
            }
            .alert("新しいシーンを作成", isPresented: $showNewSceneAlert) {
                TextField("シーン名", text: $newSceneName)
                Button("作成") {
                    frameStore.createScene(name: newSceneName)
                    dismiss()
                }
                Button("キャンセル", role: .cancel) {}
            }
            .alert("シーン名を変更", isPresented: Binding(
                get: { renamingScene != nil },
                set: { if !$0 { renamingScene = nil } }
            )) {
                TextField("シーン名", text: $renameText)
                Button("保存") {
                    if let scene = renamingScene {
                        frameStore.renameScene(scene.id, to: renameText)
                    }
                    renamingScene = nil
                }
                Button("キャンセル", role: .cancel) { renamingScene = nil }
            }
            .alert(
                "シーンを削除しますか？",
                isPresented: Binding(
                    get: { deletingScene != nil },
                    set: { if !$0 { deletingScene = nil } }
                )
            ) {
                Button("はい", role: .destructive) {
                    if let scene = deletingScene {
                        frameStore.deleteScene(scene.id)
                    }
                    deletingScene = nil
                }
                Button("いいえ", role: .cancel) {
                    deletingScene = nil
                }
            } message: {
                if let scene = deletingScene {
                    Text("「\(scene.name)」内の \(scene.frameFileNames.count) 枚の写真も写真アプリから削除され、「最近削除した項目」に移動します。")
                }
            }
            .sheet(item: $exportingScene) { scene in
                VideoExportView(
                    sceneName: scene.name,
                    frames: frameStore.loadFrames(for: scene.id)
                )
            }
        }
    }

    @ViewBuilder
    private func sceneRow(_ scene: SceneFolder) -> some View {
        let isSelected = scene.id == frameStore.currentSceneID

        Button {
            frameStore.selectScene(scene.id)
            dismiss()
        } label: {
            HStack(spacing: 14) {
                // サムネイル
                Group {
                    if let thumb = frameStore.thumbnail(for: scene) {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Color.gray.opacity(0.2)
                            Image(systemName: "folder.fill")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(scene.name)
                            .font(.headline)
                            .foregroundColor(.primary)
                        if isSelected {
                            Text("選択中")
                                .font(.caption2.bold())
                                .foregroundColor(.black)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.yellow, in: Capsule())
                        }
                    }
                    Text("\(scene.frameFileNames.count) コマ")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.yellow)
                        .font(.title3)
                }
            }
            .padding(.vertical, 4)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if frameStore.scenes.count > 1 {
                Button(role: .destructive) {
                    deletingScene = scene
                } label: {
                    Label("削除", systemImage: "trash")
                }
            }
            if !scene.frameFileNames.isEmpty {
                Button {
                    exportingScene = scene
                } label: {
                    Label("動画書き出し", systemImage: "film")
                }
                .tint(.orange)
            }
            Button {
                renameText = scene.name
                renamingScene = scene
            } label: {
                Label("名前変更", systemImage: "pencil")
            }
            .tint(.blue)
        }
        .contextMenu {
            if !scene.frameFileNames.isEmpty {
                Button {
                    exportingScene = scene
                } label: {
                    Label("動画を書き出す", systemImage: "film")
                }
            }
            Button {
                renameText = scene.name
                renamingScene = scene
            } label: {
                Label("名前を変更", systemImage: "pencil")
            }
            if frameStore.scenes.count > 1 {
                Button(role: .destructive) {
                    deletingScene = scene
                } label: {
                    Label("シーンを削除", systemImage: "trash")
                }
            }
        }
    }
}
