import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private struct IconAsset {
    let path: String
    let pixels: Int
}

private let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
private let assets: [IconAsset] = [
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-20@2x.png", pixels: 40),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-20@3x.png", pixels: 60),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-29@2x.png", pixels: 58),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-29@3x.png", pixels: 87),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-40@2x.png", pixels: 80),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-40@3x.png", pixels: 120),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-60@2x.png", pixels: 120),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-60@3x.png", pixels: 180),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png", pixels: 1024),
    IconAsset(
        path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/Watch38mmNotificationCenter.png",
        pixels: 48
    ),
    IconAsset(
        path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/Watch42mmNotificationCenter.png",
        pixels: 55
    ),
    IconAsset(
        path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/WatchCompanionSettings@2x.png",
        pixels: 58
    ),
    IconAsset(
        path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/WatchCompanionSettings@3x.png",
        pixels: 87
    ),
    IconAsset(
        path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/Watch38MM42MMHomeScreen.png",
        pixels: 80
    ),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/Watch40MMHomeScreen.png", pixels: 88),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/Watch44MMHomeScreen.png", pixels: 100),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/Watch38MMShortLook.png", pixels: 172),
    IconAsset(
        path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/Watch40MM42MMShortLook.png",
        pixels: 196
    ),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/Watch44MMShortLook.png", pixels: 216),
    IconAsset(path: "TinySportsWatchApp/Assets.xcassets/WatchAppIcon.appiconset/WatchAppIcon-1024.png", pixels: 1024)
]

private func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

private func fillRoundedRect(
    _ rect: CGRect,
    radius: CGFloat,
    color: CGColor,
    in context: CGContext
) {
    context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.setFillColor(color)
    context.fillPath()
}

private func renderIcon(pixels: Int, to url: URL) throws {
    guard let context = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        throw CocoaError(.featureUnsupported)
    }

    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)

    context.setFillColor(color(0, 0, 0))
    context.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))

    let panel = color(28, 28, 30)
    let row = color(41, 41, 44)
    let primary = color(255, 176, 0)
    let secondary = color(255, 255, 255)
    let accent = color(255, 176, 0)

    fillRoundedRect(CGRect(x: 172, y: 198, width: 680, height: 628), radius: 72, color: panel, in: context)
    fillRoundedRect(CGRect(x: 224, y: 270, width: 576, height: 184), radius: 36, color: row, in: context)
    fillRoundedRect(CGRect(x: 224, y: 522, width: 576, height: 184), radius: 36, color: row, in: context)
    fillRoundedRect(CGRect(x: 224, y: 758, width: 576, height: 18), radius: 9, color: accent, in: context)

    fillRoundedRect(CGRect(x: 284, y: 342, width: 152, height: 32), radius: 16, color: secondary, in: context)
    fillRoundedRect(CGRect(x: 284, y: 594, width: 152, height: 32), radius: 16, color: secondary, in: context)
    fillRoundedRect(CGRect(x: 600, y: 318, width: 48, height: 80), radius: 18, color: primary, in: context)
    fillRoundedRect(CGRect(x: 688, y: 318, width: 48, height: 80), radius: 18, color: primary, in: context)
    fillRoundedRect(CGRect(x: 600, y: 570, width: 48, height: 80), radius: 18, color: primary, in: context)
    fillRoundedRect(CGRect(x: 688, y: 570, width: 48, height: 80), radius: 18, color: primary, in: context)

    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
          ) else {
        throw CocoaError(.fileWriteUnknown)
    }

    CGImageDestinationAddImage(destination, image, nil)
    if !CGImageDestinationFinalize(destination) {
        throw CocoaError(.fileWriteUnknown)
    }
}

for asset in assets {
    try renderIcon(pixels: asset.pixels, to: root.appendingPathComponent(asset.path))
}
