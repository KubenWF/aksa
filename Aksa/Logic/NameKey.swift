import Foundation

/// A name reduced to what identifies it, so "Seated Pull Up" and "seated  pull up " are one exercise.
enum NameKey {
    static func of(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}
