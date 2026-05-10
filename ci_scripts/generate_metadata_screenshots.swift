import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

private let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
private let outputDirectory = root.appendingPathComponent("metadata/screenshots")
private let canvas = CGSize(width: 396, height: 484)

private enum Palette {
    static let black = NSColor(calibratedRed: 0, green: 0, blue: 0, alpha: 1)
    static let panel = NSColor(calibratedRed: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1)
    static let panelRaised = NSColor(calibratedRed: 41 / 255, green: 41 / 255, blue: 44 / 255, alpha: 1)
    static let amber = NSColor(calibratedRed: 1, green: 176 / 255, blue: 0, alpha: 1)
    static let live = NSColor(calibratedRed: 50 / 255, green: 215 / 255, blue: 75 / 255, alpha: 1)
    static let white = NSColor.white
    static let gray = NSColor(calibratedRed: 142 / 255, green: 142 / 255, blue: 147 / 255, alpha: 1)
}

private struct TeamLine {
    let abbreviation: String
    let score: String
    let isLeader: Bool
}

private struct ScoreCard {
    let status: String
    let statusColor: NSColor
    let isFavorite: Bool
    let teams: [TeamLine]
}

private func topRect(xOffset: CGFloat, yOffset: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
    CGRect(x: xOffset, y: canvas.height - yOffset - height, width: width, height: height)
}

private func fill(_ color: NSColor, in rect: CGRect, radius: CGFloat = 0) {
    color.setFill()

    if radius > 0 {
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    } else {
        rect.fill()
    }
}

private func stroke(_ color: NSColor, in rect: CGRect, radius: CGFloat, lineWidth: CGFloat) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    path.lineWidth = lineWidth
    color.setStroke()
    path.stroke()
}

// swiftlint:disable:next function_parameter_count
private func text(
    _ value: String,
    xOffset: CGFloat,
    yOffset: CGFloat,
    width: CGFloat,
    height: CGFloat,
    font: NSFont,
    color: NSColor,
    alignment: NSTextAlignment = .left
) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = alignment

    let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: paragraph
    ]

    NSString(string: value).draw(
        in: topRect(xOffset: xOffset, yOffset: yOffset, width: width, height: height),
        withAttributes: attributes
    )
}

private func drawHeader(title: String, subtitle: String) {
    fill(Palette.amber, in: topRect(xOffset: 24, yOffset: 32, width: 62, height: 30), radius: 15)
    text(
        title,
        xOffset: 24,
        yOffset: 37,
        width: 62,
        height: 16,
        font: .monospacedSystemFont(ofSize: 14, weight: .bold),
        color: Palette.black,
        alignment: .center
    )
    text(
        subtitle,
        xOffset: 96,
        yOffset: 38,
        width: 196,
        height: 16,
        font: .monospacedSystemFont(ofSize: 13, weight: .regular),
        color: Palette.gray
    )
}

private func drawCard(_ card: ScoreCard, yOffset: CGFloat) {
    let rect = topRect(xOffset: 24, yOffset: yOffset, width: 348, height: 142)

    fill(Palette.panel, in: rect, radius: 24)
    stroke(
        card.isFavorite ? Palette.amber : Palette.panelRaised,
        in: rect,
        radius: 24,
        lineWidth: card.isFavorite ? 2 : 1
    )
    fill(
        card.statusColor,
        in: topRect(xOffset: 42, yOffset: yOffset + 24, width: 8, height: 8),
        radius: 4
    )
    text(
        card.status,
        xOffset: 58,
        yOffset: yOffset + 17,
        width: 190,
        height: 18,
        font: .monospacedSystemFont(ofSize: 14, weight: .semibold),
        color: card.statusColor
    )

    if card.isFavorite {
        text(
            "FAV",
            xOffset: 312,
            yOffset: yOffset + 16,
            width: 36,
            height: 20,
            font: .systemFont(ofSize: 12, weight: .semibold),
            color: Palette.amber,
            alignment: .right
        )
    }

    for (index, team) in card.teams.enumerated() {
        let rowY = yOffset + 50 + CGFloat(index * 42)
        text(
            team.abbreviation,
            xOffset: 42,
            yOffset: rowY + 8,
            width: 88,
            height: 22,
            font: .monospacedSystemFont(ofSize: 23, weight: .semibold),
            color: team.isLeader ? Palette.white : Palette.gray
        )
        text(
            team.score,
            xOffset: 206,
            yOffset: rowY,
            width: 128,
            height: 36,
            font: .monospacedDigitSystemFont(ofSize: 39, weight: .bold),
            color: team.isLeader ? Palette.amber : Palette.gray,
            alignment: .right
        )
    }
}

private func writePNG(named fileName: String, draw: () -> Void) throws {
    let image = NSImage(size: canvas)
    image.lockFocus()
    Palette.black.setFill()
    NSRect(origin: .zero, size: canvas).fill()
    draw()
    image.unlockFocus()

    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let data = bitmap.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }

    try data.write(to: outputDirectory.appendingPathComponent(fileName), options: .atomic)
}

try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

try writePNG(named: "watch-scoreboard-live.png") {
    drawHeader(title: "NFL", subtitle: "1 LIVE")
    drawCard(
        ScoreCard(
            status: "LIVE Q3 08:21",
            statusColor: Palette.live,
            isFavorite: true,
            teams: [
                TeamLine(abbreviation: "BUF", score: "17", isLeader: true),
                TeamLine(abbreviation: "NE", score: "14", isLeader: false)
            ]
        ),
        yOffset: 88
    )
    drawCard(
        ScoreCard(
            status: "8:20 PM",
            statusColor: Palette.gray,
            isFavorite: false,
            teams: [
                TeamLine(abbreviation: "PHI", score: "0", isLeader: false),
                TeamLine(abbreviation: "DAL", score: "0", isLeader: false)
            ]
        ),
        yOffset: 246
    )
}

try writePNG(named: "watch-scoreboard-final.png") {
    drawHeader(title: "NBA", subtitle: "2 GAMES")
    drawCard(
        ScoreCard(
            status: "FINAL",
            statusColor: Palette.amber,
            isFavorite: false,
            teams: [
                TeamLine(abbreviation: "NY", score: "109", isLeader: false),
                TeamLine(abbreviation: "BOS", score: "114", isLeader: true)
            ]
        ),
        yOffset: 88
    )
    drawCard(
        ScoreCard(
            status: "LIVE Q4 04:12",
            statusColor: Palette.live,
            isFavorite: true,
            teams: [
                TeamLine(abbreviation: "LAL", score: "101", isLeader: true),
                TeamLine(abbreviation: "GS", score: "98", isLeader: false)
            ]
        ),
        yOffset: 246
    )
}

try writePNG(named: "watch-favorites.png") {
    text(
        "Favorites",
        xOffset: 24,
        yOffset: 34,
        width: 220,
        height: 28,
        font: .systemFont(ofSize: 26, weight: .bold),
        color: Palette.white
    )
    fill(Palette.panel, in: topRect(xOffset: 24, yOffset: 84, width: 348, height: 46), radius: 18)
    text(
        "Search",
        xOffset: 62,
        yOffset: 98,
        width: 220,
        height: 18,
        font: .systemFont(ofSize: 16, weight: .medium),
        color: Palette.gray
    )
    text(
        "NFL",
        xOffset: 24,
        yOffset: 160,
        width: 80,
        height: 18,
        font: .monospacedSystemFont(ofSize: 14, weight: .semibold),
        color: Palette.amber
    )

    let rows = [("Buffalo Bills", "BUF"), ("New England Patriots", "NE"), ("Dallas Cowboys", "DAL")]
    for (index, row) in rows.enumerated() {
        let rowY = 190 + CGFloat(index * 70)
        fill(Palette.panel, in: topRect(xOffset: 24, yOffset: rowY, width: 348, height: 56), radius: 18)
        text(
            row.0,
            xOffset: 44,
            yOffset: rowY + 10,
            width: 230,
            height: 20,
            font: .systemFont(ofSize: 17, weight: .semibold),
            color: Palette.white
        )
        text(
            row.1,
            xOffset: 44,
            yOffset: rowY + 32,
            width: 80,
            height: 16,
            font: .monospacedSystemFont(ofSize: 12, weight: .regular),
            color: Palette.gray
        )
        text(
            index < 2 ? "FAV" : "ADD",
            xOffset: 300,
            yOffset: rowY + 18,
            width: 42,
            height: 18,
            font: .systemFont(ofSize: 12, weight: .semibold),
            color: index < 2 ? Palette.amber : Palette.gray,
            alignment: .right
        )
    }
}
