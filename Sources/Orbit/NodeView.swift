import SwiftUI

// MARK: - Shapes
func roundedPolygon(_ pts: [CGPoint], radius: CGFloat) -> Path {
    var p = Path()
    let n = pts.count
    guard n > 2 else { return p }
    func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    p.move(to: mid(pts[n - 1], pts[0]))
    for i in 0..<n {
        p.addArc(tangent1End: pts[i], tangent2End: mid(pts[i], pts[(i + 1) % n]), radius: radius)
    }
    p.closeSubpath()
    return p
}

func regularPoints(_ n: Int, _ rect: CGRect, rotation: Double = -.pi / 2, scale: CGFloat = 1) -> [CGPoint] {
    let c = CGPoint(x: rect.midX, y: rect.midY)
    let r = min(rect.width, rect.height) / 2 * scale
    return (0..<n).map { i in
        let a = rotation + Double(i) / Double(n) * 2 * .pi
        return CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
    }
}

func planetPath(_ shape: NodeShape, in rect: CGRect) -> Path {
    let w = rect.width, h = rect.height
    switch shape {
    case .circle: return Path(ellipseIn: rect)
    case .squircle: return Path(roundedRect: rect.insetBy(dx: w * 0.02, dy: h * 0.02), cornerRadius: w * 0.34, style: .continuous)
    case .hexagon: return roundedPolygon(regularPoints(6, rect, scale: 1.02), radius: w * 0.09)
    case .octagon: return roundedPolygon(regularPoints(8, rect, rotation: -.pi / 2 + .pi / 8, scale: 1.02), radius: w * 0.07)
    case .pentagon: return roundedPolygon(regularPoints(5, rect, scale: 1.04), radius: w * 0.10)
    case .diamond: return roundedPolygon(regularPoints(4, rect, scale: 1.12), radius: w * 0.12)
    case .triangle:
        let r = CGRect(x: rect.minX, y: rect.minY + h * 0.08, width: w, height: h * 0.9)
        return roundedPolygon(regularPoints(3, r, scale: 1.15), radius: w * 0.13)
    case .star:
        let c = CGPoint(x: rect.midX, y: rect.midY + h * 0.03)
        let R = w / 2 * 1.08, r = R * 0.52
        let pts = (0..<10).map { i -> CGPoint in
            let a = -Double.pi / 2 + Double(i) * .pi / 5
            let rad = i % 2 == 0 ? R : r
            return CGPoint(x: c.x + rad * CGFloat(cos(a)), y: c.y + rad * CGFloat(sin(a)))
        }
        return roundedPolygon(pts, radius: w * 0.05)
    case .heart:
        var p = Path()
        let x0 = rect.minX, y0 = rect.minY + h * 0.04
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x0 + w * x, y: y0 + h * 0.92 * y) }
        p.move(to: pt(0.5, 1.0))
        p.addCurve(to: pt(0.02, 0.36), control1: pt(0.3, 0.86), control2: pt(0.02, 0.64))
        p.addCurve(to: pt(0.5, 0.2), control1: pt(0.02, 0.04), control2: pt(0.42, 0.0))
        p.addCurve(to: pt(0.98, 0.36), control1: pt(0.58, 0.0), control2: pt(0.98, 0.04))
        p.addCurve(to: pt(0.5, 1.0), control1: pt(0.98, 0.64), control2: pt(0.7, 0.86))
        p.closeSubpath()
        return p
    case .shield:
        var p = Path()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + w * x, y: rect.minY + h * y) }
        p.move(to: pt(0.5, 0.02))
        p.addLine(to: pt(0.94, 0.17)); p.addLine(to: pt(0.94, 0.5))
        p.addCurve(to: pt(0.5, 0.98), control1: pt(0.94, 0.78), control2: pt(0.72, 0.92))
        p.addCurve(to: pt(0.06, 0.5), control1: pt(0.28, 0.92), control2: pt(0.06, 0.78))
        p.addLine(to: pt(0.06, 0.17))
        p.closeSubpath()
        return p
    }
}

struct PlanetShape: Shape {
    var shape: NodeShape
    func path(in rect: CGRect) -> Path { planetPath(shape, in: rect) }
}

// MARK: - Brand glyphs (vector, drawn here)
struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath(); return p
    }
}
struct TikTokNote: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        p.move(to: pt(0.60, 0.70)); p.addLine(to: pt(0.60, 0.08))
        p.move(to: pt(0.60, 0.10)); p.addCurve(to: pt(0.88, 0.34), control1: pt(0.62, 0.26), control2: pt(0.74, 0.34))
        p.addEllipse(in: CGRect(x: r.minX + r.width * 0.24, y: r.minY + r.height * 0.52, width: r.width * 0.36, height: r.width * 0.36))
        return p
    }
}
struct XMark: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
        p.move(to: pt(0.04, 0.02)); p.addLine(to: pt(0.30, 0.02)); p.addLine(to: pt(0.96, 0.98)); p.addLine(to: pt(0.70, 0.98)); p.closeSubpath()
        return p
    }
}
struct Line: Shape {
    var a: CGPoint, b: CGPoint
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * a.x, y: r.minY + r.height * a.y))
        p.addLine(to: CGPoint(x: r.minX + r.width * b.x, y: r.minY + r.height * b.y)); return p
    }
}
struct Smile: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addArc(center: CGPoint(x: r.midX, y: r.midY - r.height * 0.02), radius: r.width * 0.30, startAngle: .degrees(25), endAngle: .degrees(155), clockwise: false)
        return p
    }
}

struct GlyphView: View {
    let glyph: String
    let name: String
    let size: CGFloat
    /// A dropped picture for the category. Wins over everything else.
    var logo: NSImage? = nil
    var body: some View {
        let s = size
        Group {
            if let logo {
                Image(nsImage: logo).resizable().interpolation(.high).scaledToFit()
                    .frame(width: s * 0.98, height: s * 0.98)
                    .clipShape(RoundedRectangle(cornerRadius: s * 0.2, style: .continuous))
            } else if glyph.isEmpty, let kind = IconGenerator.kind(for: name) {
                // custom categories: an icon generated from the name
                switch kind {
                case .pixel(let img):
                    Image(nsImage: img).interpolation(.none).resizable().scaledToFit()
                        .frame(width: s * 1.05, height: s * 1.05)
                case .symbol(let sym):
                    Image(systemName: sym).font(.system(size: s * 0.82, weight: .semibold)).foregroundStyle(.white)
                }
            } else {
            switch glyph {
            case "youtube":
                ZStack {
                    RoundedRectangle(cornerRadius: s * 0.22, style: .continuous).fill(.white).frame(width: s * 1.0, height: s * 0.72)
                    Triangle().fill(Color(hex: "#FF0000")).frame(width: s * 0.27, height: s * 0.32).offset(x: s * 0.03)
                }
            case "instagram":
                ZStack {
                    RoundedRectangle(cornerRadius: s * 0.3, style: .continuous).stroke(.white, lineWidth: s * 0.09).frame(width: s * 0.9, height: s * 0.9)
                    Circle().stroke(.white, lineWidth: s * 0.09).frame(width: s * 0.42, height: s * 0.42)
                    Circle().fill(.white).frame(width: s * 0.1, height: s * 0.1).offset(x: s * 0.255, y: -s * 0.255)
                }
            case "tiktok":
                ZStack {
                    TikTokNote().stroke(Color(hex: "#25F4EE"), style: StrokeStyle(lineWidth: s * 0.12, lineCap: .round, lineJoin: .round)).offset(x: -s * 0.035, y: -s * 0.02)
                    TikTokNote().stroke(Color(hex: "#FE2C55"), style: StrokeStyle(lineWidth: s * 0.12, lineCap: .round, lineJoin: .round)).offset(x: s * 0.035, y: s * 0.02)
                    TikTokNote().stroke(.white, style: StrokeStyle(lineWidth: s * 0.12, lineCap: .round, lineJoin: .round))
                }.frame(width: s, height: s)
            case "x":
                ZStack {
                    XMark().fill(.white)
                    Line(a: CGPoint(x: 0.94, y: 0.02), b: CGPoint(x: 0.06, y: 0.98)).stroke(.white, style: StrokeStyle(lineWidth: s * 0.085, lineCap: .butt))
                }.frame(width: s * 0.78, height: s * 0.78)
            case "client":
                ZStack {
                    Circle().stroke(.white, lineWidth: s * 0.085).frame(width: s * 0.92, height: s * 0.92)
                    Circle().fill(.white).frame(width: s * 0.11, height: s * 0.11).offset(x: -s * 0.17, y: -s * 0.1)
                    Circle().fill(.white).frame(width: s * 0.11, height: s * 0.11).offset(x: s * 0.17, y: -s * 0.1)
                    Smile().stroke(.white, style: StrokeStyle(lineWidth: s * 0.085, lineCap: .round)).frame(width: s * 0.92, height: s * 0.92)
                }
            case "personal":
                Image(systemName: "sparkle").font(.system(size: s * 0.95, weight: .semibold)).foregroundStyle(.white)
            case "other":
                HStack(spacing: s * 0.13) { ForEach(0..<3, id: \.self) { _ in Circle().fill(.white).frame(width: s * 0.2, height: s * 0.2) } }
            default:
                Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
                    .font(AG(s * 1.0, .bold)).foregroundStyle(.white)
            }
            }
        }
        .frame(width: s, height: s)
    }
}

// MARK: - Planet body
struct CoreShape: View {
    let cat: Category
    let size: CGFloat

    var body: some View {
        let c = cat.color
        let path = PlanetShape(shape: cat.shape)
        ZStack {
            switch cat.glyph {
            case "instagram":
                path.fill(RadialGradient(colors: [Color(hex: "#FEDA75"), Color(hex: "#FA7E1E"), Color(hex: "#D62976"), Color(hex: "#962FBF"), Color(hex: "#4F5BD5")],
                                         center: UnitPoint(x: 0.25, y: 1.0), startRadius: 0, endRadius: size * 1.25))
            case "tiktok":
                path.fill(LinearGradient(colors: [Color(hex: "#202024"), Color(hex: "#030304")], startPoint: .top, endPoint: .bottom))
                path.stroke(Color(hex: "#25F4EE"), lineWidth: 2).offset(x: -2.5, y: -2)
                path.stroke(Color(hex: "#FE2C55"), lineWidth: 2).offset(x: 2.5, y: 2)
            case "x":
                path.fill(LinearGradient(colors: [Color(hex: "#2B2B30"), Color(hex: "#000000")], startPoint: .top, endPoint: .bottom))
                path.stroke(Color.white.opacity(0.7), lineWidth: 1.4)
            default:
                path.fill(RadialGradient(colors: [c.mix(.white, 0.45), c, c.mix(.black, 0.55)],
                                         center: UnitPoint(x: 0.32, y: 0.28), startRadius: 2, endRadius: size * 0.85))
            }
            path.fill(LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .topLeading, endPoint: UnitPoint(x: 0.7, y: 0.6)))
            path.stroke(.white.opacity(0.25), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .background(
            Circle().fill(RadialGradient(colors: [glow.opacity(0.40), glow.opacity(0.10), .clear], center: .center, startRadius: size * 0.25, endRadius: size * 1.05))
                .frame(width: size * 2.2, height: size * 2.2)
        )
    }
    private var glow: Color { cat.glyph == "x" ? Color.white.opacity(0.55) : cat.glyph == "tiktok" ? Color(hex: "#25F4EE") : cat.color }
}

// MARK: - Pulses: each shape has its own rhythm, and they only play while you are working on the project.
struct PulseFX: View {
    let shape: NodeShape
    let color: Color
    let t: Double
    let seed: Double
    let r: CGFloat

    var body: some View {
        Canvas(rendersAsynchronously: true) { ctx, sz in
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            func ripple(_ ph: Double, spin: Double = 0, dash: Bool = false, grow: CGFloat = 0.8, alpha: Double = 0.6) {
                guard ph >= 0, ph <= 1 else { return }
                let rr = r * (1.02 + grow * CGFloat(ph))
                var p = planetPath(shape, in: CGRect(x: -rr, y: -rr, width: rr * 2, height: rr * 2))
                let xf = CGAffineTransform(rotationAngle: CGFloat(spin * ph)).concatenating(CGAffineTransform(translationX: c.x, y: c.y))
                p = p.applying(xf)
                ctx.stroke(p, with: .color(color.opacity((1 - ph) * alpha)),
                           style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: dash ? [3, 7] : [], dashPhase: CGFloat(t * 24)))
            }
            func frac(_ v: Double) -> Double { v - floor(v) }
            switch shape {
            case .circle:      for k in 0..<3 { ripple(frac(t / 3.2 + Double(k) / 3 + seed)) }
            case .squircle:    for k in 0..<2 { ripple(frac(t / 2.6 + Double(k) / 2 + seed), grow: 0.7) }
            case .diamond:     for k in 0..<2 { ripple(frac(t / 2.2 + Double(k) / 2 + seed), spin: 0.5, grow: 0.9) }
            case .octagon:     for k in 0..<3 { ripple(frac(t / 3.8 + Double(k) / 3 + seed), dash: true) }
            case .hexagon:     for k in 0..<3 { ripple(frac(t / 2.8 + Double(k) / 3 + seed), spin: -0.35) }
            case .pentagon:    for k in 0..<2 { ripple(frac(t / 3.0 + Double(k) / 2 + seed), spin: 0.4) }
            case .triangle:    for k in 0..<2 { ripple(frac(t / 2.4 + Double(k) / 2 + seed), spin: 0.6, grow: 0.9) }
            case .shield:      ripple(frac(t / 3.4 + seed), grow: 1.0, alpha: 0.7); ripple(frac(t / 3.4 + seed + 0.5), grow: 1.0, alpha: 0.4)
            case .heart:       // lub-dub, rest
                let ph = frac(t / 1.7 + seed)
                ripple((ph) / 0.55, grow: 0.55, alpha: 0.7); ripple((ph - 0.18) / 0.55, grow: 0.55, alpha: 0.7)
            case .star:
                for i in 0..<12 {
                    let ph = frac(t * (0.22 + Double(i % 3) * 0.05) + Double(i) * 0.31 + seed)
                    let a = Double(i) * 2.399 + seed * 5
                    let rr = r * (1.05 + 0.9 * CGFloat(ph))
                    let s = CGFloat(3.4 * (1 - ph)) + 0.6
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x + rr * CGFloat(cos(a)) - s, y: c.y + rr * CGFloat(sin(a)) - s, width: s * 2, height: s * 2)), with: .color(color.opacity(1 - ph)))
                }
                ripple(frac(t / 3.0 + seed))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Node
struct NodeView: View {
    let p: Project
    let cat: Category
    let t: Double
    let hot: Bool

    var body: some View {
        let base: CGFloat = 92 * (0.92 + 0.2 * CGFloat(p.seed))
        let bob = CGFloat(sin(t * 0.7 + p.seed * 9) * 5)
        let c = cat.glyph == "x" ? Color.white : cat.color
        let working = p.isBeingWorkedOn
        let near = p.progress >= 0.6 && p.progress < 1 && !working
        // "finish me" heartbeat when it is close to done
        let beat = near ? 1 + 0.05 * CGFloat(pow(max(0, sin(t * 2.6 + p.seed * 4)), 3)) : 1
        ZStack {
            if working {
                PulseFX(shape: cat.shape, color: c, t: t, seed: p.seed, r: base / 2)
                    .frame(width: 300, height: 300)
            }
            Circle().stroke(.white.opacity(0.10), lineWidth: 2.5).frame(width: base + 20, height: base + 20)
            Circle().trim(from: 0, to: p.progress).stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90)).frame(width: base + 20, height: base + 20)
            ZStack {
                CoreShape(cat: cat, size: base)
                GlyphView(glyph: cat.glyph, name: cat.name, size: base * 0.36, logo: cat.logo)
                    .offset(y: cat.shape == .triangle ? base * 0.08 : cat.shape == .heart ? -base * 0.02 : 0)
            }
            .scaleEffect((hot ? 1.07 : 1) * beat)
            VStack(spacing: 5) {
                Text(p.title.isEmpty ? "Untitled" : p.title)
                    .font(AG(15.5, .semibold)).foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center).lineLimit(2).frame(width: 190)
                HStack(spacing: 6) {
                    Text(cat.name.uppercased()).font(MONO(9.5)).tracking(1.2).foregroundStyle(c.opacity(0.95))
                    if let d = dueLabel(p.due) {
                        Text(d.text).font(MONO(9.5, .bold)).tracking(1)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(d.tone.fill))
                            .foregroundStyle(d.tone.text)
                    }
                }
            }
            .offset(y: base / 2 + 44)
        }
        .frame(width: 300, height: 300)
        .offset(y: bob)
    }
}

extension Color {
    func mix(_ other: Color, _ amount: Double) -> Color {
        let a = NSColor(self).usingColorSpace(.sRGB) ?? .white
        let b = NSColor(other).usingColorSpace(.sRGB) ?? .white
        return Color(.sRGB,
                     red: a.redComponent * (1 - amount) + b.redComponent * amount,
                     green: a.greenComponent * (1 - amount) + b.greenComponent * amount,
                     blue: a.blueComponent * (1 - amount) + b.blueComponent * amount, opacity: 1)
    }
}
