import AppKit

// Renders TipChecker's app icon: a white tick inside a gold ring, where the
// tick's long arm rises into an arched neck and horse's head.
// Coordinates are authored top-left origin on a 1024 canvas.

let size = 1024
// No alpha channel: Apple asks for app icons without transparency.
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                           bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)

// Background: racing-green gradient (iOS applies the corner mask itself).
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [CGColor(red: 0.07, green: 0.36, blue: 0.22, alpha: 1),
                             CGColor(red: 0.02, green: 0.18, blue: 0.11, alpha: 1)] as CFArray,
                    locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 1024), options: [])

// Gold ring.
let gold = CGColor(red: 0.95, green: 0.77, blue: 0.30, alpha: 1)
ctx.setStrokeColor(gold)
ctx.setLineWidth(40)
ctx.strokeEllipse(in: CGRect(x: 512 - 400, y: 512 - 400, width: 800, height: 800))

let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)

// Tick: short arm down to the vertex, long arm up toward the neck.
let tick = CGMutablePath()
tick.move(to: CGPoint(x: 270, y: 560))
tick.addLine(to: CGPoint(x: 435, y: 725))
tick.addLine(to: CGPoint(x: 612, y: 390))
ctx.addPath(tick)
ctx.setStrokeColor(white)
ctx.setLineWidth(100)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.strokePath()

// Horse head + arched neck, overlapping the top of the long arm.
let head = CGMutablePath()
head.move(to: CGPoint(x: 548, y: 420))                                   // back of neck, on the arm's upper edge
head.addCurve(to: CGPoint(x: 612, y: 238),                               // crest arches up to the poll
              control1: CGPoint(x: 528, y: 340), control2: CGPoint(x: 560, y: 268))
head.addLine(to: CGPoint(x: 618, y: 160))                                // ear tip
head.addLine(to: CGPoint(x: 668, y: 222))                                // front of ear
head.addCurve(to: CGPoint(x: 800, y: 330),                               // forehead down the face to the nose
              control1: CGPoint(x: 720, y: 236), control2: CGPoint(x: 770, y: 280))
head.addCurve(to: CGPoint(x: 772, y: 392),                               // rounded muzzle
              control1: CGPoint(x: 828, y: 360), control2: CGPoint(x: 806, y: 394))
head.addCurve(to: CGPoint(x: 690, y: 372),                               // chin back to the jowl
              control1: CGPoint(x: 740, y: 390), control2: CGPoint(x: 712, y: 384))
head.addCurve(to: CGPoint(x: 600, y: 519),                               // throat flows into the arm's front edge
              control1: CGPoint(x: 655, y: 392), control2: CGPoint(x: 628, y: 466))
head.closeSubpath()
ctx.addPath(head)
ctx.setFillColor(white)
ctx.fillPath()

// Mane: a few gold flicks along the crest.
ctx.setStrokeColor(gold)
ctx.setLineWidth(16)
for (from, to) in [(CGPoint(x: 575, y: 296), CGPoint(x: 522, y: 318)),
                   (CGPoint(x: 562, y: 346), CGPoint(x: 508, y: 364)),
                   (CGPoint(x: 556, y: 396), CGPoint(x: 502, y: 410))] {
    ctx.move(to: from)
    ctx.addLine(to: to)
}
ctx.strokePath()

// Eye.
ctx.setFillColor(CGColor(red: 0.04, green: 0.24, blue: 0.15, alpha: 1))
ctx.fillEllipse(in: CGRect(x: 666, y: 262, width: 28, height: 28))

NSGraphicsContext.current = nil
let out = CommandLine.arguments[1]
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
