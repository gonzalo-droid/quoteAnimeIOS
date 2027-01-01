import SwiftUI
import Combine

struct HabitDetailUiState {
    var habit: Habit?
    var completions: Set<Date> = []
    var streak: StreakState = StreakState()
    /// Any day inside the month being shown; the grid normalises it.
    var visibleMonth: Date = Date()
    /// Last day tapped — echoed back in the callout under the heatmap.
    var selectedDate: Date?
    var isLoading: Bool = true
    /// Set once archiving or deleting completes, so the screen can pop itself.
    var shouldDismiss: Bool = false
    /// Restoring was refused: the plan's limit of active habits is reached.
    var isShowingLimitMessage: Bool = false
}

/// Mirrors Android's `HabitDetailViewModel`, including what happens after each action:
/// archiving and deleting close the screen (the habit leaves the list you came from), while
/// restoring keeps it open and just flips the menu back to "Archivar".
@MainActor
final class HabitDetailViewModel: ObservableObject {
    @Published var uiState = HabitDetailUiState()

    private let habitId: String
    private let repository: HabitRepository
    private let toggleHabitCompletionUseCase: ToggleHabitCompletionUseCase
    private let archiveHabitUseCase: ArchiveHabitUseCase
    private let unarchiveHabitUseCase: UnarchiveHabitUseCase
    private let deleteHabitUseCase: DeleteHabitUseCase
    private let habitReminderScheduler: HabitReminderScheduling
    private let routineWidgetRefresher: RoutineWidgetRefreshing
    private let calculateStreak: CalculateStreakUseCase
    private let premiumGate: PremiumGate
    private var premiumChanges: AnyCancellable?
    private let calendar: Calendar
    /// Injected so the screen can be tested at a fixed date, the same reason Android's view
    /// model takes a `Clock`.
    private let today: Date
    private let analytics: RoutineAnalytics
    /// `habit_detail_opened` once per visit — `onAppear` fires again when the editor is popped.
    private var didTrackOpen = false

    init(
        habitId: String,
        repository: HabitRepository,
        toggleHabitCompletionUseCase: ToggleHabitCompletionUseCase,
        archiveHabitUseCase: ArchiveHabitUseCase,
        unarchiveHabitUseCase: UnarchiveHabitUseCase,
        deleteHabitUseCase: DeleteHabitUseCase,
        habitReminderScheduler: HabitReminderScheduling,
        routineWidgetRefresher: RoutineWidgetRefreshing,
        premiumGate: PremiumGate,
        today: Date = Date(),
        calendar: Calendar = .current,
        analytics: RoutineAnalytics = NoopRoutineAnalytics()
    ) {
        self.habitId = habitId
        self.repository = repository
        self.toggleHabitCompletionUseCase = toggleHabitCompletionUseCase
        self.archiveHabitUseCase = archiveHabitUseCase
        self.unarchiveHabitUseCase = unarchiveHabitUseCase
        self.deleteHabitUseCase = deleteHabitUseCase
        self.habitReminderScheduler = habitReminderScheduler
        self.routineWidgetRefresher = routineWidgetRefresher
        self.calculateStreak = CalculateStreakUseCase(calendar: calendar)
        self.calendar = calendar
        self.today = today
        self.analytics = analytics
        self.premiumGate = premiumGate
        self.uiState.visibleMonth = today
        // The streak protector comes and goes with Premium.
        premiumChanges = premiumGate.isPremiumPublisher
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in Task { await self?.load() } }
    }

    var currentCalendar: Calendar { calendar }
    var currentToday: Date { today }

    func onAppear() {
        if !didTrackOpen {
            didTrackOpen = true
            analytics.trackHabitDetailOpened()
        }
        Task { await load() }
    }

    /// The calendar already refuses to tap an unmarkable day, so a rejection here means the
    /// habit changed underneath us (deleted elsewhere, its end date moved). Nothing to report
    /// to the user — reloading puts the screen back in sync.
    func onDayTap(_ date: Date) {
        Task {
            do {
                let completed = try await toggleHabitCompletionUseCase.execute(habitId: habitId, date: date, today: today)
                uiState.selectedDate = calendar.startOfDay(for: date)
                if completed {
                    analytics.trackHabitCompleted(
                        habitId: habitId,
                        isRetroactive: !calendar.isDate(date, inSameDayAs: today),
                        source: .app
                    )
                }
            } catch {
                print("[HabitDetailViewModel] toggle rechazado: \(error)")
            }
            await load()
            await routineWidgetRefresher.refresh()
        }
    }

    func onMonthChanged(by months: Int) {
        uiState.visibleMonth = CalendarMonthGrid.month(uiState.visibleMonth, offsetBy: months, calendar: calendar)
    }

    func onArchive() {
        let habit = uiState.habit
        Task {
            do {
                try await archiveHabitUseCase.execute(id: habitId)
                await habitReminderScheduler.cancel(habitId: habitId)
                if let habit {
                    analytics.trackHabitArchived(createdAt: habit.createdAt, now: today)
                }
                await routineWidgetRefresher.refresh()
                uiState.shouldDismiss = true
            } catch {
                print("[HabitDetailViewModel] archive error: \(error)")
            }
        }
    }

    func onUnarchive() {
        Task {
            do {
                try await unarchiveHabitUseCase.execute(id: habitId)
                if let restored = try await repository.fetchHabit(id: habitId) {
                    await habitReminderScheduler.schedule(habit: restored)
                }
                await load()
                await routineWidgetRefresher.refresh()
            } catch UnarchiveHabitError.habitLimitReached {
                uiState.isShowingLimitMessage = true
            } catch {
                print("[HabitDetailViewModel] unarchive error: \(error)")
            }
        }
    }

    /// Permanent, unlike archiving — the screen must confirm before calling this.
    func onDelete() {
        Task {
            do {
                try await deleteHabitUseCase.execute(id: habitId)
                await habitReminderScheduler.cancel(habitId: habitId)
                await routineWidgetRefresher.refresh()
                uiState.shouldDismiss = true
            } catch {
                print("[HabitDetailViewModel] delete error: \(error)")
            }
        }
    }

    private func load() async {
        do {
            let habit = try await repository.fetchHabit(id: habitId)
            let dates = try await repository.fetchCompletions(habitId: habitId)
            uiState.habit = habit
            uiState.completions = Set(dates.map { calendar.startOfDay(for: $0) })
            uiState.streak = calculateStreak.execute(
                dates: dates, today: today, protectedGapsPerMonth: premiumGate.protectedGapsPerMonth
            )
        } catch {
            print("[HabitDetailViewModel] load error: \(error)")
        }
        uiState.isLoading = false
    }
}
