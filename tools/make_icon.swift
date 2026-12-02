// Draws the app icon, an A with a coin between its legs, in the three looks iOS 18 asks for:
//
//     swift tools/make_icon.swift Aksa/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32) -> CGColor {
    let part = { (shift: UInt32) in CGFloat((hex >> shift) & 0xFF) / 255 }
    return CGColor(colorSpace: space, components: [part(16), part(8), part(0), 1])!
}

struct Look {
    let name: String
    let background: UInt32
    let marks: UInt32
}

// The colours of Aksa/Views/Theme.swift.
let looks = [
    Look(name: "light", background: 0xF386A1, marks: 0x1E1E1E),
    Look(name: "dark", background: 0x1E1E1E, marks: 0xF386A1),
    Look(name: "tinted", background: 0x000000, marks: 0xFFFFFF),
]

/// How full each pixel of a 4 by 4 block must be before it is drawn (a Bayer matrix).
let thresholds: [[CGFloat]] = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

/// A ball in square pixels, dense below and thinning towards the light above.
func coin(center: CGPoint, radius: CGFloat, pixel: CGFloat) -> [CGRect] {
    let count = Int(radius / pixel) + 1
    var squares: [CGRect] = []
    for row in -count..<count {
        for column in -count..<count {
            let x = (CGFloat(column) + 0.5) * pixel
            let y = (CGFloat(row) + 0.5) * pixel
            guard hypot(x, y) <= radius else { continue }
            let shade = 0.9 - 0.95 * y / radius
            guard shade > (thresholds[row & 3][column & 3] + 0.5) / 16 else { continue }
            squares.append(CGRect(
                x: center.x + CGFloat(column) * pixel, y: center.y + CGFloat(row) * pixel, width: pixel, height: pixel
            ))
        }
    }
    return squares
}

func draw(_ look: Look) -> CGImage {
    // Opaque: the home screen wants no alpha in the light icon.
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    context.setFillColor(color(look.background))
    context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    context.setFillColor(color(look.marks))
    context.setStrokeColor(color(look.marks))

    context.addLines(between: [
        CGPoint(x: 196, y: 244), CGPoint(x: 434, y: 800), CGPoint(x: 590, y: 800), CGPoint(x: 828, y: 244),
        CGPoint(x: 692, y: 244), CGPoint(x: 512, y: 664), CGPoint(x: 332, y: 244),
    ])
    context.closePath()
    context.fillPath()

    context.fill(coin(center: CGPoint(x: 512, y: 326), radius: 82, pixel: 10))

    let inset: CGFloat = 112
    let length: CGFloat = 64
    let far = CGFloat(side) - inset
    for (x, inward) in [(inset, length), (far, -length)] {
        for (y, down) in [(inset, length), (far, -length)] {
            context.addLines(between: [
                CGPoint(x: x + inward, y: y), CGPoint(x: x, y: y), CGPoint(x: x, y: y + down),
            ])
        }
    }
    context.setLineWidth(14)
    context.strokePath()

    return context.makeImage()!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for look in looks {
    let file = folder.appendingPathComponent("icon-\(look.name).png")
    let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, draw(look), nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(file.path)") }
}
