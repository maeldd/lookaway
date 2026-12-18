// Dessine l'icône de Lookaway en PNG 1024×1024.
// Usage : swift scripts/make-icon.swift <sortie.png>
// Un œil sur fond dégradé, dont la moitié droite passe sous un verre dépoli flouté.
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let S = CGFloat(size)
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func makeContext() -> CGContext {
    CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func linear(_ ctx: CGContext, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

// Grille d'icône macOS : corps de 824 px centré, coins ~185 px.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let squircle = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

// 1. Fond : ombre portée + dégradé indigo.
let bg = makeContext()
bg.saveGState()
bg.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
bg.addPath(squircle); bg.setFillColor(color(0x2B2580)); bg.fillPath()
bg.restoreGState()
bg.saveGState()
bg.addPath(squircle); bg.clip()
linear(bg, [color(0x6C7BFF), color(0x3A2DB8), color(0x1D1660)], from: CGPoint(x: 300, y: 924), to: CGPoint(x: 724, y: 100))
bg.restoreGState()

// 2. L'œil, sur un calque transparent.
let eye = makeContext()
let c = CGPoint(x: S / 2, y: S / 2)
let almond = CGMutablePath()
almond.move(to: CGPoint(x: 236, y: c.y))
almond.addCurve(to: CGPoint(x: 788, y: c.y), control1: CGPoint(x: 360, y: 760), control2: CGPoint(x: 664, y: 760))
almond.addCurve(to: CGPoint(x: 236, y: c.y), control1: CGPoint(x: 664, y: 264), control2: CGPoint(x: 360, y: 264))
almond.closeSubpath()

eye.saveGState()
eye.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: color(0x0B0830, 0.45))
eye.addPath(almond); eye.setFillColor(color(0xFFFFFF)); eye.fillPath()
eye.restoreGState()
eye.saveGState()
eye.addPath(almond); eye.clip()
linear(eye, [color(0xFFFFFF), color(0xDCE3FF)], from: CGPoint(x: c.x, y: 700), to: CGPoint(x: c.x, y: 330))
// Iris
let irisR: CGFloat = 132
eye.addEllipse(in: CGRect(x: c.x - irisR, y: c.y - irisR, width: irisR * 2, height: irisR * 2))
eye.clip()
linear(eye, [color(0x3FE0F7), color(0x2F6BFF), color(0x2A2BC9)], from: CGPoint(x: c.x, y: c.y + irisR), to: CGPoint(x: c.x, y: c.y - irisR))
eye.restoreGState()
// Pupille et reflet
let pupilR: CGFloat = 56
eye.setFillColor(color(0x0C0F3A))
eye.fillEllipse(in: CGRect(x: c.x - pupilR, y: c.y - pupilR, width: pupilR * 2, height: pupilR * 2))
eye.setFillColor(color(0xFFFFFF, 0.95))
eye.fillEllipse(in: CGRect(x: c.x - 70, y: c.y + 22, width: 46, height: 46))

// 3. Flou progressif vers la droite (CoreImage), comme l'écran qui se voile.
let ci = CIContext(options: [.workingColorSpace: space])
let sharp = CIImage(cgImage: eye.makeImage()!)
let blur = CIFilter.gaussianBlur()
blur.inputImage = sharp.clampedToExtent()
blur.radius = 34
let blurred = blur.outputImage!.cropped(to: sharp.extent)
let ramp = CIFilter.linearGradient()
ramp.point0 = CGPoint(x: 440, y: 380)
ramp.point1 = CGPoint(x: 640, y: 560)
ramp.color0 = CIColor(red: 0, green: 0, blue: 0)
ramp.color1 = CIColor(red: 1, green: 1, blue: 1)
let mask = ramp.outputImage!.cropped(to: sharp.extent)
let mix = CIFilter.blendWithMask()
mix.inputImage = blurred
mix.backgroundImage = sharp
mix.maskImage = mask
let eyeImage = ci.createCGImage(mix.outputImage!, from: sharp.extent)!

// 4. Composition : fond, œil, puis verre dépoli sur la droite.
let out = makeContext()
out.draw(bg.makeImage()!, in: CGRect(x: 0, y: 0, width: S, height: S))
out.saveGState()
out.addPath(squircle); out.clip()
out.draw(eyeImage, in: CGRect(x: 0, y: 0, width: S, height: S))

let glassMask = makeContext()
linear(glassMask, [color(0x000000, 0), color(0x000000, 1)], from: CGPoint(x: 440, y: 380), to: CGPoint(x: 640, y: 560))
out.clip(to: CGRect(x: 0, y: 0, width: S, height: S), mask: glassMask.makeImage()!)
linear(out, [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0.10)], from: CGPoint(x: 600, y: 924), to: CGPoint(x: 924, y: 100))
out.restoreGState()

// Liseré lumineux sur le contour de l'icône.
out.saveGState()
out.addPath(squircle); out.setStrokeColor(color(0xFFFFFF, 0.18)); out.setLineWidth(3); out.strokePath()
out.restoreGState()

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, out.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print("OK : \(url.path)")
