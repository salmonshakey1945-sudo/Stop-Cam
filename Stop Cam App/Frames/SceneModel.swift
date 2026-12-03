import Foundation

/// 撮影シーン（フォルダ）を表すモデル
struct SceneFolder: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    let createdAt: Date
    var frameFileNames: [String]
    /// アプリ内ファイル名 -> 写真アプリの PHAsset.localIdentifier
    var frameAssetIDs: [String: String]

    init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        frameFileNames: [String] = [],
        frameAssetIDs: [String: String] = [:]
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.frameFileNames = frameFileNames
        self.frameAssetIDs = frameAssetIDs
    }

    enum CodingKeys: String, CodingKey {
        case id, name, createdAt, frameFileNames, frameAssetIDs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        frameFileNames = try container.decode([String].self, forKey: .frameFileNames)
        frameAssetIDs = try container.decodeIfPresent([String: String].self, forKey: .frameAssetIDs) ?? [:]
    }
}
