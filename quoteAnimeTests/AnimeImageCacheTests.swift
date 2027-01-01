import Foundation
import Testing
@testable import quoteAnime

@MainActor
struct AnimeImageCacheTests {
    private struct Offline: Error {}

    @Test("una carga fallida o vacía se vuelve a pedir") func failedOrEmptyLoadIsTriedAgain() async {
        let cache = AnimeImageCache()
        await cache.loadIfNeeded { throw Offline() }
        await cache.loadIfNeeded { [:] }
        #expect(!cache.isLoaded)
        #expect(cache.resolve(slug: "naruto") == nil)

        await cache.loadIfNeeded { ["naruto": ["url"]] }
        #expect(cache.resolve(slug: "naruto") == "url")
    }

    @Test("quien llega durante la descarga la espera") func callDuringDownloadWaits() async {
        let cache = AnimeImageCache()
        var downloads = 0
        let fetch: () async throws -> [String: [String]] = { @MainActor in
            downloads += 1
            try await Task.sleep(nanoseconds: 50_000_000)
            return ["naruto": ["url"]]
        }
        let first = Task { await cache.loadIfNeeded(fetch) }
        await Task.yield()
        await cache.loadIfNeeded(fetch)
        #expect(cache.resolve(slug: "naruto") == "url")
        await first.value
        #expect(downloads == 1)
    }
}
