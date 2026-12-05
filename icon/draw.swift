import CoreGraphics
import Foundation
import ImageIO

// Draws MicMute's app icon at every size macOS wants, into an .iconset folder.
// Usage: draw-icon <output.iconset>
// Everything is laid out on a 1024 point canvas with the origin at the bottom left.

let canvas: CGFloat = 1024
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: sRGB, components: [red, green, blue, alpha])!
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: nil)!
}

/// The macOS icon shape is a superellipse, not a rounded rectangle: its corners ease in.
func squircle(in rect: CGRect) -> CGPath {
    let exponent: CGFloat = 5
    let steps = 720
    let path = CGMutablePath()
    for step in 0..<steps {
        let angle = CGFloat(step) / CGFloat(steps) * 2 * .pi
        let (cosine, sine) = (cos(angle), sin(angle))
        let point = CGPoint(
            x: rect.midX + rect.width / 2 * (cosine < 0 ? -1 : 1) * pow(abs(cosine), 2 / exponent),
            y: rect.midY + rect.height / 2 * (sine < 0 ? -1 : 1) * pow(abs(sine), 2 / exponent)
        )
        if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    path.closeSubpath()
    return path
}

/// - Parameter scale: Pixels per canvas point. Shadows are measured in pixels, so they need it.
func drawIcon(in context: CGContext, scale: CGFloat) {
    let vertical = (top: CGPoint(x: 512, y: 924), bottom: CGPoint(x: 512, y: 100))
    let plate = squircle(in: CGRect(x: 100, y: 100, width: 824, height: 824))

    func shadow(offset: CGFloat, blur: CGFloat, alpha: CGFloat) {
        context.setShadow(
            offset: CGSize(width: 0, height: -offset * scale),
            blur: blur * scale,
            color: color(0, 0, 0, alpha)
        )
    }

    // The plate, with the drop shadow Apple's own icons sit on.
    context.saveGState()
    shadow(offset: 10, blur: 20, alpha: 0.3)
    context.addPath(plate)
    context.setFillColor(color(0.09, 0.09, 0.10))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(plate)
    context.clip()
    context.drawLinearGradient(
        gradient([color(0.27, 0.27, 0.30), color(0.08, 0.08, 0.09)]),
        start: vertical.top,
        end: vertical.bottom,
        options: []
    )
    // A soft pool of light behind the mic.
    context.drawRadialGradient(
        gradient([color(1, 1, 1, 0.10), color(1, 1, 1, 0)]),
        startCenter: CGPoint(x: 512, y: 600),
        startRadius: 0,
        endCenter: CGPoint(x: 512, y: 600),
        endRadius: 440,
        options: []
    )
    // A lit top edge.
    context.addPath(plate)
    context.setLineWidth(8)
    context.replacePathWithStrokedPath()
    context.clip()
    context.drawLinearGradient(
        gradient([color(1, 1, 1, 0.28), color(1, 1, 1, 0)]),
        start: vertical.top,
        end: CGPoint(x: 512, y: 560),
        options: []
    )
    context.restoreGState()

    let slash = (from: CGPoint(x: 306, y: 792), to: CGPoint(x: 718, y: 256))
    func strokeSlash(width: CGFloat) {
        context.setLineWidth(width)
        context.move(to: slash.from)
        context.addLine(to: slash.to)
        context.strokePath()
    }

    // The microphone: capsule, cradle, stem and base, drawn as one layer so the slash can cut through all of it.
    context.saveGState()
    shadow(offset: 8, blur: 18, alpha: 0.4)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.setFillColor(color(1, 1, 1))
    context.setStrokeColor(color(1, 1, 1))
    context.setLineCap(.round)
    context.setLineJoin(.round)

    let capsule = CGRect(x: 412, y: 460, width: 200, height: 320)
    context.addPath(CGPath(roundedRect: capsule, cornerWidth: 100, cornerHeight: 100, transform: nil))
    context.fillPath()

    context.setLineWidth(44)
    context.move(to: CGPoint(x: 347, y: 604))
    context.addLine(to: CGPoint(x: 347, y: 560))
    context.addArc(center: CGPoint(x: 512, y: 560), radius: 165, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
    context.addLine(to: CGPoint(x: 677, y: 604))
    context.move(to: CGPoint(x: 512, y: 395))
    context.addLine(to: CGPoint(x: 512, y: 290))
    context.move(to: CGPoint(x: 430, y: 290))
    context.addLine(to: CGPoint(x: 594, y: 290))
    context.strokePath()

    // Shade what was just drawn, top to bottom, without touching the pixels around it.
    context.setBlendMode(.sourceIn)
    context.drawLinearGradient(
        gradient([color(1, 1, 1), color(0.80, 0.80, 0.84)]),
        start: CGPoint(x: 512, y: 780),
        end: CGPoint(x: 512, y: 268),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    // Clear a channel for the slash, so it reads as cutting the mic rather than lying on it.
    context.setBlendMode(.clear)
    strokeSlash(width: 108)
    context.endTransparencyLayer()
    context.restoreGState()

    context.saveGState()
    shadow(offset: 6, blur: 14, alpha: 0.35)
    context.setLineCap(.round)
    context.setStrokeColor(color(1.0, 0.27, 0.23))
    strokeSlash(width: 48)
    context.restoreGState()
}

func render(pixels: Int) -> CGImage {
    let context = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: sRGB,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(pixels) / canvas
    context.scaleBy(x: scale, y: scale)
    drawIcon(in: context, scale: scale)
    return context.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
        fatalError("Can't write \(url.path)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Can't write \(url.path)") }
}

guard CommandLine.arguments.count == 2 else {
    print("Usage: draw-icon <output.iconset>")
    exit(1)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

// iconutil's naming: each point size at 1x and 2x.
for points in [16, 32, 128, 256, 512] {
    write(render(pixels: points), to: folder.appendingPathComponent("icon_\(points)x\(points).png"))
    write(render(pixels: points * 2), to: folder.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
