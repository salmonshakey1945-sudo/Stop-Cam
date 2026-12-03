import UIKit
import Combine

/// シーン（フォルダ）ごとのフレームを管理・永続化するクラス
class FrameStore: ObservableObject {
    @Published var scenes: [SceneFolder] = []
    @Published var currentSceneID: UUID
    @Published var frames: [UIImage] = []

    private let baseDirectory: URL
    private let metadataURL: URL

    /// 現在選択中のシーン
    var currentScene: SceneFolder? {
        scenes.first { $0.id == currentSceneID }
    }

    var currentSceneName: String {
        currentScene?.name ?? "シーン1"
    }

    /// 直前のフレーム（オニオンスキン表示用）
    var lastFrame: UIImage? {
        frames.last
    }

    var frameCount: Int {
        frames.count
    }

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.baseDirectory = docs.appendingPathComponent("StopCamScenes", isDirectory: true)
        self.metadataURL = baseDirectory.appendingPathComponent("scenes.json")
        self.currentSceneID = UUID()

        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        loadMetadata()
    }

    // MARK: - Scene Management

    /// 新しいシーンを作成して切り替える
    @discardableResult
    func createScene(name: String? = nil) -> SceneFolder {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let sceneName = trimmed.isEmpty ? "シーン \(scenes.count + 1)" : trimmed
        let newScene = SceneFolder(name: sceneName)
        scenes.append(newScene)
        saveMetadata()
        selectScene(newScene.id)
        return newScene
    }

    /// 指定したシーンに切り替える
    func selectScene(_ id: UUID) {
        guard scenes.contains(where: { $0.id == id }) else { return }
        currentSceneID = id
        loadFramesForCurrentScene()
    }

    /// シーン名を変更する
    func renameScene(_ id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = scenes.firstIndex(where: { $0.id == id }) else { return }
        scenes[idx].name = trimmed
        saveMetadata()
    }

    /// シーンを削除する（最低1つは残す）
    func deleteScene(_ id: UUID) {
        guard scenes.count > 1,
              let idx = scenes.firstIndex(where: { $0.id == id }) else { return }

        let dir = sceneDirectory(for: id)
        try? FileManager.default.removeItem(at: dir)
        scenes.remove(at: idx)

        if currentSceneID == id, let first = scenes.first {
            currentSceneID = first.id
            loadFramesForCurrentScene()
        }
        saveMetadata()
    }

    /// シーンの先頭サムネイルを取得する（一覧表示用）
    func thumbnail(for scene: SceneFolder) -> UIImage? {
        guard let lastFile = scene.frameFileNames.last else { return nil }
        let url = sceneDirectory(for: scene.id).appendingPathComponent(lastFile)
        return UIImage(contentsOfFile: url.path)
    }

    // MARK: - Frame Management

    func addFrame(_ image: UIImage) {
        guard let idx = scenes.firstIndex(where: { $0.id == currentSceneID }) else { return }

        let fileName = "frame_\(UUID().uuidString).jpg"
        let dir = sceneDirectory(for: currentSceneID)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let fileURL = dir.appendingPathComponent(fileName)
        if let data = image.jpegData(compressionQuality: 0.92) {
            try? data.write(to: fileURL)
        }

        scenes[idx].frameFileNames.append(fileName)
        frames.append(image)
        saveMetadata()
    }

    func removeFrame(at index: Int) {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }),
              index >= 0, index < frames.count else { return }

        let fileName = scenes[sceneIdx].frameFileNames[index]
        let fileURL = sceneDirectory(for: currentSceneID).appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: fileURL)

        scenes[sceneIdx].frameFileNames.remove(at: index)
        frames.remove(at: index)
        saveMetadata()
    }

    func clear() {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }) else { return }
        let dir = sceneDirectory(for: currentSceneID)
        try? FileManager.default.removeItem(at: dir)
        scenes[sceneIdx].frameFileNames.removeAll()
        frames.removeAll()
        saveMetadata()
    }

    // MARK: - Persistence

    private func sceneDirectory(for id: UUID) -> URL {
        baseDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private func loadMetadata() {
        if let data = try? Data(contentsOf: metadataURL),
           let decoded = try? JSONDecoder().decode([SceneFolder].self, from: data),
           !decoded.isEmpty {
            self.scenes = decoded
            self.currentSceneID = decoded[0].id
            loadFramesForCurrentScene()
        } else {
            let initial = SceneFolder(name: "シーン 1")
            self.scenes = [initial]
            self.currentSceneID = initial.id
            saveMetadata()
        }
    }

    private func saveMetadata() {
        if let data = try? JSONEncoder().encode(scenes) {
            try? data.write(to: metadataURL)
        }
    }

    private func loadFramesForCurrentScene() {
        guard let scene = currentScene else {
            frames = []
            return
        }
        let dir = sceneDirectory(for: scene.id)
        frames = scene.frameFileNames.compactMap { fileName in
            let url = dir.appendingPathComponent(fileName)
            return UIImage(contentsOfFile: url.path)
        }
    }
}
