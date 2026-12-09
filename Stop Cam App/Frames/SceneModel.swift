import Foundation

/// 撮影シーン（フォルダ）を表すモデル
struct SceneFolder: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    let createdAt: Date
    var frameFileNames: [String]
    /// アプリ内ファイル名 -> 写真アプリの PHAsset.localIdentifier
    var frameAssetIDs: [String: String]
    /// シーンごとに保存されるカラーパレット（HEX文字列）
    var paletteHexColors: [String]

    /// 煙・砂ぼこり・爆発FXなどで使いやすい初期パレット
    static let defaultPaletteHexes: [String] = [
        "#FFFFFF", // 白（煙）
        "#9E9E9E", // グレー（砂ぼこり・煙）
        "#FF3B30", // 赤（炎・レーザー）
        "#FF9500", // オレンジ（爆発）
        "#FFCC00", // 黄（閃光）
        "#5AC8FA"  // 水色（衝撃波）
    ]

    init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        frameFileNames: [String] = [],
        frameAssetIDs: [String: String] = [:],
        paletteHexColors: [String] = SceneFolder.defaultPaletteHexes
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.frameFileNames = frameFileNames
        self.frameAssetIDs = frameAssetIDs
        self.paletteHexColors = paletteHexColors
    }

    enum CodingKeys: String, CodingKey {
        case id, name, createdAt, frameFileNames, frameAssetIDs, paletteHexColors
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        frameFileNames = try container.decode([String].self, forKey: .frameFileNames)
        frameAssetIDs = try container.decodeIfPresent([String: String].self, forKey: .frameAssetIDs) ?? [:]
        paletteHexColors = try container.decodeIfPresent([String].self, forKey: .paletteHexColors)
            ?? SceneFolder.defaultPaletteHexes
    }
}
