import SwiftUI

/// 品牌图标视图。**直接取运行中 app 的真实图标**（`NSApplication.applicationIconImage`），
/// 而不是引用某个单独的图片资源。
///
/// 换图标只需换 `AppIcon.appiconset`。
struct BrandIcon: View {
    var size: CGFloat

    var body: some View {
        Image(nsImage: NSApplication.shared.applicationIconImage)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
