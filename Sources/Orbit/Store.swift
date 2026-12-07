import SwiftUI
import AppKit

struct Toast: Identifiable {
    let id = UUID()
    var text: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
}

enum QuickAddMode: Identifiable, Equatable {
    case create(at: CGPoint?)
    case rename(UUID)
    var id: String {
        switch self {
        case .create: return "create"
        case .rename(let u): return "rename-\(u)"
        }
    }
}

@MainActor
final class Store: ObservableObject {
    static let supportDir: URL = {
        let u: URL = ProcessInfo.processInfo.environment["ORBIT_DATA"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Orbit Planner", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static let previewsDir: URL = sub("Previews")
    static let pastedDir: URL = sub("Pasted")
    static let logosDir: URL = sub("Logos")
    private static func sub(_ n: String) -> URL {
        let u = supportDir.appendingPathComponent(n, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    private static var file: URL { supportDir.appendingPathComponent("store.json") }

    @Published var categories: [Category] { didSet { scheduleSave() } }
    @Published var nodes: [Project] { didSet { scheduleSave() } }
    @Published var openID: UUID?
    @Published var showHistory = false
    @Published var showTrash = false
    @Published var trash: [TrashItem] { didSet { scheduleSave() } }
    @Published var focusCats: Set<UUID> = []
    @Published var toast: Toast?
    @Published var pendingCompletion: UUID?
    @Published var modalOpen = false
    @Published var quickAdd: QuickAddMode?
    @Published var loadingPreviews: Set<UUID> = []
    @Published var recenterTick = 0

    private var saveTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init() {
        if let d = try? Data(contentsOf: Self.file), let s = try? JSONDecoder().decode(Snapshot.self, from: d) {
            categories = s.categories
            nodes = s.nodes
            trash = s.trash
        } else {
            categories = Category.defaults()
            nodes = []
            trash = []
        }
        fixPastedPaths()
        Backup.dailySnapshot()
        if CommandLine.arguments.contains("--demo") && nodes.isEmpty { seedDemo() }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNow() }
        }
    }

    /// Re-read everything from store.json (used after a restore).
    func reload() {
        guard let d = try? Data(contentsOf: Self.file), let s = try? JSONDecoder().decode(Snapshot.self, from: d) else { return }
        categories = s.categories; nodes = s.nodes; trash = s.trash
        focusCats = []; openID = nil; pendingCompletion = nil; showHistory = false; showTrash = false
        fixPastedPaths()
        saveNow()
    }

    /// Pasted screenshots are stored by absolute path; after a restore on another Mac/user, point them at this Mac's folder.
    private func fixPastedPaths() {
        let fm = FileManager.default
        for i in nodes.indices {
            for j in nodes[i].inspo.indices {
                guard let p = nodes[i].inspo[j].path, p.contains("/Orbit Planner/Pasted/") else { continue }
                let np = Self.pastedDir.appendingPathComponent((p as NSString).lastPathComponent).path
                if np != p, fm.fileExists(atPath: np) { nodes[i].inspo[j].path = np }
            }
        }
    }

    // MARK: persistence
    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            self?.saveNow()
        }
    }
    func saveNow() {
        let snap = Snapshot(categories: categories, nodes: nodes, trash: trash)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(snap) { try? d.write(to: Self.file, options: .atomic) }
    }

    // MARK: queries
    func cat(_ id: UUID) -> Category { categories.first { $0.id == id } ?? categories.first ?? .fallback }
    var active: [Project] { nodes.filter { $0.completedAt == nil } }
    var history: [Project] { nodes.filter { $0.completedAt != nil }.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) } }
    func idx(_ id: UUID) -> Int? { nodes.firstIndex { $0.id == id } }
    func node(_ id: UUID) -> Project? { nodes.first { $0.id == id } }
    func mutate(_ id: UUID, _ f: (inout Project) -> Void) { if let i = idx(id) { f(&nodes[i]) } }
    func binding(_ id: UUID) -> Binding<Project> {
        Binding(get: { self.node(id) ?? .placeholder }, set: { new in if let i = self.idx(id) { self.nodes[i] = new } })
    }

    // MARK: nodes
    @discardableResult
    func add(title: String, category: UUID, at: CGPoint?) -> UUID {
        let pos = at ?? freeSpot()
        var p = Project(title: title, categoryID: category, x: pos.x, y: pos.y)
        p.tasks = [TaskItem(stage: .film, text: "Film it"), TaskItem(stage: .edit, text: "Edit it"), TaskItem(stage: .post, text: "Post it")]
        nodes.append(p)
        return p.id
    }

    func freeSpot() -> CGPoint {
        let pts = active.map { CGPoint(x: $0.x, y: $0.y) }
        guard !pts.isEmpty else { return .zero }
        let cx = pts.map(\.x).reduce(0, +) / CGFloat(pts.count)
        let cy = pts.map(\.y).reduce(0, +) / CGFloat(pts.count)
        for ring in 0..<12 {
            let r = CGFloat(ring) * 150
            let steps = max(1, ring * 6)
            for s in 0..<steps {
                let a = Double(s) / Double(steps) * 2 * .pi + Double(ring)
                let c = CGPoint(x: cx + r * cos(a), y: cy + r * sin(a) * 0.75)
                if pts.allSatisfy({ hypot($0.x - c.x, $0.y - c.y) > 230 }) { return c }
            }
        }
        return CGPoint(x: cx + 400, y: cy)
    }

    func toggleLink(_ a: UUID, _ b: UUID) {
        guard a != b else { return }
        if node(a)?.links.contains(b) == true { mutate(a) { $0.links.removeAll { $0 == b } } }
        else if node(b)?.links.contains(a) == true { mutate(b) { $0.links.removeAll { $0 == a } } }
        else { mutate(a) { $0.links.append(b) } }
    }

    func remove(_ id: UUID) { trashProject(id) }

    func isVisible(_ p: Project) -> Bool { focusCats.isEmpty || focusCats.contains(p.categoryID) }

    // MARK: trash (nothing is ever really deleted until you empty it)
    func trashProject(_ id: UUID) {
        guard let p = node(id) else { return }
        if openID == id { openID = nil }
        trash.insert(TrashItem(project: p), at: 0)
        nodes.removeAll { $0.id == id }
        for i in nodes.indices { nodes[i].links.removeAll { $0 == id } }
        show(Toast(text: "“\(p.title)” moved to Trash", actionTitle: "Undo", action: { [weak self] in
            guard let self else { return }
            if let item = self.trash.first(where: { $0.project?.id == id }) { self.restoreFromTrash(item) }
        }))
    }

    func trashCategory(_ id: UUID) {
        guard let c = categories.first(where: { $0.id == id }),
              let fb = categories.first(where: { $0.id != id }) else { return }
        let used = nodes.filter { $0.categoryID == id }.map(\.id)
        for i in nodes.indices where nodes[i].categoryID == id { nodes[i].categoryID = fb.id }
        focusCats.remove(id)
        categories.removeAll { $0.id == id }
        trash.insert(TrashItem(category: c, affected: used), at: 0)
    }

    func restoreFromTrash(_ item: TrashItem) {
        if var p = item.project {
            if !categories.contains(where: { $0.id == p.categoryID }), let f = categories.first { p.categoryID = f.id }
            let alive = Set(nodes.map(\.id))
            p.links.removeAll { !alive.contains($0) }
            nodes.append(p)
        } else if let c = item.category {
            categories.append(c)
            for i in nodes.indices where item.affected.contains(nodes[i].id) { nodes[i].categoryID = c.id }
        }
        trash.removeAll { $0.id == item.id }
        toast = nil
    }
    func deleteForever(_ item: TrashItem) { trash.removeAll { $0.id == item.id } }
    func emptyTrash() { trash.removeAll() }

    /// Marks a project as "being worked on" (drives the pulse around its planet).
    func touch(_ id: UUID, _ stage: Stage) {
        guard let p = node(id) else { return }
        if let w = p.workedAt, Date().timeIntervalSince(w) < 4, p.workedStage == stage { return }
        mutate(id) { $0.workedAt = Date(); $0.workedStage = stage }
    }

    // MARK: completion / history
    func complete(_ id: UUID) {
        if pendingCompletion == id { pendingCompletion = nil }
        mutate(id) { $0.completedAt = Date() }
        if openID == id { openID = nil }
        let title = node(id)?.title ?? ""
        show(Toast(text: "“\(title)” moved to History", actionTitle: "Undo", action: { [weak self] in self?.restore(id) }))
    }
    func restore(_ id: UUID, at: CGPoint? = nil) {
        mutate(id) { p in
            p.completedAt = nil
            if let at { p.x = at.x; p.y = at.y }
        }
        toast = nil
    }

    func toggleTask(_ pid: UUID, _ tid: UUID) {
        mutate(pid) { p in
            if let i = p.tasks.firstIndex(where: { $0.id == tid }) {
                p.tasks[i].done.toggle()
                p.tasks[i].doneAt = p.tasks[i].done ? Date() : nil
                p.workedAt = Date(); p.workedStage = p.tasks[i].stage
            }
        }
        evaluateCompletion(pid)
    }

    /// Tick a whole stage on or off from the stage bar.
    func toggleStage(_ pid: UUID, _ st: Stage) {
        mutate(pid) { p in
            switch st {
            case .references: p.refsDone.toggle()
            case .script: p.scriptDone.toggle()
            default:
                let list = p.tasks.indices.filter { p.tasks[$0].stage == st }
                let allDone = !list.isEmpty && list.allSatisfy { p.tasks[$0].done }
                for i in list { p.tasks[i].done = !allDone; p.tasks[i].doneAt = allDone ? nil : Date() }
            }
            p.workedAt = Date(); p.workedStage = st
        }
        evaluateCompletion(pid)
    }

    func evaluateCompletion(_ pid: UUID) {
        guard let p = node(pid), p.completedAt == nil else { return }
        let allDone = p.isFinished
        if allDone {
            pendingCompletion = pid
            show(Toast(text: "All done. Moving “\(p.title)” to History…", actionTitle: "Keep it", action: { [weak self] in
                self?.pendingCompletion = nil; self?.toast = nil
            }), seconds: 4)
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard let self, self.pendingCompletion == pid else { return }
                self.complete(pid)
            }
        } else if pendingCompletion == pid {
            pendingCompletion = nil
            toast = nil
        }
    }

    // MARK: toast
    func show(_ t: Toast, seconds: Double = 6) {
        toast = t
        toastTask?.cancel()
        let id = t.id
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if Task.isCancelled { return }
            if self?.toast?.id == id { self?.toast = nil }
        }
    }

    // MARK: navigation
    func back() {
        if quickAdd != nil { quickAdd = nil }
        else if openID != nil { openID = nil }
        else if showHistory { showHistory = false }
        else if showTrash { showTrash = false }
        else if !focusCats.isEmpty { focusCats = [] }
    }

    // MARK: demo
    func seedDemo() {
        let c = categories
        func mk(_ t: String, _ ci: Int, _ x: Double, _ y: Double, due: Int? = nil) -> Project {
            var p = Project(title: t, categoryID: c[ci].id, x: x, y: y)
            p.tasks = [TaskItem(stage: .film, text: "Film it"), TaskItem(stage: .edit, text: "Edit it"), TaskItem(stage: .post, text: "Post it")]
            if let due { p.due = Calendar.current.date(byAdding: .day, value: due, to: Calendar.current.startOfDay(for: Date())) }
            return p
        }
        var a = mk("What year one taught me", 0, -420, -140, due: 1)
        var b = mk("Reel: pricing mistakes", 1, -150, -250, due: 0)
        var d = mk("After my 9 to 5", 2, 150, -230, due: 3)
        var e = mk("Thread: first clients", 3, 430, -120, due: 2)
        var f = mk("Café launch campaign", 4, -380, 130, due: 4)
        var g = mk("New brand photos", 5, 20, 120, due: 5)
        var h = mk("Weekly newsletter", 6, 380, 150)
        a.refsDone = true; a.scriptDone = true; a.tasks[0].done = true; a.tasks[1].done = true
        b.workedAt = Date(); b.workedStage = .script
        d.workedAt = Date(); d.workedStage = .references
        e.workedAt = Date(); e.workedStage = .script
        g.workedAt = Date(); g.workedStage = .film
        f.workedAt = Date(); f.workedStage = .script
        h.workedAt = Date(); h.workedStage = .post
        a.links = [b.id]; b.links = [d.id]; d.links = [e.id]; f.links = [g.id]
        nodes = [a, b, d, e, f, g, h]
    }
}
