import SwiftUI
import AppKit

/// For screenshots: `ORBIT_DATA=/tmp/x Orbit --demo --snapshot <folder>` saves pictures of the main screens and quits.
@MainActor
enum Snapshots {
    static func runIfAsked() async {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--snapshot"), i + 1 < a.count,
              ProcessInfo.processInfo.environment["ORBIT_DATA"] != nil else { return }   // sample data only
        let dir = a[i + 1]
        let store = Store()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: RootView().environmentObject(store).frame(width: 1440, height: 900))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        func shot(_ name: String) async {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard let view = window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { print("no picture"); return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
        await shot("space")
        if let first = store.active.first {
            store.mutate(first.id) { p in
                p.script = "What year one taught me\n\nHook: I almost quit in month four.\n\nThree things I’d do differently: charge more, post before I feel ready, and talk to people every week."
                p.inspo = [InspoItem(kind: .text, title: "Opening shot", note: "At the desk after work, laptop open, talking straight to camera."),
                           InspoItem(kind: .text, title: "Reuse it", note: "Cut each lesson into its own Reel and one thread.")]
            }
            store.openID = first.id
            await shot("project")
        }
        exit(0)
    }
}
