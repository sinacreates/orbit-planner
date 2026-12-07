import SwiftUI

struct GlassButton: View {
    var icon: String? = nil
    var title: String
    var tint: Color = Theme.ink
    var filled = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 12, weight: .semibold)) }
                Text(title).font(AG(13, .semibold))
            }
            .padding(.horizontal, 13).padding(.vertical, 8)
            .foregroundStyle(filled ? Color.black : tint)
            .background(Capsule().fill(filled ? tint : Color.white.opacity(0.07)))
            .overlay(Capsule().stroke(Color.white.opacity(filled ? 0 : 0.12), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Mini planet used in chips, so each category is recognisable everywhere.
struct MiniPlanet: View {
    let cat: Category
    var size: CGFloat = 22
    var body: some View {
        ZStack {
            CoreShape(cat: cat, size: size)
            GlyphView(glyph: cat.glyph, name: cat.name, size: size * 0.5, logo: cat.logo)
        }
        .frame(width: size, height: size)
    }
}

struct TopBar: View {
    @EnvironmentObject var store: Store
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("ORBIT").font(AG(15, .bold)).tracking(5).foregroundStyle(Theme.ink)
                Text(weekLabel).font(MONO(10)).tracking(1.4).foregroundStyle(Theme.dim)
            }
            .padding(.leading, 78)
            Spacer()
            Text("\(store.active.count) IN ORBIT").font(MONO(10)).tracking(1.4).foregroundStyle(Theme.dim)
            BackupMenu()
            GlassButton(icon: "clock.arrow.circlepath", title: "History" + (store.history.isEmpty ? "" : " · \(store.history.count)")) {
                store.showHistory.toggle(); if store.showHistory { store.showTrash = false }
            }
            GlassButton(icon: "plus", title: "New", tint: Theme.accent, filled: true) { store.quickAdd = .create(at: nil) }
        }
        .padding(.horizontal, 24).padding(.top, 18)
    }
    private var weekLabel: String {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"
        let (weeks, year) = weeksLeftThisYear()
        return "\(weeks) \(weeks == 1 ? "WEEK" : "WEEKS") LEFT IN \(year)  ·  \(f.string(from: Date()).uppercased())"
    }
}

/// Bottom legend: click a category and everything else fades away. The list scrolls sideways when there are many,
/// and the settings button stays pinned on the right so you can always reach it.
struct Legend: View {
    @EnvironmentObject var store: Store
    @State private var showEditor = false
    @State private var dropTarget: UUID?

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.categories) { c in chip(c) }
                    if !store.focusCats.isEmpty {
                        Button { withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { store.focusCats = [] } } label: {
                            Text("Show all").font(AG(12.5, .semibold)).foregroundStyle(Theme.accent).padding(.horizontal, 12).padding(.vertical, 9)
                                .contentShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4).padding(.horizontal, 2)
            }
            Button { store.modalOpen = true; showEditor = true } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 12)).foregroundStyle(Theme.dim)
                    .padding(9).background(Circle().fill(Color.white.opacity(0.05))).contentShape(Circle())
            }.buttonStyle(.plain).help("Edit categories").fixedSize()
        }
        .padding(.leading, 64).padding(.trailing, 20).padding(.bottom, 20)
        .sheet(isPresented: $showEditor, onDismiss: { store.modalOpen = false }) { CategoryEditor() }
    }

    @ViewBuilder
    private func chip(_ c: Category) -> some View {
        let n = store.active.filter { $0.categoryID == c.id }.count
        let on = store.focusCats.contains(c.id)
        let dim = !store.focusCats.isEmpty && !on
        Button {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) {
                if on { store.focusCats.remove(c.id) } else { store.focusCats.insert(c.id) }
            }
        } label: {
            HStack(spacing: 8) {
                MiniPlanet(cat: c, size: 22)
                Text(c.name).font(AG(13.5, on ? .semibold : .regular)).foregroundStyle(Theme.ink.opacity(dim ? 0.5 : 0.95)).lineLimit(1).fixedSize()
                if n > 0 { Text("\(n)").font(MONO(10.5)).foregroundStyle(Theme.dim) }
            }
            .padding(.leading, 9).padding(.trailing, 14).padding(.vertical, 7)
            .background(Capsule().fill(on ? c.color.opacity(0.20) : Color.white.opacity(0.05)))
            .overlay(Capsule().stroke(on ? (c.glyph == "x" ? Color.white : c.color).opacity(0.9) : Color.white.opacity(0.08), lineWidth: on ? 1.4 : 1))
            .overlay(Capsule().stroke(Theme.accent, lineWidth: 2).opacity(dropTarget == c.id ? 1 : 0))
            .contentShape(Capsule())
            .opacity(dim ? 0.7 : 1)
        }
        .buttonStyle(.plain)
        .help(on ? "Click to show everything again · drop a picture here to set its logo" : "Show only \(c.name) · drop a picture here to set its logo")
        .onDrop(of: [.fileURL, .image], isTargeted: Binding(get: { dropTarget == c.id }, set: { hit in
            if hit { dropTarget = c.id } else if dropTarget == c.id { dropTarget = nil }
        })) { providers in store.dropLogo(providers, for: c.id) }
    }
}

/// A text field that selects all its text when it first appears (used for a category that was just added).
struct SelectAllTextField: NSViewRepresentable {
    @Binding var text: String
    var selectAll: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextField {
        let tf = NSTextField()
        tf.isBordered = true; tf.bezelStyle = .roundedBezel
        tf.font = .systemFont(ofSize: 13)
        tf.delegate = context.coordinator
        tf.stringValue = text
        return tf
    }
    func updateNSView(_ tf: NSTextField, context: Context) {
        if tf.stringValue != text && tf.currentEditor() == nil { tf.stringValue = text }
        if selectAll && !context.coordinator.didSelect {
            context.coordinator.didSelect = true
            DispatchQueue.main.async {
                tf.window?.makeFirstResponder(tf)
                tf.selectText(nil)
            }
        }
    }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SelectAllTextField
        var didSelect = false
        init(_ p: SelectAllTextField) { parent = p }
        func controlTextDidChange(_ n: Notification) {
            guard let tf = n.object as? NSTextField else { return }
            parent.text = tf.stringValue
        }
    }
}

struct CategoryEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    /// The category that was just added: the list scrolls to it and its name is selected for typing.
    @State private var justAdded: UUID?

    private var indices: [Int] { Array(store.categories.indices) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("CATEGORIES").font(AG(13, .bold)).tracking(3)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            Text("Drop a picture from your Mac onto a planet to give it a logo. Without one, the icon is made from the name (\u{201C}Dog walks\u{201D} gets a big dog, \u{201C}Car dealership\u{201D} a retro car). Deleted categories go to the Trash.")
                .font(AG(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(indices, id: \.self) { i in
                            row(i).id(store.categories[i].id)
                        }
                    }
                    .padding(.trailing, 6)
                }
                .frame(height: 380)
                .onChange(of: justAdded) { _, id in
                    guard let id else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        withAnimation { proxy.scrollTo(id, anchor: .center) }
                    }
                }
            }
            HStack {
                Button {
                    let used = Set(store.categories.map(\.shape))
                    let shape = NodeShape.allCases.first { !used.contains($0) } ?? .star
                    let c = Category(name: "New category", colorHex: Category.swatches.randomElement()!, shape: shape)
                    store.categories.append(c)
                    justAdded = c.id
                } label: { Label("Add category", systemImage: "plus") }
                Spacer()
            }
        }
        .padding(24).frame(width: 700).preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func row(_ i: Int) -> some View {
        let c = store.categories[i]
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MiniPlanet(cat: c, size: 34)
                    .onDrop(of: [.fileURL, .image], isTargeted: nil) { providers in store.dropLogo(providers, for: c.id) }
                    .help("Drop a picture from your Mac here to make it this category's logo")
                SelectAllTextField(text: $store.categories[i].name, selectAll: justAdded == c.id)
                    .frame(width: 200)
                ColorPicker("", selection: Binding(get: { c.color }, set: { store.categories[i].colorHex = $0.hexString }), supportsOpacity: false).labelsHidden()
                Spacer(minLength: 8)
                if c.logoFile != nil {
                    Button("Use icon") { store.clearLogo(c.id) }.buttonStyle(.link).font(AG(11))
                } else {
                    Text("drop logo on planet").font(MONO(9)).foregroundStyle(Theme.dim)
                }
                Button { store.trashCategory(c.id) } label: {
                    Image(systemName: "trash").font(.system(size: 13)).frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.dim)
                .disabled(store.categories.count <= 1).help("Move to Trash")
            }
            HStack(spacing: 5) {
                ForEach(Category.swatches, id: \.self) { hx in
                    Circle().fill(Color(hex: hx)).frame(width: 15, height: 15)
                        .overlay(Circle().stroke(Color.white.opacity(c.colorHex.lowercased() == hx.lowercased() ? 0.95 : 0.15), lineWidth: 1.5))
                        .contentShape(Circle()).onTapGesture { store.categories[i].colorHex = hx }
                }
            }
            HStack(spacing: 8) {
                ForEach(NodeShape.allCases) { sh in
                    let on = c.shape == sh
                    Button { store.categories[i].shape = sh } label: {
                        PlanetShape(shape: sh).fill(on ? c.color : Color.white.opacity(0.14))
                            .frame(width: 26, height: 26).padding(8)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(on ? 0.12 : 0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(on ? c.color : Color.clear, lineWidth: 1.5))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help(sh.label)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.04)))
    }
}

// MARK: - Quick add / rename
struct QuickAddView: View {
    let mode: QuickAddMode
    @EnvironmentObject var store: Store
    @State private var title = ""
    @State private var cat: UUID?
    @FocusState private var focus: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { store.quickAdd = nil }
            VStack(alignment: .leading, spacing: 18) {
                Text(isRename ? "RENAME" : "NEW IN ORBIT").font(MONO(10)).tracking(2).foregroundStyle(Theme.dim)
                TextField("What do you have to do this week?", text: $title)
                    .textFieldStyle(.plain).font(AG(26, .semibold)).foregroundStyle(Theme.ink)
                    .focused($focus).onSubmit(commit)
                FlowChips(selected: $cat)
                HStack {
                    Text("↩ to \(isRename ? "save" : "add")   ·   esc to cancel").font(MONO(10)).foregroundStyle(Theme.dim)
                    Spacer()
                    GlassButton(title: isRename ? "Save" : "Add", tint: Theme.accent, filled: true, action: commit)
                }
            }
            .padding(28).frame(width: 760)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(hex: "#0C0E16").opacity(0.94)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
        }
        .onAppear {
            cat = store.categories.first?.id
            if case .rename(let id) = mode, let n = store.node(id) { title = n.title; cat = n.categoryID }
            focus = true
        }
    }
    private var isRename: Bool { if case .rename = mode { return true } else { return false } }
    private func commit() {
        let t = title.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, let cat else { return }
        switch mode {
        case .create(let at):
            store.add(title: t, category: cat, at: at)
            store.quickAdd = nil
        case .rename(let id):
            store.mutate(id) { $0.title = t; $0.categoryID = cat }
            store.quickAdd = nil
        }
    }
}

struct FlowChips: View {
    @EnvironmentObject var store: Store
    @Binding var selected: UUID?
    var body: some View {
        FlowLayout(spacing: 9) {
            ForEach(store.categories) { c in
                Button { selected = c.id } label: {
                    HStack(spacing: 9) {
                        MiniPlanet(cat: c, size: 24)
                        Text(c.name).font(AG(14, selected == c.id ? .semibold : .regular)).lineLimit(1).fixedSize()
                    }
                    .padding(.leading, 10).padding(.trailing, 16).padding(.vertical, 8)
                    .background(Capsule().fill(selected == c.id ? c.color.opacity(0.22) : Color.white.opacity(0.05)))
                    .overlay(Capsule().stroke(selected == c.id ? (c.glyph == "x" ? Color.white : c.color) : Color.white.opacity(0.10), lineWidth: selected == c.id ? 1.5 : 1))
                    .foregroundStyle(Theme.ink)
                    .contentShape(Capsule())
                }.buttonStyle(.plain)
            }
        }
    }
}

// MARK: - History
struct HistoryPanel: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("HISTORY").font(AG(13, .bold)).tracking(3).foregroundStyle(Theme.ink)
                Spacer()
                Button { store.showHistory = false } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.dim).padding(6).contentShape(Rectangle()) }.buttonStyle(.plain)
            }.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 4)
            Text("Newest first. Drag one back onto the space to undo it.").font(AG(12)).foregroundStyle(Theme.dim).padding(.horizontal, 18).padding(.bottom, 12)
            if store.history.isEmpty {
                Spacer()
                Text("Nothing finished yet.").font(AG(13)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(groups, id: \.0) { day, items in
                            Text(day).font(MONO(10)).tracking(1.5).foregroundStyle(Theme.dim).padding(.top, 12).padding(.bottom, 4)
                            ForEach(items) { p in row(p) }
                        }
                    }.padding(.horizontal, 12).padding(.bottom, 20)
                }
            }
        }
        .frame(width: 320)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: "#0A0C14").opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
        .padding(.leading, 14).padding(.top, 76).padding(.bottom, 70)
    }

    private var groups: [(String, [Project])] {
        let cal = Calendar.current
        let f = DateFormatter(); f.dateFormat = "EEEE d MMM"
        var order: [String] = []; var dict: [String: [Project]] = [:]
        for p in store.history {
            let d = p.completedAt ?? Date()
            let key = cal.isDateInToday(d) ? "TODAY" : cal.isDateInYesterday(d) ? "YESTERDAY" : f.string(from: d).uppercased()
            if dict[key] == nil { order.append(key) }
            dict[key, default: []].append(p)
        }
        return order.map { ($0, dict[$0]!) }
    }

    private func row(_ p: Project) -> some View {
        let c = store.cat(p.categoryID)
        let tf = DateFormatter(); tf.dateFormat = "HH:mm"
        return HStack(spacing: 10) {
            MiniPlanet(cat: c, size: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title).font(AG(14, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text("\(c.name.uppercased())  ·  \(tf.string(from: p.completedAt ?? Date()))").font(MONO(9.5)).foregroundStyle(Theme.dim)
            }
            Spacer()
            Button { store.restore(p.id) } label: { Image(systemName: "arrow.uturn.backward").font(.system(size: 11, weight: .semibold)).padding(6).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(Theme.dim).help("Bring back to the canvas")
            Button { store.trashProject(p.id) } label: { Image(systemName: "trash").font(.system(size: 11)).padding(6).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(Theme.dim.opacity(0.7)).help("Move to Trash")
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
        .contentShape(Rectangle())
        .draggable("orbit-history:\(p.id.uuidString)")
        .onTapGesture { store.openID = p.id }
    }
}

// MARK: - Trash
struct TrashButton: View {
    @EnvironmentObject var store: Store
    @State private var hover = false
    var body: some View {
        Button {
            store.showTrash.toggle(); if store.showTrash { store.showHistory = false }
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: store.trash.isEmpty ? "trash" : "trash.fill").font(.system(size: 15))
                    .foregroundStyle(Color.white.opacity(hover || store.showTrash ? 0.75 : 0.30))
                    .frame(width: 40, height: 40).contentShape(Circle())
                if !store.trash.isEmpty {
                    Text("\(store.trash.count)").font(MONO(8.5, .bold)).foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 4).padding(.vertical, 1).background(Capsule().fill(Color.white.opacity(0.18))).offset(x: 2, y: 4)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Trash")
        .padding(.leading, 22).padding(.bottom, 20)
        .animation(.easeOut(duration: 0.2), value: hover)
    }
}

struct TrashPanel: View {
    @EnvironmentObject var store: Store
    @State private var confirmEmpty = false
    @State private var confirmItem: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("TRASH").font(AG(13, .bold)).tracking(3).foregroundStyle(Theme.ink)
                Spacer()
                if !store.trash.isEmpty {
                    Button("Empty") { confirmEmpty = true }.buttonStyle(.plain).font(AG(12, .semibold)).foregroundStyle(Color(hex: "#FF7A85")).padding(6)
                }
                Button { store.showTrash = false } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.dim).padding(6).contentShape(Rectangle()) }.buttonStyle(.plain)
            }.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 4)
            Text("Deleted things wait here until you empty the Trash.").font(AG(12)).foregroundStyle(Theme.dim).padding(.horizontal, 18).padding(.bottom, 12)
            if store.trash.isEmpty {
                Spacer(); Text("Trash is empty.").font(AG(13)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity); Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) { ForEach(store.trash) { row($0) } }.padding(.horizontal, 12).padding(.bottom, 20)
                }
            }
        }
        .frame(width: 320)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: "#0A0C14").opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
        .padding(.leading, 14).padding(.top, 76).padding(.bottom, 70)
        .confirmationDialog("Permanently delete everything in the Trash?", isPresented: $confirmEmpty) {
            Button("Delete forever", role: .destructive) { store.emptyTrash() }
        }
        .confirmationDialog("Delete this for good?", isPresented: Binding(get: { confirmItem != nil }, set: { if !$0 { confirmItem = nil } })) {
            Button("Delete forever", role: .destructive) {
                if let id = confirmItem, let it = store.trash.first(where: { $0.id == id }) { store.deleteForever(it) }
                confirmItem = nil
            }
        }
    }

    private func row(_ it: TrashItem) -> some View {
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .short
        return HStack(spacing: 10) {
            if let p = it.project { MiniPlanet(cat: store.cat(p.categoryID), size: 20) }
            else if let c = it.category { MiniPlanet(cat: c, size: 20) }
            VStack(alignment: .leading, spacing: 2) {
                Text(it.title).font(AG(14, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text("\(it.project != nil ? "PROJECT" : "CATEGORY")  ·  \(f.localizedString(for: it.deletedAt, relativeTo: Date()).uppercased())").font(MONO(9.5)).foregroundStyle(Theme.dim)
            }
            Spacer()
            Button { store.restoreFromTrash(it) } label: { Image(systemName: "arrow.uturn.backward").font(.system(size: 11, weight: .semibold)).padding(6).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(Theme.dim).help("Put back")
            Button { confirmItem = it.id } label: { Image(systemName: "xmark.bin").font(.system(size: 11)).padding(6).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(Theme.dim.opacity(0.7)).help("Delete forever")
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
    }
}

// MARK: - Category editor
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, w: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > maxW && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); w = max(w, x - spacing)
        }
        return CGSize(width: w, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}
