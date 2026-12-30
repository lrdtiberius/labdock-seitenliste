import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha
    )
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func fill(_ context: CGContext, _ path: CGPath, _ color: CGColor) {
    context.addPath(path)
    context.setFillColor(color)
    context.fillPath()
}

func stroke(_ context: CGContext, _ path: CGPath, _ color: CGColor, width: CGFloat) {
    context.addPath(path)
    context.setStrokeColor(color)
    context.setLineWidth(width)
    context.strokePath()
}

func gradient(_ context: CGContext, _ path: CGPath, _ start: CGPoint, _ end: CGPoint, _ colors: [CGColor]) {
    context.saveGState()
    context.addPath(path)
    context.clip()
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil)!
    context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    context.restoreGState()
}

func drawIcon(pixels: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)

    let frame = CGRect(x: 102, y: 112, width: 820, height: 820)
    let body = rounded(frame, 185)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -30), blur: 45, color: color(0x040B1B, alpha: 0.44))
    fill(context, body, color(0x101B2D))
    context.restoreGState()

    gradient(context, body, CGPoint(x: 254, y: 937), CGPoint(x: 752, y: 148),
             [color(0x314866), color(0x182940), color(0x0B1526)])
    context.saveGState()
    context.addPath(body)
    context.clip()
    let glow = CGGradient(
        colorsSpace: colorSpace, colors: [color(0x28B8A6, alpha: 0.29), color(0x28B8A6, alpha: 0)] as CFArray,
        locations: [0, 1]
    )!
    context.drawRadialGradient(glow, startCenter: CGPoint(x: 215, y: 182), startRadius: 10,
                               endCenter: CGPoint(x: 215, y: 182), endRadius: 530, options: [.drawsBeforeStartLocation])
    context.restoreGState()
    stroke(context, rounded(frame.insetBy(dx: 2, dy: 2), 183), color(0xC4DEF3, alpha: 0.24), width: 4)

    let rail = rounded(CGRect(x: 239, y: 244, width: 193, height: 556), 66)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -15), blur: 25, color: color(0x060E21, alpha: 0.72))
    fill(context, rail, color(0x0D1D30))
    context.restoreGState()
    gradient(context, rail, CGPoint(x: 246, y: 799), CGPoint(x: 432, y: 246),
             [color(0x1B354C), color(0x132A3D), color(0x0E202D)])
    stroke(context, rail, color(0x9DE1DE, alpha: 0.28), width: 5)

    let tiles: [(CGFloat, UInt32, UInt32)] = [
        (637, 0xD6FFEA, 0x77E0CD),
        (471, 0x74E8DA, 0x3BBDC8),
        (305, 0x5CABC7, 0x327292)
    ]
    for (y, light, dark) in tiles {
        let tile = rounded(CGRect(x: 289, y: y, width: 93, height: 93), 26)
        gradient(context, tile, CGPoint(x: 291, y: y + 93), CGPoint(x: 381, y: y),
                 [color(light), color(dark)])
        stroke(context, tile, color(0xD8FFF5, alpha: 0.25), width: 3)
    }

    let window = rounded(CGRect(x: 476, y: 319, width: 309, height: 405), 56)
    fill(context, window, color(0x9CC8EC, alpha: 0.057))
    gradient(context, window.copy(strokingWithWidth: 10, lineCap: .round, lineJoin: .round, miterLimit: 1),
             CGPoint(x: 505, y: 714), CGPoint(x: 770, y: 333),
             [color(0xA9E5E8, alpha: 0.61), color(0x84BCC8, alpha: 0.22)])
    fill(context, rounded(CGRect(x: 522, y: 637, width: 142, height: 18), 9), color(0xB6D7EC, alpha: 0.39))

    let arrow = CGMutablePath()
    arrow.move(to: CGPoint(x: 549, y: 498))
    arrow.addLine(to: CGPoint(x: 700, y: 498))
    arrow.move(to: CGPoint(x: 641, y: 556))
    arrow.addLine(to: CGPoint(x: 700, y: 498))
    arrow.addLine(to: CGPoint(x: 641, y: 440))
    let outline = arrow.copy(strokingWithWidth: 21, lineCap: .round, lineJoin: .round, miterLimit: 1)
    gradient(context, outline, CGPoint(x: 540, y: 529), CGPoint(x: 708, y: 480),
             [color(0x5DB4C5), color(0xAFFFE0)])
    return context.makeImage()!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
var entries: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for density in [1, 2] {
        let size = "\(points)x\(points)"
        let filename = "icon-\(size)@\(density)x.png"
        let image = drawIcon(pixels: points * density)
        let destination = CGImageDestinationCreateWithURL(
            output.appendingPathComponent(filename) as CFURL, UTType.png.identifier as CFString, 1, nil
        )!
        CGImageDestinationAddImage(destination, image, nil)
        precondition(CGImageDestinationFinalize(destination))
        entries.append(["size": size, "idiom": "mac", "scale": "\(density)x", "filename": filename])
    }
}
let catalog: [String: Any] = ["images": entries, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys])
try json.write(to: output.appendingPathComponent("Contents.json"))
