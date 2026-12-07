import SwiftUI
import AppKit

@MainActor
final class CanvasModel: ObservableObject {
    struct Home { var center: CGPoint; var scale: CGFloat }

    @Published var pan: CGSize = .zero
    @Published var zoom: CGFloat = 1
    @Published var home = Home(center: .zero, scale: 1)
    @Published var linkFrom: UUID?
    @Published var linkPoint: CGPoint = .zero
    @Published var hovered: UUID?
    var viewSize: CGSize = CGSize(width: 1200, height: 800)
    var contextHandler: ((NSEvent) -> Bool)?

    private var rawX: CGFloat = 0, rawY: CGFloat = 0, rawZ: CGFloat = 0
    private var dragBase: CGPoint?
    private var releaseWork: DispatchWorkItem?
    private var monitor: Any?
    weak var store: Store?

    // Elastic: the space feels endless, but always eases back to the fitted centre.
    private func rub(_ x: CGFloat, _ c: CGFloat) -> CGFloat {
        let s: CGFloat = x < 0 ? -1 : 1
        return s * c * (1 - exp(-abs(x) / c))
    }
    private func apply() {
        pan = CGSize(width: rub(rawX, 340), height: rub(rawY, 260))
        zoom = exp(rub(rawZ, 0.55))
    }
    func dragPan(_ translation: CGSize) {
        if dragBase == nil { dragBase = CGPoint(x: rawX, y: rawY) }
        rawX = dragBase!.x + translation.width
        rawY = dragBase!.y + translation.height
        apply()
    }
    func endDrag() { dragBase = nil; release() }

    func release() {
        releaseWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.rawX = 0; self.rawY = 0; self.rawZ = 0
            withAnimation(.spring(response: 0.9, dampingFraction: 0.74)) { self.pan = .zero; self.zoom = 1 }
        }
        releaseWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: w)
    }

    func start(store: Store) {
        self.store = store
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify, .rightMouseDown]) { [weak self] e in
            MainActor.assumeIsolated {
                guard let self, let store = self.store,
                      store.openID == nil, !store.modalOpen, store.quickAdd == nil else { return e }
                if e.type == .rightMouseDown { return (self.contextHandler?(e) ?? false) ? nil : e }
                if (store.showHistory || store.showTrash) && e.locationInWindow.x < 340 { return e }
                if e.type == .magnify {
                    self.rawZ += e.magnification * 1.4
                } else {
                    var dx = e.scrollingDeltaX, dy = e.scrollingDeltaY
                    if !e.hasPreciseScrollingDeltas { dx *= 8; dy *= 8 }
                    if e.modifierFlags.contains(.option) || e.modifierFlags.contains(.command) { self.rawZ += dy * 0.004 }
                    else { self.rawX += dx; self.rawY += dy }
                }
                self.apply()
                self.release()
                return nil
            }
        }
    }
    func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
    }
}

struct CanvasView: View {
    @EnvironmentObject var store: Store
    @StateObject private var model = CanvasModel()
    @State private var viewSize: CGSize = CGSize(width: 1200, height: 800)
    @State private var dragStart: [UUID: CGPoint] = [:]
    @Environment(\.controlActiveState) private var controlActive

    private let topPad: CGFloat = 96
    private let botPad: CGFloat = 96

    private func areaCenter(_ g: CGSize) -> CGPoint { CGPoint(x: g.width / 2, y: (topPad + g.height - botPad) / 2) }
    private var s: CGFloat { model.home.scale * model.zoom }

    private func screen(_ x: Double, _ y: Double, _ g: CGSize) -> CGPoint {
        let c = areaCenter(g)
        return CGPoint(x: c.x + (CGFloat(x) - model.home.center.x) * s + model.pan.width,
                       y: c.y + (CGFloat(y) - model.home.center.y) * s + model.pan.height)
    }
    private func world(_ p: CGPoint, _ g: CGSize) -> CGPoint {
        let c = areaCenter(g)
        return CGPoint(x: (p.x - c.x - model.pan.width) / s + model.home.center.x,
                       y: (p.y - c.y - model.pan.height) / s + model.home.center.y)
    }

    private func computeHome(_ size: CGSize) -> CanvasModel.Home {
        let pts = store.active.filter(store.isVisible).map { CGPoint(x: $0.x, y: $0.y) }
        guard !pts.isEmpty else { return .init(center: .zero, scale: 1) }
        let xs = pts.map(\.x), ys = pts.map(\.y)
        let w = (xs.max()! - xs.min()!) + 320, h = (ys.max()! - ys.min()!) + 300
        let sc = max(0.4, min(1.1, (size.width - 120) / w, (size.height - topPad - botPad) / h))
        return .init(center: CGPoint(x: (xs.max()! + xs.min()!) / 2, y: (ys.max()! + ys.min()!) / 2), scale: sc)
    }
    private func refit(animated: Bool = true) {
        let h = computeHome(viewSize)
        if animated { withAnimation(.spring(response: 0.9, dampingFraction: 0.85)) { model.home = h } } else { model.home = h }
    }
    private var layoutKey: String { store.active.filter(store.isVisible).map { $0.id.uuidString }.joined() }

    var body: some View {
        GeometryReader { geo in
            let g = geo.size
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: store.quickAdd != nil || store.modalOpen || controlActive == .inactive)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                ZStack {
                    SpaceBackground(t: t, pan: model.pan, center: areaCenter(g), scale: s, style: .main)

                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("space"))
                            .onChanged { v in model.dragPan(v.translation) }
                            .onEnded { _ in model.endDrag() })
                        .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { v in
                            let w = world(v.location, g)
                            store.quickAdd = .create(at: w)
                        })

                    connections(t: t, g: g)
                        .allowsHitTesting(false)

                    // pets only show once there is something in the sky
                    if !store.active.isEmpty {
                        PetLayer(t: t, size: g)
                            .transition(.opacity)
                    }

                    ForEach(store.active) { p in
                        nodeLayer(p, t: t, g: g)
                    }
                    if store.active.isEmpty { emptyHint }

                }
                .coordinateSpace(name: "space")
                .animation(.easeInOut(duration: 0.8), value: store.active.isEmpty)
            }
            .onAppear {
                viewSize = g; model.viewSize = g; model.start(store: store); refit(animated: false)
                model.contextHandler = { e in self.handleRightClick(e) }
            }
            .onDisappear { model.stop() }
            .onChange(of: g) { _, new in viewSize = new; model.viewSize = new; refit(animated: false) }
            .onChange(of: layoutKey) { _, _ in refit() }
            .onChange(of: store.recenterTick) { _, _ in model.release(); refit() }
            .dropDestination(for: String.self) { items, loc in
                // drag a row out of History and drop it anywhere on the space
                var ok = false
                for it in items where it.hasPrefix("orbit-history:") {
                    if let id = UUID(uuidString: String(it.dropFirst("orbit-history:".count))) {
                        let w = world(loc, g)
                        store.restore(id, at: w); ok = true
                    }
                }
                return ok
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) { TopBar() }
        .overlay(alignment: .bottom) { Legend() }
        .overlay(alignment: .leading) {
            if store.showHistory { HistoryPanel().transition(.move(edge: .leading).combined(with: .opacity)) }
            else if store.showTrash { TrashPanel().transition(.move(edge: .leading).combined(with: .opacity)) }
        }
        .overlay(alignment: .bottomLeading) { TrashButton() }
        .overlay { if let m = store.quickAdd { QuickAddView(mode: m).transition(.opacity) } }
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: store.showHistory)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: store.showTrash)
        .animation(.easeOut(duration: 0.18), value: store.quickAdd)
    }

    // MARK: node layer
    @ViewBuilder
    private func nodeLayer(_ p: Project, t: Double, g: CGSize) -> some View {
        let pos = screen(p.x, p.y, g)
        let vis = max(0.62, min(1.25, s))
        let cat = store.cat(p.categoryID)
        let showHandle = (model.hovered == p.id || model.linkFrom == p.id) && store.isVisible(p)
        let shown = store.isVisible(p)
        NodeView(p: p, cat: cat, t: t, hot: model.hovered == p.id || model.linkFrom == p.id)
            .scaleEffect(vis * (shown ? 1 : 0.7))
            .opacity(shown ? 1 : 0)
            .animation(.easeInOut(duration: 0.5), value: shown)
            .allowsHitTesting(shown)
            .contentShape(Circle().inset(by: 70))
            .onHover { inside in
                if inside { model.hovered = p.id } else if model.hovered == p.id { model.hovered = nil }
            }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("space"))
                    .onChanged { v in
                        let base = dragStart[p.id] ?? CGPoint(x: p.x, y: p.y)
                        dragStart[p.id] = base
                        store.mutate(p.id) { $0.x = base.x + v.translation.width / s; $0.y = base.y + v.translation.height / s }
                    }
                    .onEnded { _ in dragStart[p.id] = nil; refit() }
            )
            .onTapGesture {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { store.openID = p.id }
            }
            .overlay(alignment: .center) {
                ZStack {
                    if showHandle {
                        linkHandle(p, vis: vis, g: g, color: cat.color)
                            .transition(.opacity.combined(with: .scale(scale: 0.3)))
                    }
                }
                .animation(.easeOut(duration: 0.28), value: showHandle)
            }
            .position(pos)
    }

    private func linkHandle(_ p: Project, vis: CGFloat, g: CGSize, color: Color) -> some View {
        let off: CGFloat = 82 * vis
        return ZStack {
            Circle().stroke(color.opacity(0.55), lineWidth: 1).frame(width: 24, height: 24)
            Circle().fill(color.opacity(0.28)).frame(width: 24, height: 24)
            Circle().fill(color.mix(.white, 0.35)).frame(width: 7, height: 7)
        }
            .frame(width: 30, height: 30)
            .contentShape(Circle())
            .offset(x: off, y: -4)
            .onHover { if $0 { model.hovered = p.id } }
            .help("Drag onto another project to connect")
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named("space"))
                    .onChanged { v in model.linkFrom = p.id; model.linkPoint = v.location }
                    .onEnded { v in
                        defer { model.linkFrom = nil }
                        let hit = store.active.filter { $0.id != p.id && store.isVisible($0) }.min { a, b in
                            hypot(screen(a.x, a.y, g).x - v.location.x, screen(a.x, a.y, g).y - v.location.y) <
                            hypot(screen(b.x, b.y, g).x - v.location.x, screen(b.x, b.y, g).y - v.location.y)
                        }
                        if let hit, hypot(screen(hit.x, hit.y, g).x - v.location.x, screen(hit.x, hit.y, g).y - v.location.y) < 90 * vis {
                            store.toggleLink(p.id, hit.id)
                        }
                    }
            )
    }

    // MARK: right-click menu (a real macOS menu: SwiftUI's own one cannot stay open while the canvas animates)
    private func handleRightClick(_ e: NSEvent) -> Bool {
        guard store.openID == nil, let cv = e.window?.contentView else { return false }
        let g = model.viewSize
        let pt = CGPoint(x: e.locationInWindow.x, y: cv.bounds.height - e.locationInWindow.y)
        let vis = max(0.62, min(1.25, s))
        let hits = store.active.filter(store.isVisible).filter { p in
            let c = screen(p.x, p.y, g)
            return abs(pt.x - c.x) < 95 * vis && pt.y > c.y - 70 * vis && pt.y < c.y + 125 * vis
        }
        guard let hit = hits.min(by: { a, b in
            let ca = screen(a.x, a.y, g), cb = screen(b.x, b.y, g)
            return hypot(ca.x - pt.x, ca.y - pt.y) < hypot(cb.x - pt.x, cb.y - pt.y)
        }) else {
            // empty space: right-click gives just "New", placed where you clicked
            let m = NSMenu(); m.autoenablesItems = false
            let at = world(pt, g)
            let t = MenuTarget { store.quickAdd = .create(at: at) }
            let it = NSMenuItem(title: "New", action: #selector(MenuTarget.fire), keyEquivalent: "")
            it.target = t; it.representedObject = t
            m.addItem(it)
            NSMenu.popUpContextMenu(m, with: e, for: cv)
            return true
        }
        NSMenu.popUpContextMenu(buildMenu(hit), with: e, for: cv)
        return true
    }

    private func buildMenu(_ p: Project) -> NSMenu {
        let m = NSMenu(); m.autoenablesItems = false
        func add(_ menu: NSMenu, _ title: String, checked: Bool = false, _ f: @escaping () -> Void) {
            let t = MenuTarget(f)
            let it = NSMenuItem(title: title, action: #selector(MenuTarget.fire), keyEquivalent: "")
            it.target = t; it.representedObject = t; it.state = checked ? .on : .off
            menu.addItem(it)
        }
        func sub(_ title: String) -> NSMenu {
            let s = NSMenu(title: title); s.autoenablesItems = false
            let it = NSMenuItem(title: title, action: nil, keyEquivalent: ""); it.submenu = s; m.addItem(it); return s
        }
        add(m, "Open") { withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { store.openID = p.id } }
        add(m, "Rename…") { store.quickAdd = .rename(p.id) }
        m.addItem(.separator())
        let cats = sub("Category")
        for c in store.categories { add(cats, c.name, checked: c.id == p.categoryID) { store.mutate(p.id) { $0.categoryID = c.id } } }
        let due = sub("Day")
        add(due, "No day", checked: p.due == nil) { store.mutate(p.id) { $0.due = nil } }
        let cal = Calendar.current
        for i in 0..<7 {
            let d = cal.date(byAdding: .day, value: i, to: cal.startOfDay(for: Date()))!
            let f = DateFormatter(); f.dateFormat = "EEEE d MMM"
            let name = i == 0 ? "Today" : i == 1 ? "Tomorrow" : f.string(from: d)
            add(due, name, checked: p.due.map { cal.isDate($0, inSameDayAs: d) } ?? false) { store.mutate(p.id) { $0.due = d } }
        }
        let others = store.active.filter { $0.id != p.id }
        let linked = others.filter { p.links.contains($0.id) || $0.links.contains(p.id) }
        let unlinked = others.filter { o in !linked.contains { $0.id == o.id } }
        if !unlinked.isEmpty {
            let s = sub("Connect to")
            for o in unlinked { add(s, o.title.isEmpty ? "Untitled" : o.title) { store.toggleLink(p.id, o.id) } }
        }
        if !linked.isEmpty {
            let s = sub("Disconnect from")
            for o in linked { add(s, o.title.isEmpty ? "Untitled" : o.title) { store.toggleLink(p.id, o.id) } }
        }
        m.addItem(.separator())
        add(m, "Done → History") { store.complete(p.id) }
        add(m, "Move to Trash") { store.trashProject(p.id) }
        return m
    }

    // MARK: connections
    private func connections(t: Double, g: CGSize) -> some View {
        Canvas(rendersAsynchronously: true) { ctx, _ in
            let byID = Dictionary(uniqueKeysWithValues: store.active.map { ($0.id, $0) })
            for a in store.active where store.isVisible(a) {
                for bid in a.links {
                    guard let b = byID[bid], store.isVisible(b) else { continue }
                    let pa = screen(a.x, a.y, g), pb = screen(b.x, b.y, g)
                    let ca = store.cat(a.categoryID).color, cb = store.cat(b.categoryID).color
                    let mid = CGPoint(x: (pa.x + pb.x) / 2, y: (pa.y + pb.y) / 2)
                    let dx = pb.x - pa.x, dy = pb.y - pa.y
                    let len = max(hypot(dx, dy), 1)
                    let bend = len * 0.16
                    let ctrl = CGPoint(x: mid.x - dy / len * bend, y: mid.y + dx / len * bend)
                    var path = Path(); path.move(to: pa); path.addQuadCurve(to: pb, control: ctrl)
                    let grad = GraphicsContext.Shading.linearGradient(Gradient(colors: [ca.opacity(0.7), cb.opacity(0.7)]), startPoint: pa, endPoint: pb)
                    ctx.stroke(path, with: grad, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    // travelling light
                    let ph = (t * 0.22 + a.seed).truncatingRemainder(dividingBy: 1)
                    let q = quad(pa, ctrl, pb, CGFloat(ph))
                    ctx.fill(Path(ellipseIn: CGRect(x: q.x - 6, y: q.y - 6, width: 12, height: 12)), with: .color(ca.opacity(0.25)))
                    ctx.fill(Path(ellipseIn: CGRect(x: q.x - 2.5, y: q.y - 2.5, width: 5, height: 5)), with: .color(.white))
                }
            }
            if let from = model.linkFrom, let a = byID[from] {
                let pa = screen(a.x, a.y, g)
                var path = Path(); path.move(to: pa); path.addLine(to: model.linkPoint)
                ctx.stroke(path, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [5, 5]))
            }
        }
    }
    private func quad(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
    }

    private var emptyHint: some View {
        VStack(spacing: 10) {
            Text("Nothing in orbit.").font(AG(26, .light)).foregroundStyle(Theme.ink)
            Text("Double-click anywhere (or press ⌘N) to add what you have to do this week.")
                .font(AG(14)).foregroundStyle(Theme.dim)
        }.allowsHitTesting(false)
    }
}

// MARK: - Background
/// Static layers are plain gradient views (GPU composited); only the stars are redrawn, off the main thread.
struct SpaceBackground: View {
    let t: Double
    let pan: CGSize
    let center: CGPoint
    let scale: CGFloat
    let style: SpaceStyle

    private struct Star { var x, y, size, depth, phase: Double }
    private static let stars: [Star] = {
        var g = SeededRNG(seed: 42)
        return (0..<220).map { _ in Star(x: g.next(), y: g.next(), size: 0.5 + g.next() * 1.6, depth: 0.1 + g.next() * 0.9, phase: g.next() * 6.28) }
    }()
    private func wrap(_ v: Double, _ m: Double) -> Double { let r = v.truncatingRemainder(dividingBy: m); return r < 0 ? r + m : r }

    var body: some View {
        ZStack {
            Color(hex: style.base)
            RadialGradient(colors: [Color(hex: style.glowA).opacity(0.30), .clear], center: UnitPoint(x: 0.28, y: 0.3), startRadius: 0, endRadius: 560)
                .offset(x: pan.width * 0.05, y: pan.height * 0.05)
            RadialGradient(colors: [Color(hex: style.glowB).opacity(0.28), .clear], center: UnitPoint(x: 0.78, y: 0.72), startRadius: 0, endRadius: 560)
                .offset(x: pan.width * 0.05, y: pan.height * 0.05)
            Canvas(rendersAsynchronously: true) { ctx, sz in
                let c = CGPoint(x: center.x + pan.width, y: center.y + pan.height)
                for (i, r) in [260.0, 470.0, 720.0, 1020.0].enumerated() {
                    let rr = CGFloat(r) * max(scale, 0.5)
                    let p = Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr * 0.62, width: rr * 2, height: rr * 1.24))
                    ctx.stroke(p, with: .color(Color(hex: style.ring).opacity(0.035 - Double(i) * 0.006)), lineWidth: 1)
                }
                for s in Self.stars {
                    let x = wrap(s.x * sz.width + pan.width * s.depth * 0.25, sz.width)
                    let y = wrap(s.y * sz.height + pan.height * s.depth * 0.25, sz.height)
                    let tw = 0.55 + 0.45 * sin(t * (0.6 + s.depth) + s.phase)
                    let r = s.size * (0.6 + s.depth * 0.5)
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(Color(hex: style.starTint).opacity(0.25 + 0.55 * s.depth * tw)))
                }
            }
        }
    }
}

struct SeededRNG {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 6364136223846793005 &+ 1442695040888963407 }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
    }
}

final class MenuTarget: NSObject {
    let f: () -> Void
    init(_ f: @escaping () -> Void) { self.f = f }
    @objc func fire() { f() }
}

