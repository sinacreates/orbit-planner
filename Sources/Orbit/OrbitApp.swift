import SwiftUI

@main
struct OrbitApp: App {
    @StateObject private var store = Store()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        if CommandLine.arguments.contains("--snapshot") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { Task { await Snapshots.runIfAsked() } } }
        if CommandLine.arguments.contains("--selftest-backup") { DispatchQueue.main.async { DebugBackupTest.run() } }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .frame(minWidth: 1120, minHeight: 740)
                .onAppear { NSApp.activate(ignoringOtherApps: true) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Project") { store.openID = nil; store.quickAdd = .create(at: nil) }.keyboardShortcut("n")
            }
            CommandGroup(after: .newItem) {
                Button("Back Up Orbit…") { Backup.export(store: store) }.keyboardShortcut("b", modifiers: [.command, .shift])
                Button("Restore from Backup…") { Backup.restore(store: store) }
            }
            CommandGroup(after: .sidebar) {
                Button("Toggle History") { store.showHistory.toggle() }.keyboardShortcut("y")
                Button("Recentre Space") { store.recenterTick += 1 }.keyboardShortcut("0", modifiers: [.command, .option])
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        ZStack {
            Theme.bg
            if let id = store.openID, store.node(id) != nil {
                ProjectView(id: id)
            } else {
                CanvasView().transition(.opacity)
            }
            if let t = store.toast {
                VStack {
                    Spacer()
                    HStack(spacing: 14) {
                        Text(t.text).font(AG(13.5, .semibold)).foregroundStyle(Theme.ink)
                        if let a = t.actionTitle {
                            Button(a) { t.action?(); }.buttonStyle(.plain).font(AG(13.5, .bold)).foregroundStyle(Theme.accent)
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Capsule().fill(Color(hex: "#151826")))
                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 20, y: 8)
                    .padding(.bottom, 74)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            Button("") { store.back() }.keyboardShortcut(.escape, modifiers: []).opacity(0).frame(width: 0, height: 0)
        }
        .background(WindowConfig())
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: store.openID)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: store.toast?.id)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }
}

/// Lets the content run under the title bar so there is no black strip at the top.
struct WindowConfig: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            w.styleMask.insert(.fullSizeContentView)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.backgroundColor = NSColor(Theme.bg)
        }
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {}
}
