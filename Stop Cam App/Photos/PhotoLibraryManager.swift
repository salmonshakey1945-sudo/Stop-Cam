import Photos
import UIKit

/// 写真アプリへの保存・削除と「StopCam」アルバム管理を担うシングルトン
final class PhotoLibraryManager {
    static let shared = PhotoLibraryManager()
    private let albumName = "StopCam"
    private var album: PHAssetCollection?

    private init() {}

    // MARK: - Permission

    /// 写真ライブラリへのアクセス権限を要求する
    func requestPermission(completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            DispatchQueue.main.async {
                completion(status == .authorized || status == .limited)
            }
        }
    }

    // MARK: - Album Setup

    /// 「StopCam」アルバムを取得または新規作成する
    func setupAlbum(completion: @escaping (Bool) -> Void) {
        let fetchOptions = PHFetchOptions()
        fetchOptions.predicate = NSPredicate(format: "title = %@", albumName)
        let collections = PHAssetCollection.fetchAssetCollections(
            with: .album, subtype: .any, options: fetchOptions)

        if let existing = collections.firstObject {
            self.album = existing
            DispatchQueue.main.async { completion(true) }
            return
        }

        PHPhotoLibrary.shared().performChanges({
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(
                withTitle: self.albumName)
        }) { success, _ in
            if success {
                let result = PHAssetCollection.fetchAssetCollections(
                    with: .album, subtype: .any, options: fetchOptions)
                self.album = result.firstObject
            }
            DispatchQueue.main.async { completion(success) }
        }
    }

    // MARK: - Save

    /// 1フレームを「StopCam」アルバムに JPEG として保存し、アセットの localIdentifier を返す
    func saveImage(_ image: UIImage, completion: @escaping (String?) -> Void) {
        guard let album else {
            completion(nil)
            return
        }

        var savedIdentifier: String?
        PHPhotoLibrary.shared().performChanges({
            let createReq = PHAssetChangeRequest.creationRequestForAsset(from: image)
            createReq.creationDate = Date()
            if let placeholder = createReq.placeholderForCreatedAsset {
                savedIdentifier = placeholder.localIdentifier
                if let albumReq = PHAssetCollectionChangeRequest(for: album) {
                    albumReq.addAssets([placeholder] as NSArray)
                }
            }
        }) { success, _ in
            DispatchQueue.main.async {
                completion(success ? savedIdentifier : nil)
            }
        }
    }

    /// 書き出した動画ファイル（MP4）を「StopCam」アルバムに保存する
    func saveVideo(at fileURL: URL, completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.shared().performChanges({
            let createReq = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: fileURL)
            createReq?.creationDate = Date()
            if let album = self.album,
               let placeholder = createReq?.placeholderForCreatedAsset,
               let albumReq = PHAssetCollectionChangeRequest(for: album) {
                albumReq.addAssets([placeholder] as NSArray)
            }
        }) { success, _ in
            DispatchQueue.main.async {
                completion(success)
            }
        }
    }

    // MARK: - Delete (最近削除した項目へ移動)

    /// 指定した localIdentifier の写真を写真アプリから削除する（最近削除した項目へ移動）
    func deleteAssets(localIdentifiers: [String], completion: ((Bool) -> Void)? = nil) {
        let validIDs = localIdentifiers.filter { !$0.isEmpty }
        guard !validIDs.isEmpty else {
            completion?(true)
            return
        }

        let assets = PHAsset.fetchAssets(withLocalIdentifiers: validIDs, options: nil)
        guard assets.count > 0 else {
            completion?(true)
            return
        }

        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(assets)
        }) { success, _ in
            DispatchQueue.main.async {
                completion?(success)
            }
        }
    }
}
