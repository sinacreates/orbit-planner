import SwiftUI
import AppKit

/// Tiny pixel pets that drift through space. They wander in depth: far ones are small, faint and sit near the horizon;
/// near ones are bigger, brighter and sweep wider. Click one and it spins and sends a heart.
enum PetSprites {
    static let palette: [Character: NSColor] = [
        "K": NSColor(srgbRed: 27/255, green: 27/255, blue: 47/255, alpha: 1),
        "G": NSColor(srgbRed: 150/255, green: 215/255, blue: 255/255, alpha: 0.32),
        "O": NSColor(srgbRed: 246/255, green: 160/255, blue: 74/255, alpha: 1),
        "E": NSColor(srgbRed: 27/255, green: 27/255, blue: 47/255, alpha: 1),
        "P": NSColor(srgbRed: 255/255, green: 143/255, blue: 163/255, alpha: 1),
        "W": NSColor(srgbRed: 242/255, green: 244/255, blue: 255/255, alpha: 1),
        "B": NSColor(srgbRed: 110/255, green: 193/255, blue: 255/255, alpha: 1),
        "D": NSColor(srgbRed: 122/255, green: 78/255, blue: 48/255, alpha: 1),
        "H": NSColor(srgbRed: 232/255, green: 196/255, blue: 150/255, alpha: 1),
        "R": NSColor(srgbRed: 255/255, green: 110/255, blue: 130/255, alpha: 1),
        "Y": NSColor(srgbRed: 255/255, green: 213/255, blue: 74/255, alpha: 1),
        "N": NSColor(srgbRed: 123/255, green: 224/255, blue: 122/255, alpha: 1),
        "V": NSColor(srgbRed: 155/255, green: 123/255, blue: 255/255, alpha: 1),
        "S": NSColor(srgbRed: 184/255, green: 194/255, blue: 214/255, alpha: 1),
        "C": NSColor(srgbRed: 95/255, green: 227/255, blue: 255/255, alpha: 1),
        "M": NSColor(srgbRed: 47/255, green: 125/255, blue: 78/255, alpha: 1),
        "A": NSColor(srgbRed: 255/255, green: 179/255, blue: 71/255, alpha: 1),
        "U": NSColor(srgbRed: 107/255, green: 68/255, blue: 36/255, alpha: 1),
        "Q": NSColor(srgbRed: 58/255, green: 63/255, blue: 85/255, alpha: 1),
        "X": NSColor(srgbRed: 255/255, green: 90/255, blue: 54/255, alpha: 1),
    ]

    static let cat = [
        "....KKKKKKKK....",
        "..KKGGGGGGGGKK..",
        ".KGKOGGGGGGOKGK.",
        ".KKOOKGGGGKOOKK.",
        "KGKOOOOOOOOOOKGK",
        "KGKOOOOOOOOOOKGK",
        "KGKOEOOOOOOEOKGK",
        "KGKOOOOPPOOOOKGK",
        ".KGKOOOKKOOOKGK.",
        "..KGKKOOOOKKGK..",
        "..KKKKKKKKKKKK..",
        ".KWWWWWWWWWWWWK.",
        "KWKWWWBBWWWWKWWK",
        "KWKWWWBBWWWWKWWK",
        ".KKKWWWWWWWWKKK.",
        "....KWWKKWWK....",
        "....KKK..KKK....",
    ]
    static let dog = [
        "....KKKKKKKK....",
        "..KKGGGGGGGGKK..",
        ".KGGGGGGGGGGGGK.",
        ".KGDDGGGGGGDDGK.",
        "KGDDDHHHHHHDDDGK",
        "KGDDHHHHHHHHDDGK",
        "KGDDHEHHHHEHDDGK",
        "KGGDHHHKKHHHDGGK",
        ".KGGHHHKKHHHGGK.",
        "..KGKKHRRHKKGK..",
        "..KKKKKKKKKKKK..",
        ".KWWWWWWWWWWWWK.",
        "KWKWWWBBWWWWKWWK",
        "KWKWWWBBWWWWKWWK",
        ".KKKWWWWWWWWKKK.",
        "....KWWKKWWK....",
        "....KKK..KKK....",
    ]

    static func image(_ rows: [String], scale: Int = 6) -> NSImage {
        let w = 16, h = rows.count
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * scale, pixelsHigh: h * scale, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.shouldAntialias = false
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() {
                guard let col = palette[ch] else { continue }
                col.setFill()
                NSRect(x: x * scale, y: (h - 1 - y) * scale, width: scale, height: scale).fill(using: .sourceOver)
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: NSSize(width: w * scale, height: h * scale))
        img.addRepresentation(rep)
        return img
    }
    static let catImage = image(cat)
    static let dogImage = image(dog)
}

/// Where one pet lives in the sky and how it wanders. `zs`/`zp` drive its depth cycle, `ax`/`ay` its roaming area.
struct PetSpec {
    var img: NSImage
    var name: String
    var fx, fy, px, py: Double
    var ax, ay: Double
    var zs, zp: Double
}

struct PetLayer: View {
    let t: Double
    let size: CGSize
    @State private var bumped: [Int: Double] = [:]

    /// One pose per pet for this frame. z: 0 = far in the back, 1 = right up front.
    private struct Pose { var index: Int; var z: Double; var x: CGFloat; var y: CGFloat; var dir: CGFloat }

    private func pose(_ i: Int, _ p: PetSpec) -> Pose {
        let z = 0.5 + 0.5 * sin(t * p.zs + p.zp)
        // Closer pets sweep a wider stretch of the sky; far ones drift in a narrow band.
        let sweep = 0.45 + 0.55 * z
        let x = 0.5 + p.ax * sweep * sin(t * p.fx + p.px)
        // Depth on screen: far pets sit near the horizon (higher up), near pets sink lower.
        let ground = 0.5 + p.ay * sin(t * p.fy + p.py)
        let y = 0.22 + (ground - 0.22) * (0.35 + 0.65 * z)
        let dir: CGFloat = cos(t * p.fx + p.px) >= 0 ? 1 : -1
        return Pose(index: i, z: z, x: CGFloat(x), y: CGFloat(y), dir: dir)
    }

    var body: some View {
        let specs = SpaceStyle.main.pets
        let poses = specs.enumerated().map { pose($0.offset, $0.element) }.sorted { $0.z < $1.z }   // far first, near last
        ZStack {
            ForEach(poses, id: \.index) { po in
                petView(po, specs[po.index])
            }
        }
    }

    @ViewBuilder
    private func petView(_ po: Pose, _ p: PetSpec) -> some View {
        let s = 0.42 + 0.58 * po.z
        let age = t - (bumped[po.index] ?? -100)
        let spin = age < 0.9 ? 360 * (1 - pow(1 - age / 0.9, 3)) : 0
        let bob = sin(t * 0.8 + Double(po.index)) * 8 * s
        ZStack {
            Image(nsImage: p.img).interpolation(.none).resizable()
                .frame(width: 68 * s, height: 72 * s)
                .scaleEffect(x: po.dir, y: 1)
                .rotationEffect(.degrees(sin(t * 0.5 + Double(po.index) * 2) * 9 + spin))
                .opacity(0.3 + 0.62 * po.z)
            if age < 1.5 {
                Text(age < 0.6 ? "♥" : p.name.uppercased())
                    .font(MONO(age < 0.6 ? 18 : 10, .bold))
                    .foregroundStyle(Color(hex: "#FF8FA3"))
                    .offset(y: -52 * s - CGFloat(age) * 26)
                    .opacity(1 - age / 1.5)
            }
        }
        .frame(width: 90, height: 100)
        .contentShape(Rectangle())
        .onTapGesture { bumped[po.index] = t }
        .position(x: po.x * size.width, y: po.y * size.height + CGFloat(bob))
        .transition(.opacity)
    }
}
