import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LinkPresentation
import QuickLookThumbnailing

// MARK: - Adding references (drop / paste)
extension Store {
    private func exists(_ pid: UUID, url: String? = nil, path: String? = nil) -> Bool {
        guard let p = node(pid) else { return false }
        return p.inspo.contains { ($0.url != nil && $0.url == url) || ($0.path != nil && $0.path == path) }
    }

    func addFile(_ url: URL, to pid: UUID) {
        guard !exists(pid, path: url.path) else { return }
        let item = InspoItem(kind: .file, path: url.path, title: url.lastPathComponent)
        mutate(pid) { $0.inspo.insert(item, at: 0); $0.workedAt = Date(); $0.workedStage = .references }
    }

    func addLink(_ url: URL, to pid: UUID) {
        guard !exists(pid, url: url.absoluteString) else { return }
        let item = InspoItem(kind: .link, url: url.absoluteString, title: url.host ?? url.absoluteString)
        mutate(pid) { $0.inspo.insert(item, at: 0); $0.workedAt = Date(); $0.workedStage = .references }
        loadingPreviews.insert(item.id)
        Task { [weak self] in
            let meta = await LinkMeta.fetch(url)
            guard let self else { return }
            var fileName: String? = nil
            if let data = meta.imageData {
                let n = "\(item.id.uuidString).jpg"
                try? data.write(to: Store.previewsDir.appendingPathComponent(n))
                fileName = n
            }
            self.mutate(pid) { p in
                if let i = p.inspo.firstIndex(where: { $0.id == item.id }) {
                    if let t = meta.title, !t.isEmpty { p.inspo[i].title = t }
                    p.inspo[i].preview = fileName
                }
            }
            self.loadingPreviews.remove(item.id)
        }
    }

    func addText(_ text: String, to pid: UUID) {
        let first = text.split(separator: "\n").first.map(String.init) ?? text
        let item = InspoItem(kind: .text, title: String(first.prefix(70)), note: text)
        mutate(pid) { $0.inspo.insert(item, at: 0); $0.workedAt = Date(); $0.workedStage = .references }
    }

    /// Pasted / dragged image bytes with no file on disk: the only thing we have to save.
    func addImageData(_ data: Data, to pid: UUID) {
        guard let rep = NSBitmapImageRep(data: data), let png = rep.representation(using: .png, properties: [:]) else { return }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = Store.pastedDir.appendingPathComponent("Pasted image \(fmt.string(from: Date())) \(Int.random(in: 100...999)).png")
        try? png.write(to: url)
        addFile(url, to: pid)
    }

    private func addString(_ s: String, to pid: UUID) {
        let lines = s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let urls = lines.compactMap { l -> URL? in
            guard let u = URL(string: l), let sc = u.scheme?.lowercased(), (sc == "http" || sc == "https"), u.host != nil else { return nil }
            return u
        }
        if !urls.isEmpty && urls.count == lines.count { urls.forEach { addLink($0, to: pid) } }
        else if !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { addText(s, to: pid) }
    }

    @discardableResult
    func ingestPasteboard(_ pb: NSPasteboard, to pid: UUID) -> Bool {
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            urls.forEach { addFile($0, to: pid) }
            return true
        }
        if let s = pb.string(forType: .string), !s.isEmpty {
            addString(s, to: pid)
            return true
        }
        if let d = pb.data(forType: .png) ?? pb.data(forType: .tiff) {
            addImageData(d, to: pid)
            return true
        }
        return false
    }

    func ingest(providers: [NSItemProvider], to pid: UUID) -> Bool {
        var handled = false
        for p in providers {
            if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                p.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                    var url: URL?
                    if let d = item as? Data { url = URL(dataRepresentation: d, relativeTo: nil) } else if let u = item as? URL { url = u }
                    if let url { Task { @MainActor in self.addFile(url, to: pid) } }
                }
            } else if p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                handled = true
                p.loadItem(forTypeIdentifier: UTType.url.identifier) { item, _ in
                    var url: URL?
                    if let d = item as? Data { url = URL(dataRepresentation: d, relativeTo: nil) } else if let u = item as? URL { url = u }
                    if let url { Task { @MainActor in self.addLink(url, to: pid) } }
                }
            } else if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                handled = true
                p.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    if let data { Task { @MainActor in self.addImageData(data, to: pid) } }
                }
            } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                handled = true
                p.loadObject(ofClass: NSString.self) { obj, _ in
                    if let s = obj as? String { Task { @MainActor in self.addString(s, to: pid) } }
                }
            }
        }
        return handled
    }
}

// MARK: - Link previews
enum LinkMeta {
    struct Result { var title: String?; var imageData: Data? }

    static let ua = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    static func fetch(_ url: URL) async -> Result {
        let host = (url.host ?? "").lowercased()
        let ext = url.pathExtension.lowercased()
        if ["jpg", "jpeg", "png", "gif", "webp", "heic"].contains(ext), let d = await download(url) {
            return Result(title: url.lastPathComponent, imageData: jpeg(d))
        }
        if let vid = youtubeID(url) {
            var title: String?
            if let o = URL(string: "https://www.youtube.com/oembed?format=json&url=" + url.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!),
               let d = await download(o), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                title = j["title"] as? String
            }
            var img: Data? = nil
            for q in ["maxresdefault", "hqdefault"] {
                if let u = URL(string: "https://i.ytimg.com/vi/\(vid)/\(q).jpg"), let d = await download(u), d.count > 4000 { img = d; break }
            }
            return Result(title: title, imageData: img.flatMap(jpeg))
        }
        if host.contains("tiktok.com"),
           let o = URL(string: "https://www.tiktok.com/oembed?url=" + url.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!),
           let d = await download(o), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            var img: Data? = nil
            if let t = j["thumbnail_url"] as? String, let tu = URL(string: t) { img = await download(tu) }
            return Result(title: j["title"] as? String, imageData: img.flatMap(jpeg))
        }
        return await viaLinkPresentation(url)
    }

    @MainActor
    private static func viaLinkPresentation(_ url: URL) async -> Result {
        let lp = LPMetadataProvider()
        lp.timeout = 12
        guard let md = try? await lp.startFetchingMetadata(for: url) else { return Result() }
        var img: Data? = nil
        for prov in [md.imageProvider, md.iconProvider].compactMap({ $0 }) {
            if let ns = await loadImage(prov), let d = jpeg(ns.tiffRepresentation ?? Data()) { img = d; break }
        }
        return Result(title: md.title, imageData: img)
    }

    private static func loadImage(_ p: NSItemProvider) async -> NSImage? {
        await withCheckedContinuation { c in
            p.loadObject(ofClass: NSImage.self) { obj, _ in c.resume(returning: obj as? NSImage) }
        }
    }

    static func download(_ url: URL) async -> Data? {
        var r = URLRequest(url: url); r.timeoutInterval = 12
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        guard let (d, resp) = try? await URLSession.shared.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return d
    }

    static func jpeg(_ d: Data) -> Data? {
        guard !d.isEmpty, let rep = NSBitmapImageRep(data: d) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85])
    }

    static func youtubeID(_ url: URL) -> String? {
        let h = (url.host ?? "").lowercased()
        if h.contains("youtu.be") { return url.pathComponents.dropFirst().first }
        if h.contains("youtube.com") {
            if let v = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value { return v }
            let c = url.pathComponents
            if let i = c.firstIndex(where: { $0 == "shorts" || $0 == "embed" || $0 == "live" }), i + 1 < c.count { return c[i + 1] }
        }
        return nil
    }
}

// MARK: - Image cache for cards
@MainActor
enum ImageCache {
    static let cache = NSCache<NSString, NSImage>()
    static func preview(_ name: String) -> NSImage? {
        if let i = cache.object(forKey: name as NSString) { return i }
        guard let i = NSImage(contentsOf: Store.previewsDir.appendingPathComponent(name)) else { return nil }
        cache.setObject(i, forKey: name as NSString)
        return i
    }
    static func thumb(path: String) async -> NSImage? {
        if let i = cache.object(forKey: path as NSString) { return i }
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 360, height: 270), scale: 2, representationTypes: .all)
        var img: NSImage?
        if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { img = rep.nsImage }
        if img == nil { img = NSWorkspace.shared.icon(forFile: path) }
        if let img { cache.setObject(img, forKey: path as NSString) }
        return img
    }
}
