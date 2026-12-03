import Foundation

/// 撮影シーン（フォルダ）を表すモデル
struct SceneFolder: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    let createdAt: Date
    var frameFileNames: [String]

    init(id: UUID = UUID(), name: String, createdAt: Date = Date(), frameFileNames: [String] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.frameFileNames = frameFileNames
    }
}
