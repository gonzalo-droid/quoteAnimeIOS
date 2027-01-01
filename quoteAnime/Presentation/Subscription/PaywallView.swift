import SwiftUI

struct PaywallView: View {
    @StateObject private var viewModel: PaywallViewModel
    @ObservedObject private var premiumGate: PremiumGate
    @Environment(\.dismiss) private var dismiss
    @State private var showPrivacyPolicy = false
    @State private var showTerms = false

    init(
        premiumGate: PremiumGate,
        store: PremiumStore,
        testControls: TestPremiumControlling? = nil
    ) {
        self.premiumGate = premiumGate
        _viewModel = StateObject(
            wrappedValue: PaywallViewModel(
                premiumGate: premiumGate,
                store: store,
                testControls: testControls
            )
        )
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                topBar

                Circle()
                    .fill(Color.accentPurple.opacity(0.16))
                    .frame(width: 72, height: 72)
                    .overlay(
                        Image(systemName: "crown.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.accentPurple)
                    )
                    .padding(.top, 8)

                Text("Hazte Premium")
                    .scaledFont(size: 24, weight: .bold)
                    .foregroundColor(.textPrimary)
                    .padding(.top, 20)

                Text("Desbloquea todo el potencial de tu rutina.")
                    .scaledFont(size: 14)
                    .foregroundColor(.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
                    .padding(.horizontal, 24)

                VStack(spacing: 20) {
                    benefitRow(
                        icon: "infinity",
                        title: "Hábitos ilimitados",
                        body: "Sin el límite de 3 hábitos activos — crea todos los que necesites."
                    )
                    benefitRow(
                        icon: "nosign",
                        title: "Sin anuncios",
                        body: "Usa la app sin banners ni anuncios a pantalla completa."
                    )
                    benefitRow(
                        icon: "square.grid.2x2.fill",
                        title: "Widget por hábito",
                        body: "Pon en tu pantalla de inicio el mapa de cada hábito."
                    )
                    benefitRow(
                        icon: "chart.bar.fill",
                        title: "Estadísticas",
                        body: "Tu semana, mes y año, comparados con el período anterior."
                    )
                    benefitRow(
                        icon: "shield.fill",
                        title: "Protector de racha",
                        body: "Perdona hasta 2 días sueltos al mes en cada hábito."
                    )
                }
                .padding(.top, 32)
                .padding(.horizontal, 24)

                ctaSection
                    .padding(.top, 36)
                    .padding(.horizontal, 24)

                legalLinks
                    .padding(.top, 8)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { messageBanner }
        .background(Color.bgDark.ignoresSafeArea())
        .navigationBarHidden(true)
        .onAppear { viewModel.onAppear() }
        .onChange(of: viewModel.uiState.message) { message in
            guard let message else { return }
            UIAccessibility.post(notification: .announcement, argument: message.text)
        }
        .sheet(isPresented: $viewModel.isShowingCancelSheet) {
            CancelSubscriptionSheet(
                onKeepPremium: viewModel.onKeepPremium,
                onCancelAnyway: viewModel.onCancelAnyway
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showPrivacyPolicy) {
            SafariView(url: AppLinks.privacyPolicy).ignoresSafeArea()
        }
        .sheet(isPresented: $showTerms) {
            SafariView(url: AppLinks.termsAndConditions).ignoresSafeArea()
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.textPrimary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Volver")
            Spacer()
        }
        .frame(height: 52)
    }

    // MARK: - CTA

    @ViewBuilder
    private var ctaSection: some View {
        if viewModel.uiState.isPremium {
            premiumSection
        } else {
            purchaseSection
        }
    }

    private var premiumSection: some View {
        VStack(spacing: 12) {
            Text("✨ Ya eres premium")
                .font(.headline)
                .foregroundColor(.textPrimary)

            Button(action: viewModel.onManageSubscriptionTapped) {
                Text("Gestionar suscripción")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.accentPurple)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
                    .frame(minHeight: 48)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.accentPurple.opacity(0.6), lineWidth: 1)
                    )
            }

            // QA affordance, DEBUG builds only, like Android's.
            if viewModel.uiState.canUseTestPremium {
                Button("Quitar premium (solo pruebas)") { viewModel.setTestPremium(false) }
                    .font(.footnote)
                    .foregroundColor(.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
                    .frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder
    private var purchaseSection: some View {
        VStack(spacing: 12) {
            if viewModel.uiState.isLoadingOffers {
                ProgressView()
                    .tint(.accentPurple)
                    .frame(height: 52)
            } else if viewModel.uiState.offersUnavailable {
                offersUnavailableState
            } else {
                offerList
                subscribeButton
                Text("Cancela cuando quieras desde Ajustes.")
                    .font(.caption2)
                    .foregroundColor(.textSecondary)
                    .multilineTextAlignment(.center)
            }

            restoreButton

            if viewModel.uiState.canUseTestPremium {
                Button("Activar premium (solo pruebas)") { viewModel.setTestPremium(true) }
                    .font(.footnote)
                    .foregroundColor(.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
                    .frame(minHeight: 44)
            }
        }
    }

    /// Side by side when they fit; stacked at large text sizes.
    private var legalLinks: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) { legalButtons }
            VStack(spacing: 0) { legalButtons }
        }
    }

    @ViewBuilder
    private var legalButtons: some View {
        legalButton("Política de privacidad") { showPrivacyPolicy = true }
        legalButton("Términos y condiciones") { showTerms = true }
    }

    private func legalButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .foregroundColor(.textSecondary)
                .frame(minHeight: 44)
        }
        .accessibilityAddTraits(.isLink)
    }

    /// Android's equivalent is a bare sentence with no way out. A retry is cheap here and the
    /// most likely cause — the device was offline when the screen opened — is fixable by the user.
    private var offersUnavailableState: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 28))
                .foregroundColor(.textSecondary)
            Text("Los planes de suscripción no están disponibles en este momento. Prueba de nuevo más tarde.")
                .scaledFont(size: 13)
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
            Button("Reintentar", action: viewModel.retryLoadingOffers)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.accentPurple)
                .multilineTextAlignment(.center)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }

    private var offerList: some View {
        VStack(spacing: 10) {
            ForEach(viewModel.uiState.offers) { offer in
                let isSelected = viewModel.uiState.selectedOffer?.id == offer.id
                Button { viewModel.selectOffer(offer) } label: {
                    HStack(spacing: 12) {
                        // A radio button next to a single option is noise.
                        if viewModel.uiState.offers.count > 1 {
                            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                                .font(.system(size: 20))
                                .foregroundColor(isSelected ? .accentPurple : .textSecondary)
                                .accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: offer.priceDescription)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.textPrimary)
                            if let trial = offer.freeTrialDescription {
                                Text(verbatim: trial)
                                    .font(.caption)
                                    .foregroundColor(.accentPurple)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 56)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.surface)
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(isSelected ? Color.accentPurple : Color.outline.opacity(0.4), lineWidth: 1)
                    )
                }
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
    }

    private var subscribeButton: some View {
        Button { Task { await viewModel.subscribe() } } label: {
            Group {
                if viewModel.uiState.isPurchasing {
                    ProgressView().tint(.bgDark)
                } else {
                    Text("Suscribirme")
                        .font(.callout.weight(.semibold))
                }
            }
            .foregroundColor(.bgDark)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .background(Color.accentPurple.opacity(viewModel.uiState.canSubscribe ? 1 : 0.5))
            .cornerRadius(16)
        }
        .disabled(!viewModel.uiState.canSubscribe)
        .accessibilityLabel("Suscribirme")
    }

    private var restoreButton: some View {
        Button { Task { await viewModel.restorePurchases() } } label: {
            Group {
                if viewModel.uiState.isRestoring {
                    ProgressView().tint(.textSecondary)
                } else {
                    Text("Restaurar compras")
                        .scaledFont(size: 14)
                }
            }
            .foregroundColor(.textSecondary)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
        }
        .disabled(viewModel.uiState.isRestoring || viewModel.uiState.isPurchasing)
        .accessibilityLabel("Restaurar compras")
    }

    /// iOS has no snackbar. Pinned to the bottom edge, outside the scroll: inline it was drawn
    /// below the fold, and a failed purchase looked like nothing had happened.
    @ViewBuilder
    private var messageBanner: some View {
        if let message = viewModel.uiState.message {
            Button(action: viewModel.onMessageShown) {
                HStack(spacing: 12) {
                    Text(verbatim: message.text)
                        .scaledFont(size: 14)
                        .foregroundColor(.textPrimary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(Color.surface)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.outline.opacity(0.4), lineWidth: 1)
                )
            }
            .accessibilityHint("Toca para descartar")
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .background(Color.bgDark)
        }
    }

    private func benefitRow(icon: String, title: LocalizedStringKey, body: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Circle()
                .fill(Color.surface)
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 18))
                        .foregroundColor(.accentPurple)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.textPrimary)
                Text(body)
                    .scaledFont(size: 13)
                    .foregroundColor(.textSecondary)
            }
        }
        // Without this each row is only as wide as its text and gets centred on its own, so the
        // icons stop lining up as soon as one body wraps differently (visible in English).
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let premium = PremiumServices.live
    return NavigationStack {
        PaywallView(premiumGate: premium.gate, store: premium.store, testControls: premium.testControls)
    }
    .preferredColorScheme(.dark)
}
