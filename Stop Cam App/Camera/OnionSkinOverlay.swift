import SwiftUI

/// 前フレームを半透明で重ねるオニオンスキンオーバーレイ
struct OnionSkinOverlay: View {
    let image: UIImage?
    /// 0.0（透明）〜 1.0（不透明）
    let opacity: Double

    var body: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .opacity(opacity)
                .allowsHitTesting(false)   // タッチを透過させる
                .clipped()
        }
    }
}
