import SwiftUI
import AppKit

/// The sky (background colours) and the pets.
struct SpaceStyle {
    let base: String        // page colour
    let glowA: String       // two soft nebula glows
    let glowB: String
    let ring: String        // faint orbit rings
    let starTint: String
    let pets: [PetSpec]

    static let main = SpaceStyle(base: "#05060B", glowA: "#2B2A6B", glowB: "#0B4A5A", ring: "#FFFFFF", starTint: "#FFFFFF", pets: [
            PetSpec(img: PetSprites.catImage, name: "meow", fx: 0.043, fy: 0.031, px: 1.1, py: 0.4, ax: 0.40, ay: 0.34, zs: 0.09, zp: 0.7),
            PetSpec(img: PetSprites.dogImage, name: "woof", fx: 0.036, fy: 0.047, px: 3.9, py: 2.2, ax: 0.38, ay: 0.36, zs: 0.07, zp: 2.6),
        ])
}
