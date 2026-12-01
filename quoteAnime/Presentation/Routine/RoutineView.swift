import SwiftUI

struct RoutineView: View {
    @StateObject private var viewModel: RoutineViewModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss

    init(
        getActiveHabitsUseCase: GetActiveHabitsUseCase,
        getArchivedHabitsUseCase: GetArchivedHabitsUseCase,
        getGlobalStreakUseCase: GetGlobalStreakUseCase,
        toggleHabitCompletionUseCase: ToggleHabitCompletionUseCase,
        archiveHabitUseCase: ArchiveHabitUseCase,
        unarchiveHabitUseCase: UnarchiveHabitUseCase,
        deleteHabitUseCase: DeleteHabitUseCase,
        habitReminderScheduler: HabitReminderScheduling,
        routineWidgetRefresher: RoutineWidgetRefreshing,
        premiumGate: PremiumGate,
        analytics: RoutineAnalytics
    ) {
        _viewModel = StateObject(wrappedValue: RoutineViewModel(
            getActiveHabitsUseCase: getActiveHabitsUseCase,
            getArchivedHabitsUseCase: getArchivedHabitsUseCase,
            getGlobalStreakUseCase: getGlobalStreakUseCase,
            toggleHabitCompletionUseCase: toggleHabitCompletionUseCase,
            archiveHabitUseCase: archiveHabitUseCase,
            unarchiveHabitUseCase: unarchiveHabitUseCase,
            deleteHabitUseCase: deleteHabitUseCase,
            habitReminderScheduler: habitReminderScheduler,
            routineWidgetRefresher: routineWidgetRefresher,
            premiumGate: premiumGate,
            analytics: analytics
        ))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            filterTabs

            if viewModel.uiState.isLoading {
                Spacer()
                ProgressView().tint(.accentPurple)
                Spacer()
            } else if viewModel.uiState.isEmpty {
                emptyState
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgDark.ignoresSafeArea())
        .navigationBarHidden(true)
        .onAppear { viewModel.onAppear() }
        .habitLimitAlert(isPresented: $viewModel.uiState.isShowingLimitMessage)
    }

    private var topBar: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.textPrimary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Volver")

                Text("Mi Rutina")
                    .font(.headline)
                    .foregroundColor(.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    // Keeps the title centred opposite two buttons.
                    .padding(.leading, viewModel.uiState.showStats ? 44 : 0)

                if viewModel.uiState.showStats {
                    Button {
                        router.push(viewModel.uiState.canOpenStats ? .stats : .paywall)
                    } label: {
                        Image(systemName: "chart.bar.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(viewModel.uiState.canOpenStats ? .textPrimary : .textSecondary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Estadísticas")
                }

                Button {
                    router.push(viewModel.uiState.canAddHabit ? .habitEditor(habitId: nil) : .paywall)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(viewModel.uiState.canAddHabit ? .textPrimary : .textSecondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Añadir hábito")
            }
            .frame(height: 52)
            // A navigation bar: like the system's, its title stops growing at the largest
            // non-accessibility size instead of pushing the buttons out of their 44 pt slots.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            if viewModel.uiState.globalStreak.current > 0 {
                // "1 día seguido" / "5 días seguidos": the plural lives in the String Catalog.
                Label("\(viewModel.uiState.globalStreak.current) días seguidos", systemImage: "flame.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundColor(.accentPurple)
                    .padding(.bottom, 8)
            }
        }
        .background(Color.bgDark)
    }

    private var filterTabs: some View {
        HStack(spacing: 8) {
            filterTab(title: "Activos", filter: .active)
            filterTab(title: "Archivados", filter: .archived)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func filterTab(title: LocalizedStringKey, filter: RoutineFilter) -> some View {
        let isSelected = viewModel.uiState.filter == filter
        return Button { viewModel.onFilterChanged(filter) } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundColor(isSelected ? .bgDark : .textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(isSelected ? Color.accentPurple : Color.surface)
                .cornerRadius(20)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle.badge.questionmark")
                .font(.system(size: 44))
                .foregroundColor(.textSecondary)
            Text(viewModel.uiState.filter == .active ? "Todavía no tienes hábitos" : "No archivaste ningún hábito")
                .font(.callout.weight(.semibold))
                .foregroundColor(.textPrimary)
            Text(
                viewModel.uiState.filter == .active
                    ? "Crea el primero para empezar a construir tu racha"
                    : "Los hábitos archivados guardan su historial — restáuralos cuando quieras retomarlos"
            )
            .scaledFont(size: 13)
            .foregroundColor(.textSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 40)

            if viewModel.uiState.filter == .active {
                Button {
                    router.push(.habitEditor(habitId: nil))
                } label: {
                    Text("Crear hábito")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.bgDark)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.accentPurple)
                        .cornerRadius(24)
                }
                .padding(.top, 4)
            }
            Spacer()
        }
    }

    private var list: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 12) {
                ForEach(viewModel.uiState.habits) { item in
                    HabitCardView(
                        item: item,
                        isArchived: viewModel.uiState.filter == .archived,
                        onToggleToday: { viewModel.onToggleToday(item.habit.id) },
                        onTap: { router.push(.habitDetail(habitId: item.habit.id)) },
                        onEdit: { router.push(.habitEditor(habitId: item.habit.id)) },
                        onArchive: { viewModel.onArchive(item.habit.id) },
                        onUnarchive: { viewModel.onUnarchive(item.habit.id) },
                        onDelete: { viewModel.onDelete(item.habit.id) }
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }
}

extension View {
    /// Shared by the list and the detail: both can refuse to restore a habit.
    func habitLimitAlert(isPresented: Binding<Bool>) -> some View {
        alert("Límite alcanzado", isPresented: isPresented) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Llegaste al límite de hábitos activos de tu plan. Archiva uno para restaurar este.")
        }
    }
}
