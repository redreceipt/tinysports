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

private func fillDot(originX: CGFloat, originY: CGFloat, size: CGFloat, color: CGColor, in context: CGContext) {
    context.setFillColor(color)
    context.fillEllipse(in: CGRect(x: originX, y: originY, width: size, height: size))
}

private func drawDotLetter(
    origin: CGPoint,
    pattern: [String],
    dotSize: CGFloat,
    gap: CGFloat,
    color: CGColor,
    in context: CGContext
) {
    for (row, values) in pattern.enumerated() {
        for (column, value) in values.enumerated() where value == "1" {
            let originX = origin.x + CGFloat(column) * (dotSize + gap)
            let originY = origin.y + CGFloat(row) * (dotSize + gap)
            fillDot(originX: originX, originY: originY, size: dotSize, color: color, in: context)
        }
    }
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

    let primary = color(255, 176, 0)
    let dimDot = color(255, 176, 0, 0.22)
    let dotSize: CGFloat = 48
    let gap: CGFloat = 20

    for row in 0 ..< 7 {
        for column in 0 ..< 13 {
            fillDot(
                originX: 92 + CGFloat(column) * (dotSize + gap),
                originY: 274 + CGFloat(row) * (dotSize + gap),
                size: 10,
                color: dimDot,
                in: context
            )
        }
    }

    drawDotLetter(
        origin: CGPoint(x: 190, y: 274),
        pattern: [
            "00100",
            "00100",
            "00100",
            "00100",
            "00100",
            "00100",
            "11111"
        ],
        dotSize: dotSize,
        gap: gap,
        color: primary,
        in: context
    )

    drawDotLetter(
        origin: CGPoint(x: 548, y: 274),
        pattern: [
            "11111",
            "10000",
            "10000",
            "11111",
            "00001",
            "00001",
            "11111"
        ],
        dotSize: dotSize,
        gap: gap,
        color: primary,
        in: context
    )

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
