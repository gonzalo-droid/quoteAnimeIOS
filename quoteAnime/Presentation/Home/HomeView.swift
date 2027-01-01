import SwiftUI
import Combine

// MARK: - Container (reads env, initialises ViewModel)

struct HomeContainerView: View {
    @EnvironmentObject private var deps: AppDependencies
    @EnvironmentObject private var router: AppRouter
    @StateObject private var viewModel = HomeViewModel()

    var body: some View {
        HomeContentView(viewModel: viewModel, isRoutineAvailable: deps.isRoutineAvailable)
            .task { viewModel.setup(
                getAllQuotes: deps.getAllQuotesUseCase,
                toggleFavorite: deps.toggleFavoriteUseCase,
                getUserPreferences: deps.getUserPreferencesUseCase,
                rescheduleNotifications: deps.rescheduleQuoteNotificationsUseCase,
                router: router
            )}
            // Fires again when Settings is popped — reloads only if the anime selection changed.
            .onAppear { Task { await viewModel.reloadIfCategorySelectionChanged() } }
            // The quote widget's tap (`AppDeepLink.quote`). `@Published` replays the current
            // value on subscribe, so a cold launch's request is picked up here too.
            .onReceive(router.$quoteFocusRequest.compactMap { $0 }) { id in
                viewModel.focus(onQuoteId: id)
                router.consumeQuoteFocusRequest()
            }
            .sheet(isPresented: $viewModel.showShareSheet) {
                if let img = viewModel.shareImage {
                    ActivityViewController(activityItems: [img])
                }
            }
    }
}

// MARK: - Content

private struct HomeContentView: View {
    @ObservedObject var viewModel: HomeViewModel
    /// Hides the Routine entry point where the feature can't run (iOS 16) instead of
    /// letting it push a screen that only says the feature is unavailable.
    let isRoutineAvailable: Bool
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ZStack(alignment: .top) {
            GeometryReader { geo in
                if viewModel.isLoading {
                    ZStack {
                        Color.bgDark.ignoresSafeArea()
                        ProgressView().tint(.accentPurple)
                    }
                } else if viewModel.quotes.isEmpty {
                    ZStack {
                        Color.bgDark.ignoresSafeArea()
                        Text("Sin frases disponibles").foregroundColor(.textSecondary)
                    }
                } else {
                    pager(geo: geo)
                }
            }
            .ignoresSafeArea()

            // Routine + Settings buttons — safe area handled naturally by the ZStack
            VStack {
                HStack {
                    Spacer()
                    if isRoutineAvailable {
                        Button { router.push(.routine) } label: {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.white.opacity(0.7))
                                .padding(14)
                        }
                        .accessibilityLabel("Mi Rutina")
                    }
                    Button { router.push(.settings) } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.white.opacity(0.7))
                            .padding(14)
                    }
                    .accessibilityLabel("Ajustes")
                }
                .padding(.top, 4)
                Spacer()
            }
        }
        .navigationBarHidden(true)
    }

    @ViewBuilder
    private func pager(geo: GeometryProxy) -> some View {
        if #available(iOS 17, *) {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.quotes.indices, id: \.self) { index in
                            pageView(for: index)
                                .frame(width: geo.size.width, height: geo.size.height)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .withoutScrollEdgeEffect()
                .ignoresSafeArea()
                // On appear too: a cold launch from the widget asks before the pager exists.
                .onAppear { scrollIfRequested(proxy) }
                .onChange(of: viewModel.scrollRequest) { _, _ in scrollIfRequested(proxy) }
            }
        } else {
            TabView(selection: $viewModel.currentIndex) {
                ForEach(viewModel.quotes.indices, id: \.self) { index in
                    pageView(for: index).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(width: geo.size.width, height: geo.size.height)
            .ignoresSafeArea()
        }
    }

    /// Jumps (no animation, like Android's `scrollToPage`) to the page the widget asked for.
    /// Deferred one runloop so the lazy stack has laid out its first pages.
    private func scrollIfRequested(_ proxy: ScrollViewProxy) {
        guard let index = viewModel.scrollRequest else { return }
        DispatchQueue.main.async {
            proxy.scrollTo(index, anchor: .top)
            viewModel.scrollRequestConsumed()
        }
    }

    private func pageView(for index: Int) -> some View {
        let quote = viewModel.quotes[index]
        return QuotePageView(
            quote: quote,
            colorFallback: viewModel.gradient(for: index),
            onFavorite: { Task { await viewModel.toggleFavorite(at: index) } },
            onShare:    { viewModel.currentIndex = index; viewModel.buildShareImage() },
            onExplore:  { viewModel.openCatalog() }
        )
    }
}

private extension View {
    /// iOS 26 darkens scrolling content under the status bar, which drew a dark band across the
    /// top of the full-screen picture.
    @ViewBuilder
    func withoutScrollEdgeEffect() -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectHidden(true, for: .all)
        } else {
            self
        }
    }
}

// MARK: - Quote Page

private struct QuotePageView: View {
    let quote: Quote
    let colorFallback: LinearGradient
    let onFavorite: () -> Void
    let onShare: () -> Void
    let onExplore: () -> Void

    @State private var favoriteScale: CGFloat = 1

    var body: some View {
        QuoteDetailView(quote: quote, onLike: onFavorite, colorFallback: colorFallback) {
            VStack(spacing: 0) {
                // Action buttons row
                HStack(spacing: 36) {
                    // Favorite
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) {
                            favoriteScale = 1.4
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            withAnimation(.spring(response: 0.2)) { favoriteScale = 1 }
                        }
                        onFavorite()
                    } label: {
                        Image(systemName: quote.isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 26))
                            .foregroundColor(quote.isFavorite ? .heartRed : .white.opacity(0.8))
                            .scaleEffect(favoriteScale)
                    }
                    .accessibilityLabel(quote.isFavorite ? "Quitar favorito" : "Añadir favorito")

                    // Share
                    Button {
                        ShareInterstitialManager.shared.onShareRequested(onProceed: onShare)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 24))
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .accessibilityLabel("Compartir")

                    // Explore catalog
                    Button(action: onExplore) {
                        Image(systemName: "rectangle.stack.fill")
                            .font(.system(size: 24))
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .accessibilityLabel("Explorar")
                }
                .padding(.bottom, 16)

                // No banner here, same as Android today (`HomeScreen.kt`, commented out since the
                // share interstitial replaced it): `BannerAdPolicy.showsBanner(at: .home, …)` is
                // false. The banner lives in the quote detail opened from Explorar.
            }
        }
    }
}
