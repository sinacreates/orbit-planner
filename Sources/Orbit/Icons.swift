import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Custom logos
/// A category can have its own picture (drop a PNG/JPG/etc. from the Mac onto it). The picture is resized once and stored
/// in the app's Logos folder, so it travels with backups and survives restores.
enum Logos {
    static let cache = NSCache<NSString, NSImage>()

    static func image(_ file: String) -> NSImage? {
        if let i = cache.object(forKey: file as NSString) { return i }
        guard let i = NSImage(contentsOf: Store.logosDir.appendingPathComponent(file)) else { return nil }
        cache.setObject(i, forKey: file as NSString)
        return i
    }

    /// Shrinks the picture to at most 512 px and returns PNG bytes, or nil if the data is not an image.
    static func normalizedPNG(_ data: Data) -> Data? {
        guard let src = NSImage(data: data), src.size.width > 0, src.size.height > 0 else { return nil }
        let maxSide: CGFloat = 512
        let k = min(1, maxSide / max(src.size.width, src.size.height))
        let w = max(1, Int((src.size.width * k).rounded())), h = max(1, Int((src.size.height * k).rounded()))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        src.draw(in: NSRect(x: 0, y: 0, width: w, height: h), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

// MARK: - Icon generator
/// Makes an icon from a category's name, for categories without a brand logo.
/// "Dog Walkers" → a big pixel dog, "Car Dealership" → a retro DeLorean, "Coffee" → a cup. Only whole words count, so "card" is not a car.
/// A dropped picture always wins over the generated icon.
enum IconKind {
    case pixel(NSImage)
    case symbol(String)
}

enum IconGenerator {
    static let rules: [(words: [String], icon: IconKind)] = [
        (["dog", "dogs", "puppy", "puppies", "pet", "pets", "paw", "paws", "vet", "kennel", "doggy"], .pixel(PetSprites.dogImage)),
        (["cat", "cats", "kitten", "kitty"], .pixel(PetSprites.catImage)),
        (["car", "cars", "dealer", "dealers", "dealership", "dealerships", "auto", "autos", "garage", "motor", "motors", "vehicle", "vehicles"], .pixel(PetSprites.deloreanImage)),
        (["house", "houses", "home", "homes", "property", "realty", "rent", "rentals", "interior"], .symbol("house.fill")),
        (["coffee", "cafe", "café", "bakery", "tea", "bakes"], .symbol("cup.and.saucer.fill")),
        (["food", "recipe", "recipes", "kitchen", "restaurant", "eat", "cooking", "chef"], .symbol("fork.knife")),
        (["gym", "fitness", "workout", "workouts", "train", "training", "lift", "run", "running"], .symbol("dumbbell.fill")),
        (["music", "band", "song", "songs", "audio", "album", "beats", "studio"], .symbol("music.note")),
        (["video", "videos", "film", "movie", "movies", "edit", "edits", "shoot", "reel", "reels"], .symbol("film.fill")),
        (["photo", "photos", "camera", "photography", "pics", "portrait", "portraits"], .symbol("camera.fill")),
        (["book", "books", "write", "writing", "blog", "script", "scripts", "story", "stories", "novel", "newsletter"], .symbol("book.fill")),
        (["travel", "trip", "trips", "flight", "flights", "holiday", "holidays", "vacation"], .symbol("airplane")),
        (["code", "coding", "app", "apps", "dev", "software", "web", "website", "websites", "saas", "tech"], .symbol("chevron.left.forwardslash.chevron.right")),
        (["shop", "shops", "store", "shopify", "sale", "sales", "retail", "merch", "ecommerce", "products"], .symbol("bag.fill")),
        (["money", "invoice", "invoices", "finance", "tax", "taxes", "bank", "budget", "cash", "accounts"], .symbol("banknote.fill")),
        (["health", "doctor", "doctors", "clinic", "medical", "dentist", "pharmacy", "hospital"], .symbol("cross.case.fill")),
        (["garden", "gardens", "plant", "plants", "tree", "trees", "nature", "farm", "eco"], .symbol("leaf.fill")),
        (["game", "games", "gaming", "gamer", "play", "esports"], .symbol("gamecontroller.fill")),
        (["podcast", "podcasts", "mic", "voice", "interview", "interviews", "talk", "talks"], .symbol("mic.fill")),
        (["design", "designs", "art", "paint", "brand", "branding", "logo", "logos", "illustration"], .symbol("paintbrush.fill")),
        (["school", "course", "courses", "class", "classes", "study", "learn", "teach", "lessons"], .symbol("graduationcap.fill")),
        (["bike", "bikes", "bicycle", "cycle", "cycling"], .symbol("bicycle")),
        (["fashion", "clothes", "clothing", "shirt", "shirts", "outfit", "outfits", "wear"], .symbol("tshirt.fill")),
        (["rocket", "launch", "startup", "startups", "growth"], .symbol("paperplane.fill")),
        (["wedding", "weddings", "party", "parties", "event", "events"], .symbol("party.popper.fill")),
        (["phone", "phones", "mobile", "call", "calls"], .symbol("iphone")),
        (["tools", "tool", "fix", "fixes", "repair", "repairs", "wrench", "build", "builds", "diy"], .symbol("wrench.and.screwdriver.fill")),
    ]

    static func kind(for name: String) -> IconKind? {
        let words = name.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }
        for rule in rules where words.contains(where: { rule.words.contains($0) }) {
            return rule.icon
        }
        return nil
    }
}

// MARK: - Store helpers for logos
extension Store {
    /// Takes a dropped picture (a file from the Mac, or image data from a browser) and makes it the category's logo.
    func dropLogo(_ providers: [NSItemProvider], for id: UUID) -> Bool {
        guard let p = providers.first else { return false }
        if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [self] item, _ in
                guard let d = item as? Data, let url = URL(dataRepresentation: d, relativeTo: nil),
                      let data = try? Data(contentsOf: url) else { return }
                Task { @MainActor in self.setLogo(id, data: data) }
            }
            return true
        }
        if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            p.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [self] data, _ in
                guard let data else { return }
                Task { @MainActor in self.setLogo(id, data: data) }
            }
            return true
        }
        return false
    }

    /// Puts a picture on a category. An earlier logo of that category is deleted.
    @discardableResult
    func setLogo(_ id: UUID, data: Data) -> Bool {
        guard let png = Logos.normalizedPNG(data), let i = categories.firstIndex(where: { $0.id == id }) else { return false }
        let name = "\(id.uuidString.prefix(8))-\(Int(Date().timeIntervalSince1970 * 1000)).png"
        do { try png.write(to: Store.logosDir.appendingPathComponent(name), options: .atomic) } catch { return false }
        let old = categories[i].logoFile
        categories[i].logoFile = name
        if let old { removeLogoFile(old) }
        return true
    }

    /// Back to the generated icon or brand glyph.
    func clearLogo(_ id: UUID) {
        guard let i = categories.firstIndex(where: { $0.id == id }) else { return }
        if let old = categories[i].logoFile { removeLogoFile(old) }
        categories[i].logoFile = nil
    }

    private func removeLogoFile(_ name: String) {
        try? FileManager.default.removeItem(at: Store.logosDir.appendingPathComponent(name))
        Logos.cache.removeObject(forKey: name as NSString)
    }

}

/// Weeks left in the calendar year, counting a part week as a week. 55 days left on 7 Nov → 8.
func weeksLeftThisYear(now: Date = Date()) -> (weeks: Int, year: Int) {
    let cal = Calendar.current
    let year = cal.component(.year, from: now)
    let nextNewYear = cal.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? now
    return (max(0, Int(ceil(nextNewYear.timeIntervalSince(now) / 604_800))), year)
}
