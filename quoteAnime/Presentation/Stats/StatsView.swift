import SwiftUI

/// Premium statistics of Mi Rutina: how the week, month or year is going.
struct StatsView: View {
    @StateObject private var viewModel: StatsViewModel

    init(getRoutineStats: GetRoutineStatsUseCase) {
        _viewModel = StateObject(wrappedValue: StatsViewModel(getRoutineStats: getRoutineStats))
    }

    var body: some View {
        StatsContent(period: $viewModel.uiState.period, stats: viewModel.uiState.stats)
            .task(id: viewModel.uiState.period) { await viewModel.load() }
    }
}

private struct StatsContent: View {
    @Binding var period: StatsPeriod
    let stats: RoutineStats?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("Período", selection: $period) {
                    ForEach(StatsPeriod.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                if let stats {
                    if stats.expected == 0 {
                        Text("Todavía no hay hábitos en este período.")
                            .scaledFont(size: 14)
                            .foregroundColor(.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(32)
                    } else {
                        cards(stats)
                    }
                } else {
                    ProgressView().tint(.accentPurple).padding(32)
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgDark.ignoresSafeArea())
        .navigationTitle("Estadísticas")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.bgDark, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    @ViewBuilder
    private func cards(_ stats: RoutineStats) -> some View {
        card("Cumplimiento", value: Text(Double(stats.percent) / 100, format: .percent.precision(.fractionLength(0)))) {
            ProgressView(value: Double(stats.percent), total: 100)
                .tint(.accentPurple)
                // The percentage above already says this.
                .accessibilityHidden(true)
            Text(stats.comparison)
                .scaledFont(size: 14)
                .foregroundColor(.textSecondary)
        }
        card("Días cumplidos", value: Text("\(stats.completed) de \(stats.expected)")) { EmptyView() }
        card("Mejor racha", value: Text("\(stats.bestStreak) días")) { EmptyView() }
    }

    private func card(
        _ title: LocalizedStringKey,
        value: Text,
        @ViewBuilder extra: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .foregroundColor(.textSecondary)
            value
                .font(.title.weight(.semibold))
                .foregroundColor(.textPrimary)
            extra()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.surface)
        .cornerRadius(16)
        .accessibilityElement(children: .combine)
    }
}

extension StatsPeriod {
    var label: LocalizedStringKey {
        switch self {
        case .week: return "Semana"
        case .month: return "Mes"
        case .year: return "Año"
        }
    }
}

extension RoutineStats {
    /// Against the same stretch of the previous period, in percentage points.
    var comparison: LocalizedStringKey {
        guard let previousPercent else { return "Sin período anterior para comparar" }
        let change = percent - previousPercent
        if change > 0 { return "\(change) puntos más que el período anterior" }
        if change < 0 { return "\(-change) puntos menos que el período anterior" }
        return "Igual que el período anterior"
    }
}

#Preview("Datos") {
    NavigationStack {
        StatsContent(
            period: .constant(.week),
            stats: RoutineStats(completed: 9, expected: 12, bestStreak: 4, previousPercent: 60)
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Vacío") {
    NavigationStack {
        StatsContent(
            period: .constant(.month),
            stats: RoutineStats(completed: 0, expected: 0, bestStreak: 0, previousPercent: nil)
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Cargando") {
    NavigationStack {
        StatsContent(period: .constant(.year), stats: nil)
    }
    .preferredColorScheme(.dark)
}
