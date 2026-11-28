import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
let dark = NSColor(srgbRed: 0.075, green: 0.082, blue: 0.085, alpha: 1)
let lime = NSColor(srgbRed: 0.83, green: 0.94, blue: 0.61, alpha: 1)
let depth = NSColor(srgbRed: 0.34, green: 0.44, blue: 0.20, alpha: 1)

// ICNS stores each icon size as a tagged PNG chunk.
let entries = [
    (16, "icp4"), (32, "icp5"), (64, "icp6"), (128, "ic07"), (256, "ic08"),
    (512, "ic09"), (1024, "ic10"), (32, "ic11"), (64, "ic12"), (256, "ic13"), (512, "ic14"),
]

func chunk(_ tag: String, _ data: Data) -> Data {
    var result = Data(tag.utf8)
    var length = UInt32(data.count + 8).bigEndian
    withUnsafeBytes(of: &length) { result.append(contentsOf: $0) }
    result.append(data)
    return result
}

func drawIcon(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(pixels) / 512, y: CGFloat(pixels) / 512)

    func shape(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: CGRect(x: x, y: y, width: width, height: height), xRadius: radius, yRadius: radius)
    }

    dark.setFill()
    shape(36, 36, 440, 440, 104).fill()
    NSColor.white.withAlphaComponent(0.14).setStroke()
    let border = shape(39, 39, 434, 434, 101)
    border.lineWidth = 6
    border.stroke()

    depth.setFill()
    shape(106, 121, 300, 245, 61).fill()
    lime.setFill()
    shape(115, 149, 282, 230, 56).fill()

    let ring = shape(170, 190, 172, 148, 40)
    ring.lineWidth = 11
    dark.setStroke()
    ring.stroke()
    dark.setFill()
    for (index, height) in [34.0, 67, 48].enumerated() {
        shape(225 + 25 * CGFloat(index), 264 - height / 2, 12, height, 6).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

var iconsBySize: [Int: Data] = [:]
var representation = Data()
for (size, tag) in entries {
    let png = iconsBySize[size] ?? drawIcon(pixels: size)
    iconsBySize[size] = png
    representation.append(chunk(tag, png))
}
try chunk("icns", representation).write(to: destination)
