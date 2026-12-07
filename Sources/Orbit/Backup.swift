import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// One-file backup of EVERYTHING Orbit holds (projects, categories, trash, pasted screenshots, link previews) and a restore for it.
/// The file is a plain zip, so it stays tiny and can be opened anywhere. Files you only *referenced* (videos, photos on your Mac) are not copied.
@MainActor
enum Backup {
    /// Suggested place for backups.
    static let defaultDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Orbit Planner Backups", isDirectory: true)
    static var autoDir: URL {
        let u = Store.supportDir.appendingPathComponent("Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var lastBackup: Date? { UserDefaults.standard.object(forKey: "orbit.lastBackup") as? Date }

    struct Failure: LocalizedError { var errorDescription: String? }

    // MARK: zip
    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let err = Pipe(); p.standardError = err; p.standardOutput = Pipe()
        try p.run(); p.waitUntilExit()
        if p.terminationStatus != 0 {
            let msg = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw Failure(errorDescription: "Zip tool failed. \(msg)")
        }
    }

    static func makeZip(to dest: URL, store: Store) throws {
        store.saveNow()
        let fm = FileManager.default
        let stage = fm.temporaryDirectory.appendingPathComponent("orbit-backup-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        try fm.copyItem(at: Store.supportDir.appendingPathComponent("store.json"), to: stage.appendingPathComponent("store.json"))
        for d in ["Pasted", "Previews", "Logos"] {
            let src = Store.supportDir.appendingPathComponent(d)
            if fm.fileExists(atPath: src.path) { try fm.copyItem(at: src, to: stage.appendingPathComponent(d)) }
        }
        let manifest: [String: Any] = [
            "app": "Orbit", "format": 1, "createdAt": ISO8601DateFormatter().string(from: Date()),
            "projects": store.nodes.count, "categories": store.categories.count, "trash": store.trash.count,
        ]
        if let d = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted]) { try d.write(to: stage.appendingPathComponent("manifest.json")) }
        try? fm.removeItem(at: dest)
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try run("/usr/bin/ditto", ["-c", "-k", stage.path, dest.path])
    }

    private static func size(_ url: URL) -> String {
        let n = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }
    private static func stamp(_ f: String = "yyyy-MM-dd HH.mm") -> String { let d = DateFormatter(); d.dateFormat = f; return d.string(from: Date()) }

    // MARK: export
    static func export(store: Store) {
        let panel = NSSavePanel()
        panel.title = "Back up Orbit"
        panel.message = "One small file with everything in Orbit. Keep it somewhere safe."
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "Orbit Backup \(stamp()).zip"
        let fm = FileManager.default
        try? fm.createDirectory(at: defaultDir, withIntermediateDirectories: true)
        panel.directoryURL = fm.fileExists(atPath: defaultDir.path) ? defaultDir : fm.urls(for: .desktopDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try makeZip(to: url, store: store)
            UserDefaults.standard.set(Date(), forKey: "orbit.lastBackup")
            store.show(Toast(text: "Backed up · \(size(url)) · \(url.lastPathComponent)"), seconds: 7)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            store.objectWillChange.send()
        } catch { alert("Backup failed", error.localizedDescription) }
    }

    // MARK: restore
    static func restore(store: Store) {
        let panel = NSOpenPanel()
        panel.title = "Restore Orbit from a backup"
        panel.message = "Choose an Orbit backup (.zip)."
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = false
        if FileManager.default.fileExists(atPath: defaultDir.path) { panel.directoryURL = defaultDir }
        guard panel.runModal() == .OK, let zip = panel.url else { return }

        do {
            if let n = try applyZip(zip, store: store, confirm: true) {
                store.show(Toast(text: "Restored \(n) projects from the backup"), seconds: 7)
            }
        } catch { alert("Restore failed", error.localizedDescription) }
    }

    /// Replaces all data with the contents of a backup zip. Returns the number of projects, or nil if cancelled / not a backup.
    static func applyZip(_ zip: URL, store: Store, confirm: Bool) throws -> Int? {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("orbit-restore-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tmp) }
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        try run("/usr/bin/ditto", ["-x", "-k", zip.path, tmp.path])
        let storeFile = tmp.appendingPathComponent("store.json")
        guard let data = try? Data(contentsOf: storeFile), let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            if confirm { alert("That isn’t an Orbit backup", "store.json is missing or unreadable in this file. Nothing was changed.") }
            return nil
        }
        if confirm {
            let a = NSAlert()
            a.messageText = "Replace everything in Orbit with this backup?"
            a.informativeText = "It contains \(snap.nodes.count) projects. Your current data is saved first as a safety backup, so you can undo this."
            a.addButton(withTitle: "Restore"); a.addButton(withTitle: "Cancel")
            guard a.runModal() == .alertFirstButtonReturn else { return nil }
        }
        // safety copy of what is there now
        let safety = autoDir.appendingPathComponent("before-restore \(stamp("yyyy-MM-dd HH.mm.ss")).zip")
        try makeZip(to: safety, store: store)

        try? fm.removeItem(at: Store.supportDir.appendingPathComponent("store.json"))
        try fm.copyItem(at: storeFile, to: Store.supportDir.appendingPathComponent("store.json"))
        for d in ["Pasted", "Previews", "Logos"] {
            let dst = Store.supportDir.appendingPathComponent(d)
            try? fm.removeItem(at: dst)
            let src = tmp.appendingPathComponent(d)
            if fm.fileExists(atPath: src.path) { try fm.copyItem(at: src, to: dst) } else { try fm.createDirectory(at: dst, withIntermediateDirectories: true) }
        }
        store.reload()
        ImageCache.cache.removeAllObjects()
        return snap.nodes.count
    }

    // MARK: automatic safety net: one copy of the data per day, last 14 kept (in Application Support, next to the app's data)
    static func dailySnapshot() {
        let fm = FileManager.default
        let src = Store.supportDir.appendingPathComponent("store.json")
        guard fm.fileExists(atPath: src.path) else { return }
        let d = DateFormatter(); d.dateFormat = "yyyy-MM-dd"
        let dst = autoDir.appendingPathComponent("store-\(d.string(from: Date())).json")
        if !fm.fileExists(atPath: dst.path) { try? fm.copyItem(at: src, to: dst) }
        let all = ((try? fm.contentsOfDirectory(at: autoDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("store-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in all.dropFirst(14) { try? fm.removeItem(at: old) }
    }

    private static func alert(_ title: String, _ text: String) {
        let a = NSAlert(); a.messageText = title; a.informativeText = text; a.alertStyle = .warning; a.runModal()
    }
}

struct BackupMenu: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let last = Backup.lastBackup
        let stale = last == nil || Date().timeIntervalSince(last!) > 7 * 86400
        Menu {
            Button("Back up everything…") { Backup.export(store: store) }
            Button("Restore from a backup…") { Backup.restore(store: store) }
            Divider()
            Text(last.map { "Last backup: " + RelativeDateTimeFormatter().localizedString(for: $0, relativeTo: Date()) } ?? "No backup yet")
            Button("Show automatic daily copies") { NSWorkspace.shared.open(Backup.autoDir) }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "externaldrive").font(.system(size: 12, weight: .semibold))
                Text("Backup").font(AG(13, .semibold))
                if stale { Circle().fill(Color(hex: "#FFA21F")).frame(width: 6, height: 6) }
            }
            .padding(.horizontal, 13).padding(.vertical, 8)
            .foregroundStyle(Theme.ink)
            .background(Capsule().fill(Color.white.opacity(0.07)))
            .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help(stale ? "No backup in the last 7 days" : "Back up or restore everything")
    }
}
