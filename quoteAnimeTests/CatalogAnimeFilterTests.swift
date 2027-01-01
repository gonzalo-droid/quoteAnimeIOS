import Foundation
import Testing
@testable import quoteAnime

/// Explorar › Animes: the list of animes, and the quotes of the one tapped.
@MainActor
@Suite("Explorar por anime")
struct CatalogAnimeFilterTests {

    private static func makeViewModel() -> CatalogViewModel {
        let repository = FakeQuoteRepository.withCatalogue([("One Piece", 2), ("Naruto", 3)])
        return CatalogViewModel(
            getAllQuotesUseCase: GetAllQuotesUseCase(repository: repository),
            getFavoriteQuotesUseCase: GetFavoriteQuotesUseCase(repository: repository),
            toggleFavoriteUseCase: ToggleFavoriteUseCase(repository: repository)
        )
    }

    private static func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    @Test("lista cada anime con su cantidad de frases, en orden, y omite los que no tienen nombre")
    func summaries() {
        func quote(_ id: String, _ anime: String, _ slug: String? = nil) -> Quote {
            Quote(id: id, quote: "q", author: "a", anime: anime, animeSlug: slug)
        }

        let list = AnimeSummary.list(from: [
            quote("1", "Naruto"), quote("2", "Bleach", "bleach"), quote("3", "Naruto", "naruto"), quote("4", " "),
        ])

        #expect(list == [
            AnimeSummary(name: "Bleach", slug: "bleach", quoteCount: 1),
            AnimeSummary(name: "Naruto", slug: "naruto", quoteCount: 2),
        ])
    }

    @Test("un anime muestra solo sus frases y volver lleva a la lista de animes, no al inicio")
    func openAnimeAndGoBack() async throws {
        let viewModel = Self.makeViewModel()

        viewModel.onFilterSelected(.animes)
        try await Self.waitUntil { viewModel.uiState.animes.map(\.quoteCount) == [3, 2] }

        viewModel.onFilterSelected(.byAnime("Naruto"))
        try await Self.waitUntil { viewModel.uiState.quotes.count == 3 }
        #expect(viewModel.uiState.quotes.allSatisfy { $0.anime == "Naruto" })

        viewModel.onBackFromList()
        #expect(viewModel.uiState.selectedFilter == .animes)
        viewModel.onBackFromList()
        #expect(viewModel.uiState.selectedFilter == nil)
    }

    @Test("un favorito sigue marcado al volver a entrar en el mismo anime")
    func favoriteSurvivesReopening() async throws {
        let viewModel = Self.makeViewModel()
        viewModel.onFilterSelected(.animes)
        viewModel.onFilterSelected(.byAnime("Naruto"))
        try await Self.waitUntil { viewModel.uiState.quotes.count == 3 }

        viewModel.onToggleFavorite(viewModel.uiState.quotes[0])
        try await Self.waitUntil { viewModel.uiState.quotes[0].isFavorite }
        viewModel.onBackFromList()
        try await Self.waitUntil { viewModel.uiState.quotes.count == 5 }
        viewModel.onFilterSelected(.byAnime("Naruto"))
        try await Self.waitUntil { viewModel.uiState.quotes.count == 3 }

        #expect(viewModel.uiState.quotes[0].isFavorite)
    }

    @Test("las portadas cargan al entrar y volver de una lleva a Explorar, no a la lista de animes")
    func openCoverAndGoBack() async throws {
        let viewModel = Self.makeViewModel()

        viewModel.onAppear()
        try await Self.waitUntil { !viewModel.uiState.animesLoading }
        #expect(viewModel.uiState.animes.map(\.name) == ["Naruto", "One Piece"])
        #expect(viewModel.uiState.selectedFilter == nil)

        viewModel.onFilterSelected(.byAnime("Naruto"))
        try await Self.waitUntil { viewModel.uiState.quotes.count == 3 }
        viewModel.onBackFromList()
        #expect(viewModel.uiState.selectedFilter == nil)
    }

    @Test("la fila de portadas muestra los diez animes con más frases, y por nombre si empatan")
    func featuredAnimes() {
        let animes = (1...12).map { AnimeSummary(name: String(format: "A%02d", $0), slug: nil, quoteCount: $0 == 12 ? 11 : $0) }

        let names = AnimeSummary.featured(from: animes).map(\.name)

        #expect(names == ["A11", "A12", "A10", "A09", "A08", "A07", "A06", "A05", "A04", "A03"])
    }
}
