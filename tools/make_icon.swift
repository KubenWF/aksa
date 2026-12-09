// Draws the app icon, a single A in the app's headline type, in the three looks iOS asks for:
//
//     swift tools/make_icon.swift Aksa/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import CoreText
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
    let letter: UInt32
}

// The colours of Aksa/Views/Theme.swift.
let looks = [
    Look(name: "light", background: 0xF386A1, letter: 0x1E1E1E),
    Look(name: "dark", background: 0x1E1E1E, letter: 0xF386A1),
    Look(name: "tinted", background: 0x000000, letter: 0xFFFFFF),
]

/// The A's height, as a share of the icon: large, with room around it for the rounded corners.
let capShare: CGFloat = 0.46

/// The outline of the A in Helvetica Neue Medium, the app's headline type, which comes with macOS.
func letterPath() -> CGPath {
    let probe = CTFontCreateWithName("HelveticaNeue-Medium" as CFString, 100, nil)
    let size = 100 * capShare * CGFloat(side) / CTFontGetCapHeight(probe)
    let font = CTFontCreateWithName("HelveticaNeue-Medium" as CFString, size, nil)
    var character: UniChar = 0x41
    var glyph: CGGlyph = 0
    guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1),
          let path = CTFontCreatePathForGlyph(font, glyph, nil)
    else { fatalError("Helvetica Neue has no A here") }
    return path
}

func draw(_ look: Look, letter: CGPath) -> CGImage {
    // Opaque: the home screen wants no alpha in the light icon.
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    context.setFillColor(color(look.background))
    context.fill(CGRect(x: 0, y: 0, width: side, height: side))

    // Centred by the outline itself, not by the font's spacing around it.
    let bounds = letter.boundingBoxOfPath
    context.translateBy(x: (CGFloat(side) - bounds.width) / 2 - bounds.minX, y: (CGFloat(side) - bounds.height) / 2 - bounds.minY)
    context.addPath(letter)
    context.setFillColor(color(look.letter))
    context.fillPath()
    return context.makeImage()!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let letter = letterPath()
for look in looks {
    let file = folder.appendingPathComponent("icon-\(look.name).png")
    let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, draw(look, letter: letter), nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(file.path)") }
}
