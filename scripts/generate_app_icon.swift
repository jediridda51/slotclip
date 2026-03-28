import AppKit
import Foundation

private enum IconDesign {
    static let baseFill = NSColor(calibratedWhite: 0.98, alpha: 1)
    static let baseBorder = NSColor(calibratedWhite: 0.82, alpha: 1)
    static let glyphFill = NSColor.black
    static let glyphStroke = NSColor.black
}

private struct IconMetrics {
    let canvasSize: CGFloat
    let cornerRadius: CGFloat
    let borderWidth: CGFloat
    let glyphSquareSize: CGFloat
    let glyphGap: CGFloat
    let glyphCornerRadius: CGFloat
    let glyphLineWidth: CGFloat

    init(canvasSize: CGFloat) {
        self.canvasSize = canvasSize
        cornerRadius = canvasSize * 0.22
        borderWidth = max(canvasSize * 0.012, 1)
        glyphSquareSize = canvasSize * 0.18
        glyphGap = canvasSize * 0.065
        glyphCornerRadius = canvasSize * 0.04
        glyphLineWidth = max(canvasSize * 0.02, 1.5)
    }
}

private func makeAppIconImage(size: CGFloat) -> NSImage {
    let metrics = IconMetrics(canvasSize: size)
    let image = NSImage(size: NSSize(width: size, height: size))

    image.lockFocus()
    defer { image.unlockFocus() }

    let canvasRect = NSRect(x: 0, y: 0, width: size, height: size)
    let backgroundPath = NSBezierPath(
        roundedRect: canvasRect.insetBy(dx: metrics.borderWidth / 2, dy: metrics.borderWidth / 2),
        xRadius: metrics.cornerRadius,
        yRadius: metrics.cornerRadius
    )
    backgroundPath.lineWidth = metrics.borderWidth
    IconDesign.baseFill.setFill()
    backgroundPath.fill()
    IconDesign.baseBorder.setStroke()
    backgroundPath.stroke()

    let totalGlyphWidth = (metrics.glyphSquareSize * 2) + metrics.glyphGap
    let glyphOriginX = floor((size - totalGlyphWidth) / 2)
    let glyphOriginY = floor((size - totalGlyphWidth) / 2)

    let glyphFrames = [
        NSRect(x: glyphOriginX, y: glyphOriginY + metrics.glyphSquareSize + metrics.glyphGap, width: metrics.glyphSquareSize, height: metrics.glyphSquareSize),
        NSRect(x: glyphOriginX + metrics.glyphSquareSize + metrics.glyphGap, y: glyphOriginY + metrics.glyphSquareSize + metrics.glyphGap, width: metrics.glyphSquareSize, height: metrics.glyphSquareSize),
        NSRect(x: glyphOriginX, y: glyphOriginY, width: metrics.glyphSquareSize, height: metrics.glyphSquareSize),
        NSRect(x: glyphOriginX + metrics.glyphSquareSize + metrics.glyphGap, y: glyphOriginY, width: metrics.glyphSquareSize, height: metrics.glyphSquareSize),
    ]

    for (index, frame) in glyphFrames.enumerated() {
        let path = NSBezierPath(
            roundedRect: frame,
            xRadius: metrics.glyphCornerRadius,
            yRadius: metrics.glyphCornerRadius
        )
        path.lineWidth = metrics.glyphLineWidth

        if index < 3 {
            IconDesign.glyphFill.setFill()
            path.fill()
        }

        IconDesign.glyphStroke.setStroke()
        path.stroke()
    }

    return image
}

private func pngData(for image: NSImage) throws -> Data {
    guard let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        throw NSError(domain: "SlotClipIconGenerator", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not encode PNG data"])
    }

    return pngData
}

private func writeIconSet(to destinationPath: String) throws {
    let fileManager = FileManager.default
    try? fileManager.removeItem(atPath: destinationPath)
    try fileManager.createDirectory(atPath: destinationPath, withIntermediateDirectories: true)

    let outputs: [(String, CGFloat)] = [
        ("icon_16x16.png", 16),
        ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32),
        ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128),
        ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256),
        ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512),
        ("icon_512x512@2x.png", 1024),
    ]

    for (filename, size) in outputs {
        let image = makeAppIconImage(size: size)
        let data = try pngData(for: image)
        let url = URL(fileURLWithPath: destinationPath).appendingPathComponent(filename)
        try data.write(to: url)
    }
}

let arguments = CommandLine.arguments
guard let outputPath = arguments.last, arguments.count >= 2 else {
    fputs("usage: swift generate_app_icon.swift <iconset-output-dir>\n", stderr)
    exit(1)
}

do {
    try writeIconSet(to: outputPath)
} catch {
    fputs("error: \(error.localizedDescription)\n", stderr)
    exit(1)
}
