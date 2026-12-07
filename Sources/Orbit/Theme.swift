import SwiftUI
import AppKit

enum Theme {
    static let bg = Color(hex: "#05060B")
    static let ink = Color(white: 0.95)
    static let dim = Color.white.opacity(0.52)
    static let faint = Color.white.opacity(0.09)
    static let accent = Color(hex: "#7FE7FF")
}

func AG(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight)
}
func MONO(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
    .system(size: size, weight: weight, design: .monospaced)
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255, opacity: 1)
    }
    var hexString: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .white
        return String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}

struct RegularPolygon: Shape {
    var sides: Int
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        for i in 0..<sides {
            let a = Double(i) / Double(sides) * 2 * .pi - .pi / 2
            let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }
}

struct Brackets: Shape {
    var len: CGFloat = 12
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + len)); p.addLine(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX + len, y: r.minY))
        p.move(to: CGPoint(x: r.maxX - len, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + len))
        p.move(to: CGPoint(x: r.maxX, y: r.maxY - len)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX - len, y: r.maxY))
        p.move(to: CGPoint(x: r.minX + len, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY - len))
        return p
    }
}

enum DueTone {
    case urgent, soon, normal
    var fill: Color {
        switch self {
        case .urgent: return Color(hex: "#FF3B47")      // today / late
        case .soon: return Color(hex: "#FFA21F")        // tomorrow
        case .normal: return Color.white.opacity(0.14)  // later days
        }
    }
    var text: Color {
        switch self {
        case .urgent: return .white
        case .soon: return Color(hex: "#2A1500")
        case .normal: return Theme.ink
        }
    }
}

func dueLabel(_ d: Date?) -> (text: String, tone: DueTone)? {
    guard let d else { return nil }
    let cal = Calendar.current
    let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: d)).day ?? 0
    switch days {
    case ..<0: return ("LATE", .urgent)
    case 0: return ("TODAY", .urgent)
    case 1: return ("TOMORROW", .soon)
    default:
        let f = DateFormatter(); f.dateFormat = "EEE"
        return (f.string(from: d).uppercased(), .normal)
    }
}
