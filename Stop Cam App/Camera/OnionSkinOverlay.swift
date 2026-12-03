import SwiftUI

/// 前フレームの色味フィルタープリセット
enum OnionTintOption: String, CaseIterable, Identifiable {
    case none = "通常"
    case mono = "モノクロ"
    case red  = "赤"
    case blue = "青"
    case green = "緑"

    var id: String { rawValue }

    var color: Color? {
        switch self {
        case .none, .mono: return nil
        case .red:   return Color(red: 1.0, green: 0.45, blue: 0.45)
        case .blue:  return Color(red: 0.45, green: 0.72, blue: 1.0)
        case .green: return Color(red: 0.45, green: 1.0, blue: 0.58)
        }
    }
}

/// 前フレームを半透明＋色彩調整して重ねるオニオンスキンオーバーレイ
struct OnionSkinOverlay: View {
    let image: UIImage?
    /// 0.0（透明）〜 1.0（不透明）
    let opacity: Double
    /// 彩度（0.0 = モノクロ, 1.0 = 標準, 2.0 = 鮮やか）
    var saturation: Double = 1.0
    /// 明るさ（-0.4 〜 +0.4）
    var brightness: Double = 0.0
    /// 色味フィルター
    var tintOption: OnionTintOption = .none

    var body: some View {
        if let image {
            let effectiveSaturation = (tintOption == .mono) ? 0.0 : saturation

            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .saturation(effectiveSaturation)
                .brightness(brightness)
                .modifier(ColorMultiplyModifier(color: tintOption.color))
                .opacity(opacity)
                .allowsHitTesting(false)
                .clipped()
        }
    }
}

private struct ColorMultiplyModifier: ViewModifier {
    let color: Color?

    func body(content: Content) -> some View {
        if let color {
            content.colorMultiply(color)
        } else {
            content
        }
    }
}
