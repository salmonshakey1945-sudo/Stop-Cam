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

    /// シーンを削除する（最低1つは残す・写真アプリ内の画像も最近削除した項目へ移動）
    func deleteScene(_ id: UUID) {
        guard scenes.count > 1,
              let idx = scenes.firstIndex(where: { $0.id == id }) else { return }

        let assetIDs = scenes[idx].frameFileNames.compactMap { scenes[idx].frameAssetIDs[$0] }
        PhotoLibraryManager.shared.deleteAssets(localIdentifiers: assetIDs)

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

    /// 指定したシーンIDの全フレーム画像リストを取得する（動画書き出し用）
    func loadFrames(for sceneID: UUID) -> [UIImage] {
        guard let scene = scenes.first(where: { $0.id == sceneID }) else { return [] }
        let dir = sceneDirectory(for: scene.id)
        return scene.frameFileNames.compactMap { fileName in
            let url = dir.appendingPathComponent(fileName)
            return UIImage(contentsOfFile: url.path)
        }
    }

    // MARK: - Frame Management

    @discardableResult
    func addFrame(_ image: UIImage) -> String {
        let fileName = "frame_\(UUID().uuidString).jpg"
        guard let idx = scenes.firstIndex(where: { $0.id == currentSceneID }) else { return fileName }

        let dir = sceneDirectory(for: currentSceneID)
        let origDir = originalsDirectory(for: currentSceneID)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: origDir, withIntermediateDirectories: true)

        let fileURL = dir.appendingPathComponent(fileName)
        let origURL = origDir.appendingPathComponent(fileName)
        if let data = image.jpegData(compressionQuality: 0.92) {
            try? data.write(to: fileURL)
            // 描き込みリセット用に撮影直後のオリジナル画像を保持
            try? data.write(to: origURL)
        }

        scenes[idx].frameFileNames.append(fileName)
        frames.append(image)
        saveMetadata()
        return fileName
    }

    /// 保存完了後に写真アプリの localIdentifier を紐付ける
    func attachAssetID(_ assetID: String, toFileName fileName: String) {
        for idx in scenes.indices {
            if scenes[idx].frameFileNames.contains(fileName) {
                scenes[idx].frameAssetIDs[fileName] = assetID
                saveMetadata()
                break
            }
        }
    }

    /// 1フレームを削除し、写真アプリからも最近削除した項目へ移動する
    func removeFrame(at index: Int) {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }),
              index >= 0, index < frames.count else { return }

        let fileName = scenes[sceneIdx].frameFileNames[index]
        if let assetID = scenes[sceneIdx].frameAssetIDs.removeValue(forKey: fileName) {
            PhotoLibraryManager.shared.deleteAssets(localIdentifiers: [assetID])
        }

        let fileURL = sceneDirectory(for: currentSceneID).appendingPathComponent(fileName)
        let origURL = originalsDirectory(for: currentSceneID).appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: fileURL)
        try? FileManager.default.removeItem(at: origURL)

        scenes[sceneIdx].frameFileNames.remove(at: index)
        frames.remove(at: index)
        saveMetadata()
    }

    /// 現在のシーンの全フレームを削除し、写真アプリからも最近削除した項目へ移動・パレットもリセットする
    func clear() {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }) else { return }

        let assetIDs = scenes[sceneIdx].frameFileNames.compactMap {
            scenes[sceneIdx].frameAssetIDs[$0]
        }
        PhotoLibraryManager.shared.deleteAssets(localIdentifiers: assetIDs)

        let dir = sceneDirectory(for: currentSceneID)
        try? FileManager.default.removeItem(at: dir)
        scenes[sceneIdx].frameFileNames.removeAll()
        scenes[sceneIdx].frameAssetIDs.removeAll()
        scenes[sceneIdx].paletteHexColors = SceneFolder.defaultPaletteHexes
        frames.removeAll()
        saveMetadata()
    }

    /// 編集済み（FX描き込み済み）の画像で指定インデックスのフレームを更新する
    func updateFrame(at index: Int, with newImage: UIImage) {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }),
              index >= 0, index < frames.count else { return }

        let fileName = scenes[sceneIdx].frameFileNames[index]
        let fileURL = sceneDirectory(for: currentSceneID).appendingPathComponent(fileName)
        if let data = newImage.jpegData(compressionQuality: 0.92) {
            try? data.write(to: fileURL)
        }

        frames[index] = newImage

        // 写真アプリにも編集後の画像を保存し、紐付けを更新
        PhotoLibraryManager.shared.saveImage(newImage) { [weak self] assetID in
            guard let self, let assetID else { return }
            self.attachAssetID(assetID, toFileName: fileName)
        }
    }

    /// 描き込みリセット用に撮影時の元画像があるか確認する
    func hasOriginalFrame(at index: Int) -> Bool {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }),
              index >= 0, index < scenes[sceneIdx].frameFileNames.count else { return false }
        let fileName = scenes[sceneIdx].frameFileNames[index]
        let origURL = originalsDirectory(for: currentSceneID).appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: origURL.path)
    }

    /// 指定フレームの描き込みをリセットし、撮影時の元画像に戻す
    @discardableResult
    func resetFrameToOriginal(at index: Int) -> UIImage? {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }),
              index >= 0, index < frames.count else { return nil }

        let fileName = scenes[sceneIdx].frameFileNames[index]
        let origURL = originalsDirectory(for: currentSceneID).appendingPathComponent(fileName)
        guard let origImage = UIImage(contentsOfFile: origURL.path) else { return nil }

        let fileURL = sceneDirectory(for: currentSceneID).appendingPathComponent(fileName)
        if let data = origImage.jpegData(compressionQuality: 0.92) {
            try? data.write(to: fileURL)
        }
        frames[index] = origImage
        return origImage
    }

    // MARK: - Scene Palette Management

    var currentPaletteHexes: [String] {
        currentScene?.paletteHexColors ?? SceneFolder.defaultPaletteHexes
    }

    func addPaletteHex(_ hex: String) {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }) else { return }
        if !scenes[sceneIdx].paletteHexColors.contains(hex) {
            scenes[sceneIdx].paletteHexColors.append(hex)
            if scenes[sceneIdx].paletteHexColors.count > 12 {
                scenes[sceneIdx].paletteHexColors.removeFirst()
            }
            saveMetadata()
        }
    }

    func removePaletteHex(at index: Int) {
        guard let sceneIdx = scenes.firstIndex(where: { $0.id == currentSceneID }),
              index >= 0,
              index < scenes[sceneIdx].paletteHexColors.count else { return }
        scenes[sceneIdx].paletteHexColors.remove(at: index)
        saveMetadata()
    }

    // MARK: - Persistence

    private func sceneDirectory(for id: UUID) -> URL {
        baseDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private func originalsDirectory(for id: UUID) -> URL {
        sceneDirectory(for: id).appendingPathComponent("originals", isDirectory: true)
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
