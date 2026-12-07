import SwiftUI
import AppKit

enum NodeShape: String, Codable, CaseIterable, Identifiable {
    case circle, squircle, hexagon, octagon, pentagon, diamond, triangle, star, heart, shield
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct Category: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var colorHex: String
    var shape: NodeShape
    /// "youtube" | "instagram" | "tiktok" | "x" | "client" | "personal" | "other" – or "" for a custom category (shows its first letter)
    var glyph: String = ""
    /// File name of a dropped picture in the Logos folder (nil = use the glyph or the generated icon).
    var logoFile: String? = nil
    var color: Color { Color(hex: colorHex) }
    var logo: NSImage? { logoFile.flatMap { Logos.image($0) } }

    init(id: UUID = UUID(), name: String, colorHex: String, shape: NodeShape, glyph: String = "", logoFile: String? = nil) {
        self.id = id; self.name = name; self.colorHex = colorHex; self.shape = shape; self.glyph = glyph; self.logoFile = logoFile;
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#E8EAF2"
        shape = (try? c.decodeIfPresent(NodeShape.self, forKey: .shape)) ?? .circle
        glyph = try c.decodeIfPresent(String.self, forKey: .glyph) ?? ""
        logoFile = try c.decodeIfPresent(String.self, forKey: .logoFile)
    }

    static let fallback = Category(name: "Other", colorHex: "#C58BFF", shape: .pentagon, glyph: "other")

    /// The seven base categories, with each brand's real colour.
    static func defaults() -> [Category] {
        [
            Category(name: "YouTube", colorHex: "#FF0000", shape: .circle, glyph: "youtube"),
            Category(name: "Instagram", colorHex: "#E1306C", shape: .squircle, glyph: "instagram"),
            Category(name: "TikTok", colorHex: "#25F4EE", shape: .diamond, glyph: "tiktok"),
            Category(name: "X", colorHex: "#FFFFFF", shape: .octagon, glyph: "x"),
            Category(name: "Client", colorHex: "#FFB547", shape: .hexagon, glyph: "client"),
            Category(name: "Personal", colorHex: "#7CFFB2", shape: .heart, glyph: "personal"),
            Category(name: "Other channels", colorHex: "#C58BFF", shape: .pentagon, glyph: "other"),
        ]
    }
    static let swatches = ["#FF0000", "#E1306C", "#25F4EE", "#FFFFFF", "#FFB547", "#7CFFB2", "#C58BFF", "#5E8BFF", "#FF7A3D", "#B7F34D"]
}

enum Stage: String, Codable, CaseIterable, Identifiable {
    case references, script, film, edit, post
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var number: String {
        switch self {
        case .references: return "01"
        case .script: return "02"
        case .film: return "03"
        case .edit: return "04"
        case .post: return "05"
        }
    }
}

struct InspoItem: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case link, file, text }
    var id = UUID()
    var kind: Kind
    var url: String? = nil
    var path: String? = nil
    var title: String
    var note: String = ""
    var preview: String? = nil      // file name inside Previews dir (links only)
    var addedAt = Date()
}

struct TaskItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var stage: Stage
    var text: String
    var done = false
    var doneAt: Date? = nil
}

struct Project: Codable, Identifiable {
    var id = UUID()
    var title: String
    var categoryID: UUID
    var x: Double
    var y: Double
    var links: [UUID] = []
    var due: Date? = nil
    var createdAt = Date()
    var completedAt: Date? = nil
    var inspo: [InspoItem] = []
    var script: String = ""
    var tasks: [TaskItem] = []
    var refsDone = false              // stage 01 ticked off
    var scriptDone = false            // stage 02 ticked off
    var workedAt: Date? = nil         // last time you actually worked on it (drives the pulse)
    var workedStage: Stage? = nil
    var seed: Double = Double.random(in: 0..<1)

    init(title: String, categoryID: UUID, x: Double, y: Double) {
        self.title = title; self.categoryID = categoryID; self.x = x; self.y = y
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        categoryID = try c.decode(UUID.self, forKey: .categoryID)
        x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        links = try c.decodeIfPresent([UUID].self, forKey: .links) ?? []
        due = try c.decodeIfPresent(Date.self, forKey: .due)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        inspo = try c.decodeIfPresent([InspoItem].self, forKey: .inspo) ?? []
        script = try c.decodeIfPresent(String.self, forKey: .script) ?? ""
        tasks = try c.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        refsDone = try c.decodeIfPresent(Bool.self, forKey: .refsDone) ?? false
        scriptDone = try c.decodeIfPresent(Bool.self, forKey: .scriptDone) ?? false
        workedAt = try c.decodeIfPresent(Date.self, forKey: .workedAt)
        workedStage = try c.decodeIfPresent(Stage.self, forKey: .workedStage)
        seed = try c.decodeIfPresent(Double.self, forKey: .seed) ?? Double.random(in: 0..<1)
    }

    /// Five stages count: references, script (ticked by hand) + every film/edit/post box.
    var progress: Double {
        let total = tasks.count + 2
        let done = tasks.filter(\.done).count + (refsDone ? 1 : 0) + (scriptDone ? 1 : 0)
        return Double(done) / Double(total)
    }
    var isFinished: Bool { refsDone && scriptDone && !tasks.isEmpty && tasks.allSatisfy(\.done) }

    /// True for 15 minutes after you last touched it.
    var isBeingWorkedOn: Bool {
        guard let w = workedAt else { return false }
        return Date().timeIntervalSince(w) < 15 * 60
    }
    static let placeholder = Project(title: "", categoryID: UUID(), x: 0, y: 0)
}

struct TrashItem: Codable, Identifiable {
    var id = UUID()
    var deletedAt = Date()
    var project: Project? = nil
    var category: Category? = nil
    var affected: [UUID] = []         // projects that were using a deleted category
    var title: String { project?.title ?? category?.name ?? "" }
}

struct Snapshot: Codable {
    var schema: Int = 1
    var categories: [Category]
    var nodes: [Project]
    var trash: [TrashItem] = []
}
