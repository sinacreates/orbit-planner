import SwiftUI

/// Developer-only: `ORBIT_DATA=/tmp/x Orbit --demo --selftest-backup` proves backup + restore round-trips, prints PASS/FAIL, quits.
enum DebugBackupTest {
    @MainActor static func run() {
        guard CommandLine.arguments.contains("--selftest-backup") else { return }
        let store = Store()
        var report = ""
        func check(_ name: String, _ ok: Bool) { report += (ok ? "PASS " : "FAIL ") + name + "\n" }
        do {
            // give it a pasted image so the folder is exercised
            let png = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])!
            let first = store.nodes[0].id
            store.addImageData(png, to: first)
            store.addText("remember me", to: first)
            let before = store.nodes.count, cats = store.categories.count
            let pastedBefore = (try? FileManager.default.contentsOfDirectory(atPath: Store.pastedDir.path).count) ?? 0
            let zip = FileManager.default.temporaryDirectory.appendingPathComponent("selftest.zip")
            try Backup.makeZip(to: zip, store: store)
            let sz = (try? zip.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            check("zip created (\(sz) bytes)", sz > 0)
            // wreck everything
            store.nodes.removeAll(); store.categories = [Category.fallback]; store.trash.removeAll()
            try? FileManager.default.removeItem(at: Store.pastedDir)
            store.saveNow()
            check("data wiped", store.nodes.isEmpty)
            let n = try Backup.applyZip(zip, store: store, confirm: false)
            check("restore returned \(before) projects", n == before)
            check("projects back", store.nodes.count == before)
            check("categories back", store.categories.count == cats)
            check("reference text back", store.node(first)?.inspo.contains { $0.note == "remember me" } == true)
            let pastedAfter = (try? FileManager.default.contentsOfDirectory(atPath: Store.pastedDir.path).count) ?? 0
            check("pasted image file back", pastedAfter == pastedBefore && pastedAfter > 0)
            check("safety copy written", ((try? FileManager.default.contentsOfDirectory(atPath: Backup.autoDir.path)) ?? []).contains { $0.hasPrefix("before-restore") })
            // trash, history and completion
            let count = store.nodes.count, second = store.nodes[1].id
            store.trashProject(second)
            check("moved to Trash", store.node(second) == nil && store.trash.count == 1)
            store.restoreFromTrash(store.trash[0])
            check("restored from Trash", store.node(second) != nil && store.nodes.count == count && store.trash.isEmpty)
            store.complete(second)
            check("moved to History", store.history.count == 1 && store.active.count == count - 1)
            store.restore(second)
            check("brought back from History", store.history.isEmpty && store.active.count == count)
            store.toggleStage(second, .references); store.toggleStage(second, .script)
            for st in [Stage.film, .edit, .post] { store.toggleStage(second, st) }
            check("finishing every stage queues it for History", store.pendingCompletion == second)
            store.mutate(second) { $0.script = "kept text" }; store.saveNow(); store.reload()
            check("script text survives a reload", store.node(second)?.script == "kept text")
        } catch { report += "FAIL error: \(error)\n" }
        try? report.write(toFile: "/tmp/orbit_selftest.txt", atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
}
