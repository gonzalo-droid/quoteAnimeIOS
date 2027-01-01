import SwiftUI

/// Full-screen quote detail reused by both Home (no back button, color fallback) and Catalog (back button, dark fallback).
struct QuoteDetailView<Actions: View>: View {
    let quote: Quote
    var onBack: (() -> Void)? = nil
    /// Called on a double tap when the quote is not a favorite yet. A double tap never removes
    /// the favorite; it only replays the heart.
    var onLike: () -> Void = {}
    /// Gradient shown when quote.imageUrl is nil. Defaults to dark gradient when not provided.
    var colorFallback: LinearGradient? = nil
    @ViewBuilder var actions: () -> Actions

    @State private var likeTaps = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                // Background: anime image or fallback gradient
                backgroundLayer(geo: geo)

                // Dark overlay: top 45% → center 72% → bottom 92%
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.45), location: 0),
                        .init(color: .black.opacity(0.72), location: 0.5),
                        .init(color: .black.opacity(0.92), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                // Main content column
                VStack(spacing: 0) {
                    Spacer()
                    quoteBlock
                    Spacer()
                    actions()
                        .padding(.bottom, geo.safeAreaInsets.bottom + 20)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            likeTaps += 1
            if !quote.isFavorite { onLike() }
        }
        .overlay {
            // A new id per tap restarts the animation from scratch.
            if likeTaps > 0 { LikeHeart().id(likeTaps) }
        }
        .ignoresSafeArea()
        // Back button as overlay so SwiftUI maneja el safe area automáticamente
        .overlay(alignment: .topLeading) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(Color.black.opacity(0.35))
                        .clipShape(Circle())
                }
                .accessibilityLabel("Volver")
                .padding(.leading, 16)
                .padding(.top, 8)
            }
        }
    }

    // MARK: - Subviews

    @ViewBuilder
    private func backgroundLayer(geo: GeometryProxy) -> some View {
        if let urlStr = quote.imageUrl, let url = URL(string: urlStr) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(
                            width: geo.size.width,
                            height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
                        )
                        .clipped()
                default:
                    activeFallback
                }
            }
            .ignoresSafeArea()
        } else {
            activeFallback
        }
    }

    private var activeFallback: some View {
        (colorFallback ?? LinearGradient(
            colors: [Color(hex: "#0C0C1E"), Color(hex: "#1A0E2E")],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        ))
        .ignoresSafeArea()
    }

    private var quoteBlock: some View {
        VStack(spacing: 0) {
            // Quote text
            Text(quote.localizedText)
                .font(.quoteSerifItalic(size: 20))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .padding(.horizontal, 32)

            // Divider
            Rectangle()
                .fill(Color.white.opacity(0.35))
                .frame(width: 64, height: 1)
                .padding(.vertical, 18)

            // Author
            Text(verbatim: "— \(quote.author)")
                .font(.quoteSerif(size: 15))
                .foregroundColor(.white.opacity(0.85))

            // Anime name
            Text(quote.anime.uppercased())
                .font(.caption2.weight(.bold))
                .kerning(2.5)
                .foregroundColor(.accentPurple)
                .padding(.top, 6)
        }
        // The quote fills the screen with nothing to scroll: past this size a long quote would
        // push the author and the anime off it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Big heart that pops once and fades. Decorative: the favorite button carries the state.
private struct LikeHeart: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = 0.4
    @State private var opacity: Double = 1

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 110))
            .foregroundColor(.heartRed)
            .scaleEffect(reduceMotion ? 1 : scale)
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { scale = 1 }
                try? await Task.sleep(nanoseconds: 600_000_000)
                withAnimation(.easeOut(duration: 0.25)) { opacity = 0 }
            }
    }
}

#Preview("Sin botón atrás") {
    QuoteDetailView(
        quote: Quote(id: "1", quote: "El ser humano no puede perfeccionar nada sin antes sacrificar algo.", author: "Edward Elric", anime: "Fullmetal Alchemist"),
        actions: { EmptyView() }
    )
}

#Preview("Con botón atrás") {
    QuoteDetailView(
        quote: Quote(id: "2", quote: "La gente que no puede tirar cosas importantes, tampoco puede cambiar nada.", author: "Armin Arlert", anime: "Attack on Titan"),
        onBack: {},
        actions: { EmptyView() }
    )
}
