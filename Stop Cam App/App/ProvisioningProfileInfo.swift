import Foundation

/// アプリ内の embedded.mobileprovision から署名（プロビジョニングプロファイル）の有効期限を読み取るヘルパー
struct ProvisioningProfileInfo {
    let expirationDate: Date

    /// 残り時間（秒）
    var remainingTimeInterval: TimeInterval {
        expirationDate.timeIntervalSinceNow
    }

    /// 残り日数（切り捨て）
    var remainingDays: Int {
        max(Int(floor(remainingTimeInterval / 86400)), 0)
    }

    /// 残り時間（日を除いた端数の時間）
    var remainingHours: Int {
        let rem = max(remainingTimeInterval, 0)
        return Int(floor(rem.truncatingRemainder(dividingBy: 86400) / 3600))
    }

    /// 短い表示用テキスト（例: "残り 6日" / "残り 12時間"）
    var shortRemainingText: String {
        if remainingTimeInterval <= 0 {
            return "期限切れ"
        } else if remainingDays >= 1 {
            return "残り \(remainingDays)日"
        } else {
            let hours = max(Int(ceil(remainingTimeInterval / 3600)), 1)
            return "残り \(hours)時間"
        }
    }

    /// 詳細表示用テキスト（例: "残り 6日 23時間"）
    var detailedRemainingText: String {
        if remainingTimeInterval <= 0 {
            return "期限切れ（Mac の Xcode で更新してください）"
        } else if remainingDays >= 1 {
            return "残り \(remainingDays)日 \(remainingHours)時間"
        } else {
            let hours = max(Int(ceil(remainingTimeInterval / 3600)), 1)
            return "残り約 \(hours)時間"
        }
    }

    /// 有効期限の日時フォーマット済み文字列
    var formattedExpirationDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyy/MM/dd HH:mm"
        return formatter.string(from: expirationDate)
    }

    /// 残り2日以内かどうか（警告表示用）
    var isExpiringSoon: Bool {
        remainingTimeInterval <= 2 * 86400
    }

    /// 現在のアプリバンドルから署名情報を取得する
    static func current() -> ProvisioningProfileInfo? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let content = String(data: data, encoding: .isoLatin1),
              let startRange = content.range(of: "<plist"),
              let endRange = content.range(of: "</plist>") else {
            return nil
        }

        let plistString = String(content[startRange.lowerBound..<endRange.upperBound])
        guard let plistData = plistString.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(
                  from: plistData,
                  options: [],
                  format: nil
              ) as? [String: Any],
              let expiration = plist["ExpirationDate"] as? Date else {
            return nil
        }

        return ProvisioningProfileInfo(expirationDate: expiration)
    }
}
