import SwiftUI
import AppKit

struct ProjectView: View {
    let id: UUID
    @EnvironmentObject var store: Store
    @State private var focus: Panel?

    enum Panel { case refs, script, tasks }

    private var p: Project { store.node(id) ?? .placeholder }
    private var cat: Category { store.cat(p.categoryID) }

    var body: some View {
        let c = cat.color
        ZStack {
            Theme.bg
            RadialGradient(colors: [c.opacity(0.20), .clear], center: .init(x: 0.12, y: 0.05), startRadius: 0, endRadius: 760)
            RadialGradient(colors: [c.opacity(0.10), .clear], center: .init(x: 0.95, y: 1.0), startRadius: 0, endRadius: 600)
            TimelineView(.animation(minimumInterval: 1.0 / 8.0)) { tl in
                SpaceBackground(t: tl.date.timeIntervalSinceReferenceDate, pan: .zero, center: CGPoint(x: 700, y: 450), scale: 1, style: .main).opacity(0.55)
            }
            VStack(spacing: 0) {
                header(c)
                stageBar(c).padding(.top, 14)
                GeometryReader { g in
                    let weights = widths()
                    let total = g.size.width - 48 - 32
                    let sum = weights.reduce(0, +)
                    HStack(alignment: .top, spacing: 16) {
                        InspoPanel(pid: id, tint: c, focused: focus == .refs)
                            .frame(width: total * weights[0] / sum)
                        ScriptPanel(pid: id, tint: c, focused: focus == .script)
                            .frame(width: total * weights[1] / sum)
                        TasksPanel(pid: id, tint: c, focused: focus == .tasks)
                            .frame(width: total * weights[2] / sum)
                    }
                    .padding(.horizontal, 24)
                    .animation(.spring(response: 0.5, dampingFraction: 0.86), value: focus)
                }
                .padding(.top, 16).padding(.bottom, 22)
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
        .onChange(of: focus) { _, f in
            if let f { store.touch(id, f == .refs ? .references : f == .script ? .script : .film) }
        }
    }

    private func widths() -> [CGFloat] {
        switch focus {
        case .refs: return [2.2, 1.0, 0.8]
        case .script: return [0.9, 2.2, 0.8]
        case .tasks: return [0.9, 1.0, 1.6]
        case nil: return [1.2, 1.25, 0.8]
        }
    }

    // MARK: header
    private func header(_ c: Color) -> some View {
        HStack(spacing: 14) {
            Button { withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { store.openID = nil } } label: {
                HStack(spacing: 8) { Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)); Text("Orbit").font(AG(16, .bold)).tracking(1) }
                    .foregroundStyle(Theme.ink).padding(.horizontal, 20).padding(.vertical, 13)
                    .background(Capsule().fill(Color.white.opacity(0.09)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .contentShape(Capsule())
            }.buttonStyle(.plain).help("Back to the space  (esc)")
            .padding(.leading, 72)

            Circle().fill(c).frame(width: 12, height: 12).shadow(color: c, radius: 8)
            TextField("Untitled", text: Binding(get: { p.title }, set: { v in store.mutate(id) { $0.title = v } }))
                .textFieldStyle(.plain).font(AG(30, .bold)).foregroundStyle(Theme.ink)

            Menu {
                ForEach(store.categories) { k in Button(k.name) { store.mutate(id) { $0.categoryID = k.id } } }
            } label: {
                Text(cat.name.uppercased()).font(MONO(10, .bold)).tracking(1.5).foregroundStyle(c)
                    .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().stroke(c.opacity(0.6), lineWidth: 1))
            }.menuStyle(.button).buttonStyle(.plain).fixedSize()

            Menu {
                Button("No date") { store.mutate(id) { $0.due = nil } }
                ForEach(0..<7, id: \.self) { i in
                    let d = Calendar.current.date(byAdding: .day, value: i, to: Calendar.current.startOfDay(for: Date()))!
                    Button(i == 0 ? "Today" : i == 1 ? "Tomorrow" : { let f = DateFormatter(); f.dateFormat = "EEEE d"; return f.string(from: d) }()) {
                        store.mutate(id) { $0.due = d }
                    }
                }
            } label: {
                let dl = dueLabel(p.due)
                HStack(spacing: 5) { Image(systemName: "calendar").font(.system(size: 10)); Text(dl?.text ?? "SET DAY").font(MONO(10, .bold)).tracking(1.3) }
                    .foregroundStyle(dl?.tone == .urgent ? Color(hex: "#FF6B76") : dl?.tone == .soon ? Color(hex: "#FFB84D") : Theme.dim)
                    .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
            }.menuStyle(.button).buttonStyle(.plain).fixedSize()

            Spacer()
            GlassButton(icon: "checkmark.circle", title: "Done → History", tint: c, filled: p.progress == 1) { store.complete(id) }
        }
        .padding(.trailing, 24).padding(.top, 16)
    }

    // MARK: stage bar
    private func stageBar(_ c: Color) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(Stage.allCases.enumerated()), id: \.offset) { i, st in
                let f = fill(st)
                HStack(spacing: 2) {
                    // the ring ticks the stage off (references/script by hand, film/edit/post = all their boxes)
                    Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { store.toggleStage(id, st) } } label: {
                        ZStack {
                            Circle().stroke(Color.white.opacity(0.22), lineWidth: 1.5)
                            Circle().trim(from: 0, to: f).stroke(c, style: StrokeStyle(lineWidth: 2.4, lineCap: .round)).rotationEffect(.degrees(-90))
                            if f >= 1 { Circle().fill(c); Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.black) }
                        }
                        .frame(width: 20, height: 20)
                        .frame(width: 34, height: 34).contentShape(Circle())
                    }
                    .buttonStyle(.plain).help(f >= 1 ? "Untick \(st.title)" : "Tick \(st.title) off")
                    Button { withAnimation { focus = focus == panel(st) ? nil : panel(st) } } label: {
                        HStack(spacing: 8) {
                            Text(st.number).font(MONO(10, .bold)).foregroundStyle(c)
                            Text(st.title.uppercased()).font(AG(12, .semibold)).tracking(2).foregroundStyle(f >= 1 ? Theme.ink : Theme.ink.opacity(0.75))
                        }
                        .padding(.trailing, 14).padding(.vertical, 9).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                .background(Capsule().fill(focus == panel(st) ? c.opacity(0.16) : Color.clear))
                if i < Stage.allCases.count - 1 {
                    Rectangle().fill(LinearGradient(colors: [c.opacity(0.5), c.opacity(0.1)], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 1).frame(maxWidth: 46)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 24)
    }
    private func panel(_ s: Stage) -> Panel { s == .references ? .refs : s == .script ? .script : .tasks }
    private func fill(_ s: Stage) -> Double {
        switch s {
        case .references: return p.refsDone ? 1 : (p.inspo.isEmpty ? 0 : 0.35)
        case .script: return p.scriptDone ? 1 : (p.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 0.35)
        default:
            let t = p.tasks.filter { $0.stage == s }
            return t.isEmpty ? 0 : Double(t.filter(\.done).count) / Double(t.count)
        }
    }
}

// MARK: - Script panel
struct ScriptPanel: View {
    let pid: UUID
    let tint: Color
    var focused: Bool
    @EnvironmentObject var store: Store

    private var text: String { store.node(pid)?.script ?? "" }
    private var words: Int { text.split { $0.isWhitespace || $0.isNewline }.count }

    var body: some View {
        HUDPanel(number: "02", title: "Script", tint: tint, focused: focused, trailing: {
            Text("\(words) words").font(MONO(10.5)).foregroundStyle(Theme.dim)
        }) {
            TextEditor(text: Binding(get: { text }, set: { v in
                store.mutate(pid) { $0.script = v; $0.workedAt = Date(); $0.workedStage = .script }
            }))
            .font(.system(size: 15))
            .lineSpacing(5)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 13).padding(.bottom, 12)
        }
    }
}

// MARK: - Tasks panel
struct TasksPanel: View {
    let pid: UUID
    let tint: Color
    var focused: Bool
    @EnvironmentObject var store: Store

    private var tasks: [TaskItem] { store.node(pid)?.tasks ?? [] }

    var body: some View {
        HUDPanel(number: "03–05", title: "Do it", tint: tint, focused: focused, trailing: {
            let d = tasks.filter(\.done).count
            Text("\(d)/\(tasks.count)").font(MONO(11)).foregroundStyle(Theme.dim)
        }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach([Stage.film, .edit, .post]) { st in section(st) }
                    Text("Check every box and the project drops into History. Nothing is deleted.")
                        .font(AG(11.5, .light)).foregroundStyle(Theme.dim).padding(.top, 4)
                }.padding(.horizontal, 18).padding(.bottom, 18)
            }
        }
    }

    @ViewBuilder private func section(_ st: Stage) -> some View {
        let list = tasks.filter { $0.stage == st }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(st.number).font(MONO(10, .bold)).foregroundStyle(tint)
                Text(st.title.uppercased()).font(AG(12, .bold)).tracking(2.5).foregroundStyle(Theme.ink)
                Spacer()
                Text("\(list.filter(\.done).count)/\(list.count)").font(MONO(10)).foregroundStyle(Theme.dim)
            }
            ForEach(list) { t in TaskRow(pid: pid, task: t, tint: tint) }
            AddTask(pid: pid, stage: st, tint: tint)
        }
    }
}

struct TaskRow: View {
    let pid: UUID
    let task: TaskItem
    let tint: Color
    @EnvironmentObject var store: Store
    @State private var hover = false

    var body: some View {
        HStack(spacing: 11) {
            Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { store.toggleTask(pid, task.id) } } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(task.done ? tint : Color.white.opacity(0.3), lineWidth: 1.5)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(task.done ? tint : .clear))
                        .frame(width: 20, height: 20)
                    if task.done { Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.black) }
                }.frame(width: 32, height: 32).contentShape(Rectangle())
            }.buttonStyle(.plain)
            TextField("", text: Binding(get: { task.text }, set: { v in store.mutate(pid) { p in if let i = p.tasks.firstIndex(where: { $0.id == task.id }) { p.tasks[i].text = v } } }))
                .textFieldStyle(.plain).font(AG(14)).strikethrough(task.done).foregroundStyle(task.done ? Theme.dim : Theme.ink)
            if hover {
                Button { store.mutate(pid) { $0.tasks.removeAll { $0.id == task.id } }; store.evaluateCompletion(pid) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.dim)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(task.done ? 0.025 : 0.055)))
        .onHover { hover = $0 }
    }
}

struct AddTask: View {
    let pid: UUID
    let stage: Stage
    let tint: Color
    @EnvironmentObject var store: Store
    @State private var text = ""
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(tint.opacity(0.8))
            TextField("Add a box for this script…", text: $text).textFieldStyle(.plain).font(AG(13)).onSubmit {
                let t = text.trimmingCharacters(in: .whitespaces)
                guard !t.isEmpty else { return }
                store.mutate(pid) { $0.tasks.append(TaskItem(stage: stage, text: t)) }
                text = ""
                store.evaluateCompletion(pid)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
    }
}
