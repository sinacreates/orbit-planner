import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct HUDPanel<Content: View, Trailing: View>: View {
    let number: String
    let title: String
    let tint: Color
    var focused = false
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(number).font(MONO(10, .bold)).foregroundStyle(tint)
                Text(title.uppercased()).font(AG(12.5, .bold)).tracking(3).foregroundStyle(Theme.ink)
                Spacer()
                trailing
            }
            .padding(.horizontal, 18).padding(.top, 15).padding(.bottom, 10)
            content
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: "#0B0D15").opacity(0.78)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(tint.opacity(focused ? 0.65 : 0.20), lineWidth: 1))
        .overlay(Brackets(len: 14).stroke(tint.opacity(focused ? 0.95 : 0.55), lineWidth: 1.4).padding(7))
    }
}

struct InspoPanel: View {
    let pid: UUID
    let tint: Color
    var focused: Bool
    @EnvironmentObject var store: Store
    @State private var dropping = false
    @State private var linkText = ""
    @State private var noteFor: UUID?

    private var items: [InspoItem] { store.node(pid)?.inspo ?? [] }

    var body: some View {
        HUDPanel(number: "01", title: "References", tint: tint, focused: focused, trailing: {
            Text("\(items.count)").font(MONO(11)).foregroundStyle(Theme.dim)
        }) {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "link").font(.system(size: 12)).foregroundStyle(Theme.dim)
                    TextField("Paste a link and press return — or just ⌘V / drop anything here", text: $linkText)
                        .textFieldStyle(.plain).font(AG(13)).onSubmit(submitLink)
                    if !linkText.isEmpty { Button("Add", action: submitLink).buttonStyle(.plain).font(AG(12, .semibold)).foregroundStyle(tint) }
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.05)))
                .padding(.horizontal, 16)

                ZStack {
                    if items.isEmpty { emptyState } else {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 168, maximum: 260), spacing: 12)], spacing: 12) {
                                ForEach(items) { it in
                                    InspoCard(pid: pid, item: it, tint: tint, noteOpen: Binding(get: { noteFor == it.id }, set: { noteFor = $0 ? it.id : nil }))
                                }
                            }.padding(.horizontal, 16).padding(.bottom, 16)
                        }
                    }
                    if dropping {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(tint, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                            .background(tint.opacity(0.10)).padding(10).allowsHitTesting(false)
                        Text("Drop to add").font(AG(18, .semibold)).foregroundStyle(tint).allowsHitTesting(false)
                    }
                }
            }
        }
        .onDrop(of: [.fileURL, .url, .image, .plainText], isTargeted: $dropping) { providers in
            store.ingest(providers: providers, to: pid)
        }
        .onAppear { PasteRouter.shared.install(store: store) }
        .onChange(of: pid) { _, _ in PasteRouter.shared.pid = pid }
        .task { PasteRouter.shared.pid = pid }
        .onDisappear { PasteRouter.shared.pid = nil }
    }

    private func submitLink() {
        let t = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var u = URL(string: t)
        if u?.scheme == nil { u = URL(string: "https://" + t) }
        if let u, u.host != nil { store.addLink(u, to: pid) } else { store.addText(t, to: pid) }
        linkText = ""
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles.rectangle.stack").font(.system(size: 30, weight: .light)).foregroundStyle(tint.opacity(0.8))
            Text("Your inspo lives here").font(AG(18, .semibold)).foregroundStyle(Theme.ink)
            Text("Paste a YouTube, TikTok, Instagram or X link.\nDrop a screenshot, photo, poster or video file.\nFiles stay where they are — this only points to them.")
                .font(AG(13)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).lineSpacing(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }
}

/// Handles ⌘V for the open project unless the user is typing in a text field.
@MainActor
final class PasteRouter {
    static let shared = PasteRouter()
    var pid: UUID?
    private var monitor: Any?
    func install(store: Store) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            MainActor.assumeIsolated {
                guard let self, let pid = self.pid else { return e }
                guard e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, e.charactersIgnoringModifiers == "v" else { return e }
                if NSApp.keyWindow?.firstResponder is NSText { return e }   // typing somewhere: normal paste
                if store.ingestPasteboard(.general, to: pid) { return nil }
                return e
            }
        }
    }
}

struct InspoCard: View {
    let pid: UUID
    let item: InspoItem
    let tint: Color
    @Binding var noteOpen: Bool
    @EnvironmentObject var store: Store
    @State private var img: NSImage?
    @State private var hover = false
    @State private var noteDraft = ""

    private var missing: Bool { item.kind == .file && !FileManager.default.fileExists(atPath: item.path ?? "") }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Rectangle().fill(Color.white.opacity(0.05))
                if let img {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: item.kind == .file && !isImage ? .fit : .fill)
                } else if item.kind == .text {
                    Text(item.note).font(.system(size: 12, design: .serif)).foregroundStyle(Theme.ink.opacity(0.8)).padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else if store.loadingPreviews.contains(item.id) {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: item.kind == .link ? "link" : "doc").font(.system(size: 22, weight: .light)).foregroundStyle(Theme.dim)
                }
                if missing { Text("FILE MOVED").font(MONO(9, .bold)).padding(5).background(Color.red.opacity(0.8)).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 4)) }
            }
            .frame(height: 118).clipped()

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(AG(12.5, .semibold)).foregroundStyle(Theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(badge).font(MONO(8.5, .bold)).tracking(1).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 3).fill(tint.opacity(0.22))).foregroundStyle(tint)
                    Text(sub).font(MONO(9)).foregroundStyle(Theme.dim).lineLimit(1)
                }
                if !item.note.isEmpty && item.kind != .text {
                    Text(item.note).font(AG(11.5, .light)).italic().foregroundStyle(Theme.ink.opacity(0.7)).lineLimit(3)
                }
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(hover ? 0.09 : 0.055)))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(hover ? 0.22 : 0.08), lineWidth: 1))
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { open() }
        .onTapGesture { reveal() }
        .popover(isPresented: $noteOpen) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Why is this here?").font(AG(13, .semibold))
                TextEditor(text: $noteDraft).font(AG(13)).frame(width: 260, height: 90)
                HStack { Spacer(); Button("Save") { store.mutate(pid) { p in if let i = p.inspo.firstIndex(where: { $0.id == item.id }) { p.inspo[i].note = noteDraft } }; noteOpen = false }.keyboardShortcut(.defaultAction) }
            }.padding(14).onAppear { noteDraft = item.note }
        }
        .contextMenu {
            Button("Open") { open() }
            if item.kind == .file { Button("Show in Finder") { reveal() } }
            Button("Add a note…") { noteOpen = true }
            if let p = item.path { Button("Copy file path") { copy(p) } }
            if let u = item.url { Button("Copy web address") { copy(u) } }
            Divider()
            Button("Remove", role: .destructive) { store.mutate(pid) { $0.inspo.removeAll { $0.id == item.id } } }
        }
        .task(id: item.preview) { await loadImage() }
        .help(item.kind == .file ? "Click: show in Finder · Double-click: open" : "Click: open link")
    }

    private var isImage: Bool {
        guard let p = item.path else { return false }
        return UTType(filenameExtension: URL(fileURLWithPath: p).pathExtension)?.conforms(to: .image) ?? false
    }
    private var badge: String {
        switch item.kind {
        case .text: return "TEXT"
        case .file:
            let e = URL(fileURLWithPath: item.path ?? "").pathExtension.uppercased()
            return isImage ? "IMAGE" : (e.isEmpty ? "FILE" : e)
        case .link:
            let h = (URL(string: item.url ?? "")?.host ?? "").lowercased()
            if h.contains("youtu") { return "YOUTUBE" }
            if h.contains("tiktok") { return "TIKTOK" }
            if h.contains("instagram") { return "INSTAGRAM" }
            if h == "x.com" || h.contains("twitter") { return "X" }
            return "LINK"
        }
    }
    private var sub: String {
        switch item.kind {
        case .link: return (URL(string: item.url ?? "")?.host ?? "").replacingOccurrences(of: "www.", with: "")
        case .file: return URL(fileURLWithPath: item.path ?? "").deletingLastPathComponent().lastPathComponent
        case .text: return ""
        }
    }
    private func loadImage() async {
        if item.kind == .file, let p = item.path { img = await ImageCache.thumb(path: p) }
        else if item.kind == .link, let n = item.preview { img = ImageCache.preview(n) }
    }
    private func open() {
        if let u = item.url, let url = URL(string: u) { NSWorkspace.shared.open(url) }
        else if let p = item.path { NSWorkspace.shared.open(URL(fileURLWithPath: p)) }
    }
    private func reveal() {
        if let p = item.path { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
        else if let u = item.url, let url = URL(string: u) { NSWorkspace.shared.open(url) }
        else { noteOpen = true }
    }
    private func copy(_ s: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string) }
}
