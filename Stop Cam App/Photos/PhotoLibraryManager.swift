import Photos
import UIKit

/// 写真アプリへの保存と「StopCam」アルバム管理を担うシングルトン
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
            // 既存アルバムを使用
            self.album = existing
            DispatchQueue.main.async { completion(true) }
            return
        }

        // 新規アルバムを作成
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

    /// 1フレームを「StopCam」アルバムに JPEG として保存する
    func saveImage(_ image: UIImage, completion: @escaping (Bool) -> Void) {
        guard let album else {
            completion(false)
            return
        }

        PHPhotoLibrary.shared().performChanges({
            let createReq = PHAssetChangeRequest.creationRequestForAsset(from: image)
            createReq.creationDate = Date()
            if let placeholder = createReq.placeholderForCreatedAsset,
               let albumReq = PHAssetCollectionChangeRequest(for: album) {
                albumReq.addAssets([placeholder] as NSArray)
            }
        }) { success, _ in
            DispatchQueue.main.async { completion(success) }
        }
    }
}
