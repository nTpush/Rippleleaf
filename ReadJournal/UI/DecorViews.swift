import SwiftUI

/// 装饰图有明确布局尺寸，不参与点击，也不进入 VoiceOver 阅读顺序。
struct DecorImage: View {
    @EnvironmentObject private var app: AppState
    let name: String?
    let width: CGFloat
    var rotation: Double = 0
    var opacity: Double = 0.95

    var body: some View {
        Group {
            if app.decor.enabled, let name, let image = app.decor.image(name) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width, height: width)
                    .rotationEffect(.degrees(rotation))
                    .opacity(opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct CornerTape: View {
    let name: String
    var width: CGFloat = 80
    var rotation: Double = -6

    var body: some View {
        DecorImage(name: name, width: width, rotation: rotation, opacity: 0.9)
    }
}

struct DecorSticker: View {
    let name: String?
    let width: CGFloat
    var rotation: Double = 0

    var body: some View {
        DecorImage(name: name, width: width, rotation: rotation)
    }
}
