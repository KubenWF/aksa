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
    let background: [UInt32]
    let letter: [UInt32]
    let coin: [UInt32]
}

let looks = [
    Look(name: "light", background: [0x17805F, 0x06362F], letter: [0xFFFDF5, 0xE3EFE2], coin: [0xFFDD85, 0xEFA63A]),
    Look(name: "dark", background: [0x14221F, 0x070C0B], letter: [0x62DDB0, 0x239370], coin: [0xFFD777, 0xE39A30]),
    Look(name: "tinted", background: [0x1C1C1C, 0x000000], letter: [0xFFFFFF, 0xC4C4C4], coin: [0xA8A8A8, 0x7C7C7C]),
]

func draw(_ look: Look) -> CGImage {
    // Opaque: the App Store and the home screen want no alpha in the light icon.
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!

    func fill(_ hexes: [UInt32], from top: CGPoint, to bottom: CGPoint) {
        let gradient = CGGradient(colorsSpace: space, colors: hexes.map(color) as CFArray, locations: nil)!
        context.drawLinearGradient(
            gradient, start: top, end: bottom, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    fill(look.background, from: CGPoint(x: 200, y: 1024), to: CGPoint(x: 824, y: 0))

    let letter = CGMutablePath()
    letter.move(to: CGPoint(x: 262, y: 268))
    letter.addLine(to: CGPoint(x: 512, y: 776))
    letter.addLine(to: CGPoint(x: 762, y: 268))
    context.saveGState()
    context.addPath(letter.copy(strokingWithWidth: 118, lineCap: .round, lineJoin: .round, miterLimit: 1))
    context.clip()
    fill(look.letter, from: CGPoint(x: 512, y: 830), to: CGPoint(x: 512, y: 210))
    context.restoreGState()

    context.saveGState()
    context.addEllipse(in: CGRect(x: 512 - 92, y: 316 - 92, width: 184, height: 184))
    context.clip()
    fill(look.coin, from: CGPoint(x: 450, y: 410), to: CGPoint(x: 574, y: 222))
    context.restoreGState()

    return context.makeImage()!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for look in looks {
    let file = folder.appendingPathComponent("icon-\(look.name).png")
    let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, draw(look), nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(file.path)") }
}
