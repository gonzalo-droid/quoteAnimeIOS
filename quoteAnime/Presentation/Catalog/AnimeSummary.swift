import SwiftUI

/// An anime of the Catalogue list, with how many quotes it has.
struct AnimeSummary: Identifiable, Equatable {
    let name: String
    /// Picks the card's colour.
    let slug: String?
    let quoteCount: Int
    /// Cover of the Explore row; nil until /imagenes has one for this anime.
    var imageUrl: String? = nil

    var id: String { name }

    /// Every anime of `quotes` with its quote count, sorted by name like the Settings selector.
    static func list(from quotes: [Quote]) -> [AnimeSummary] {
        Dictionary(grouping: quotes, by: \.anime)
            .filter { QuoteText.nonBlank($0.key) != nil }
            .map { AnimeSummary(name: $0.key, slug: $0.value.lazy.compactMap(\.animeSlug).first, quoteCount: $0.value.count, imageUrl: $0.value.lazy.compactMap(\.imageUrl).first) }
            .sorted { $0.name < $1.name }
    }

    /// The Explore row: the animes with the most quotes first. The full list is behind "Ver todos".
    static func featured(from animes: [AnimeSummary]) -> [AnimeSummary] {
        Array(animes.sorted { ($1.quoteCount, $0.name) < ($0.quoteCount, $1.name) }.prefix(10))
    }

    /// An anime added to the database after this build has no colour here: it gets the app's purple.
    var color: Color { Self.colors[slug ?? ""] ?? .accentPurple }

    /// Characteristic colour of each anime, by `animeSlug`. Android keeps the same list.
    private static let colors: [String: Color] = [
        "assassination-classroom": Color(hex: "#FFD54F"),
        "attack-on-titan": Color(hex: "#A1887F"),
        "black-clover": Color(hex: "#4CAF50"),
        "bleach": Color(hex: "#FF7A1A"),
        "chainsaw-man": Color(hex: "#E53935"),
        "code-geass": Color(hex: "#A45DE0"),
        "death-note": Color(hex: "#B0B0B8"),
        "demon-slayer": Color(hex: "#26A69A"),
        "dragon-ball": Color(hex: "#FF9800"),
        "fairy-tail": Color(hex: "#E84A6B"),
        "fullmetal-alchemist": Color(hex: "#D4AF37"),
        "haikyuu": Color(hex: "#FF6F3C"),
        "hunter-x-hunter": Color(hex: "#66BB6A"),
        "jujutsu-kaisen": Color(hex: "#5C6BC0"),
        "my-hero-academia": Color(hex: "#26C281"),
        "naruto": Color(hex: "#FF8F1F"),
        "no-game-no-life": Color(hex: "#E05AC8"),
        "one-piece": Color(hex: "#E5453B"),
        "rurouni-kenshin": Color(hex: "#F48FB1"),
        "spy-x-family": Color(hex: "#80CBC4"),
        "sword-art-online": Color(hex: "#42A5F5"),
        "tokyo-ghoul": Color(hex: "#C2353A"),
        "vinland-saga": Color(hex: "#7FA3C7")
    ]
}
