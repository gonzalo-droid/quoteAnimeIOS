import SwiftUI

struct CatalogView: View {
    @StateObject private var viewModel: CatalogViewModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Observed so the banner disappears the moment premium turns on.
    @ObservedObject private var premiumGate: PremiumGate
    /// The anime last opened: coming back, the list scrolls to it instead of to the top.
    @State private var openedAnime: AnimeSummary.ID?

    init(
        getAllQuotesUseCase: GetAllQuotesUseCase,
        getFavoriteQuotesUseCase: GetFavoriteQuotesUseCase,
        toggleFavoriteUseCase: ToggleFavoriteUseCase,
        premiumGate: PremiumGate
    ) {
        _premiumGate = ObservedObject(wrappedValue: premiumGate)
        _viewModel = StateObject(wrappedValue: CatalogViewModel(
            getAllQuotesUseCase: getAllQuotesUseCase,
            getFavoriteQuotesUseCase: getFavoriteQuotesUseCase,
            toggleFavoriteUseCase: toggleFavoriteUseCase
        ))
    }

    var body: some View {
        Group {
            if let selectedQuote = viewModel.uiState.selectedQuote {
                // VISTA 3 — Detail full-screen (manages its own background)
                detailView(quote: selectedQuote)
                    .transition(.opacity)
            } else if let filter = viewModel.uiState.selectedFilter {
                // VISTA 2 — Quote list
                listView(filter: filter)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                // VISTA 1 — Selector
                selectorView
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        // Background extends under status bar; content VStacks respect safe area naturally
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgDark.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.25), value: viewModel.uiState.selectedFilter)
        .animation(.easeInOut(duration: 0.20), value: viewModel.uiState.selectedQuote?.id)
        .navigationBarHidden(true)
        .onAppear { viewModel.onAppear() }
        .sheet(isPresented: $viewModel.showShareSheet) {
            if let img = viewModel.shareImage {
                ActivityViewController(activityItems: [img])
            }
        }
    }

    // MARK: - Vista 1: Selector

    private var selectorView: some View {
        VStack(spacing: 0) {
            // TopBar
            topBar(title: String(localized: "Explorar"), onBack: { dismiss() })

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 10) {
                        shortcutButton(icon: "heart.fill", color: .heartRed, filter: .favorites)
                        shortcutButton(icon: "quote.opening", color: .accentPurple, filter: .all)
                    }
                    .padding(.horizontal, 16)

                    animesSection
                    emotionsSection
                }
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
    }

    private func shortcutButton(icon: String, color: Color, filter: CatalogFilter) -> some View {
        Button {
            viewModel.onFilterSelected(filter)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .foregroundColor(color)
                    .accessibilityHidden(true)
                Text(filter.label)
                    .foregroundColor(.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .font(.callout.weight(.semibold))
            // Two across: past this size "Favoritos" no longer fits, as in the top bar
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.surface)
            .cornerRadius(14)
        }
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.headline)
            .foregroundColor(.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    private var animesSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                sectionTitle("Animes")
                Spacer()
                Button {
                    openedAnime = nil
                    viewModel.onFilterSelected(.animes)
                } label: {
                    Text("Ver todos")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.accentPurple)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, 16)

            if viewModel.uiState.animesLoading || !viewModel.uiState.animes.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        if viewModel.uiState.animes.isEmpty {
                            ForEach(0..<4, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.surface)
                                    .frame(width: AnimeCover.size.width, height: AnimeCover.size.height)
                            }
                            .accessibilityHidden(true)
                        } else {
                            ForEach(AnimeSummary.featured(from: viewModel.uiState.animes)) { anime in
                                Button {
                                    viewModel.onFilterSelected(.byAnime(anime.name))
                                } label: {
                                    AnimeCover(anime: anime)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: AnimeCover.size.height)
            }
        }
    }

    private var emotionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("¿Qué necesitas hoy?")

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
                spacing: 10
            ) {
                ForEach(allEmotionCategories) { emotion in
                    emotionTile(emotion)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func emotionTile(_ emotion: EmotionCategory) -> some View {
        Button {
            viewModel.onFilterSelected(.byEmotion(categoryId: emotion.id, label: emotion.label))
        } label: {
            HStack(spacing: 10) {
                Text(emotion.emoji)
                    .font(.title3)
                    .accessibilityHidden(true)
                Text(emotion.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.textPrimary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                emotion.color.opacity(0.15)
                    .background(Color.surface)
            )
            .cornerRadius(14)
        }
    }

    // MARK: - Vista 2: Quote List

    private func listView(filter: CatalogFilter) -> some View {
        VStack(spacing: 0) {
            topBar(title: filter.label, onBack: { viewModel.onBackFromList() })

            if viewModel.uiState.isLoading {
                Spacer()
                ProgressView().tint(.accentPurple)
                Spacer()
            } else if viewModel.uiState.isEmpty {
                Spacer()
                Text("Sin frases en esta categoría")
                    .foregroundColor(.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Spacer()
            } else if filter == .animes {
                animeList
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.uiState.quotes) { quote in
                            QuoteCard(
                                quote: quote,
                                onFavorite: { viewModel.onToggleFavorite(quote) }
                            )
                            .onTapGesture { viewModel.onQuoteSelected(quote) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .padding(.bottom, 20)
                }
            }
        }
    }

    private var animeList: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 10) {
                    ForEach(viewModel.uiState.animes) { anime in
                        animeCard(anime)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .onAppear {
                if let openedAnime { proxy.scrollTo(openedAnime, anchor: .center) }
            }
        }
    }

    private func animeCard(_ anime: AnimeSummary) -> some View {
        Button {
            openedAnime = anime.id
            viewModel.onFilterSelected(.byAnime(anime.name))
        } label: {
            HStack(spacing: 14) {
                Circle()
                    .fill(anime.color)
                    .frame(width: 12, height: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: anime.name)
                        .font(.body.weight(.semibold))
                        .foregroundColor(.textPrimary)
                        .multilineTextAlignment(.leading)
                    Text("\(anime.quoteCount) frases")
                        .font(.footnote)
                        .foregroundColor(.textPrimary.opacity(0.75))
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.textPrimary.opacity(0.75))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 76)
            .background(anime.color.opacity(0.22))
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(anime.color.opacity(0.55), lineWidth: 1)
            )
        }
    }

    // MARK: - Vista 3: Detail

    private func detailView(quote: Quote) -> some View {
        QuoteDetailView(
            quote: quote,
            onBack: { viewModel.onBackFromDetail() },
            onLike: { viewModel.onToggleFavorite(quote) }
        ) {
            VStack(spacing: 16) {
                HStack(spacing: 20) {
                    // Favorite
                    CircleActionButton(
                        icon: quote.isFavorite ? "heart.fill" : "heart",
                        color: quote.isFavorite ? .heartRed : .white
                    ) {
                        viewModel.onToggleFavorite(quote)
                    }
                    .accessibilityLabel(quote.isFavorite ? "Quitar favorito" : "Añadir favorito")

                    // Share
                    CircleActionButton(icon: "square.and.arrow.up", color: .white) {
                        ShareInterstitialManager.shared.onShareRequested {
                            viewModel.buildShareImage(for: quote)
                        }
                    }
                    .accessibilityLabel("Compartir")
                }

                // Android 727f872: the banner lives here, under the actions, for free users only.
                if BannerAdPolicy.showsBanner(at: .catalogQuoteDetail, isPremium: premiumGate.isPremium) {
                    BannerAdView(adUnitID: AdConstants.bannerID)
                }
            }
        }
    }

    // MARK: - Shared TopBar

    private func topBar(title: String, onBack: @escaping () -> Void) -> some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.textPrimary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Volver")
            .padding(.leading, 8)

            Text(title)
                .font(.headline)
                .foregroundColor(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .center)

            // Spacer to balance the back button width
            Color.clear.frame(width: 44, height: 44)
                .padding(.trailing, 8)
        }
        .frame(height: 52)
        // A navigation bar: like the system's, its title stops growing at the largest
        // non-accessibility size instead of pushing the buttons out of their 44 pt slots.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(Color.bgDark)
    }
}

// MARK: - Anime cover

/// The anime's picture with its name on top; its colour while the picture loads or if it has none.
private struct AnimeCover: View {
    static let size = CGSize(width: 128, height: 176)

    let anime: AnimeSummary

    var body: some View {
        anime.color
            // Most pictures have the character at the bottom and sky on top: the text goes there
            .overlay(alignment: .bottom) {
                AsyncImage(url: anime.imageUrl.flatMap(URL.init(string:))) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.clear
                }
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.8), location: 0),
                        .init(color: .black.opacity(0.6), location: 0.45),
                        .init(color: .clear, location: 0.7),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: anime.name)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.leading)
                    Text("\(anime.quoteCount) frases")
                        .font(.caption)
                }
                .foregroundColor(.white)
                .padding(10)
                // The cover has a fixed size: the name stops growing before it covers the picture
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .combine)
    }
}

// MARK: - Reusable circular action button

private struct CircleActionButton: View {
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundColor(color)
                .frame(width: 52, height: 52)
                .background(Color.black.opacity(0.45))
                .clipShape(Circle())
        }
    }
}

