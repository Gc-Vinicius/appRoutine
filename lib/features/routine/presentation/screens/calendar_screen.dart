import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../domain/calendar_models.dart';
import '../../domain/calendar_schedule_calculator.dart';
import '../../domain/routine_model.dart';
import '../providers/calendar_provider.dart';
import '../providers/routine_provider.dart';
import '../widgets/calendar/calendar_day_agenda.dart';
import '../widgets/calendar/calendar_header.dart';
import '../widgets/calendar/calendar_month_grid.dart';
import '../widgets/calendar/calendar_monthly_metrics_card.dart';
import '../widgets/calendar/calendar_reschedule_sheet.dart';
import '../widgets/calendar/calendar_week_strip.dart';
import 'create_routine_screen.dart';

class CalendarScreen extends ConsumerWidget {
  final VoidCallback? onNavigateToHome;
  final VoidCallback? onMenuPressed;

  const CalendarScreen({
    super.key,
    this.onNavigateToHome,
    this.onMenuPressed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(currentPaletteProvider);
    final selectedDate = ref.watch(calendarSelectedDateProvider);
    final focusedMonth = ref.watch(calendarFocusedMonthProvider);
    final viewMode = ref.watch(calendarViewModeProvider);
    final monthSummary = ref.watch(calendarMonthSummaryProvider);
    final dayEntries = ref.watch(calendarSelectedDayEntriesProvider);
    final dayFocusSeconds = ref.watch(calendarSelectedDayFocusSecondsProvider);

    // Observa check-ins para recalcular streaks reativamente
    ref.watch(habitCheckinProvider);
    final checkinNotifier = ref.read(habitCheckinProvider.notifier);
    final currentStreak = checkinNotifier.getOverallCurrentStreak();
    final recordStreak = checkinNotifier.getOverallRecordStreak();

    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final isSelectedToday =
        CalendarScheduleCalculator.isSameDay(selectedDate, today);
    final isFocusedCurrentMonth =
        focusedMonth.year == today.year && focusedMonth.month == today.month;
    final showTodayButton = !isSelectedToday || !isFocusedCurrentMonth;

    void selectDate(DateTime rawDate) {
      final normalized = CalendarScheduleCalculator.normalizeDate(rawDate);
      ref.read(calendarSelectedDateProvider.notifier).state = normalized;
      if (normalized.year != focusedMonth.year ||
          normalized.month != focusedMonth.month) {
        ref.read(calendarFocusedMonthProvider.notifier).state =
            DateTime(normalized.year, normalized.month, 1);
      }
    }

    void goToToday() {
      ref.read(calendarSelectedDateProvider.notifier).state = today;
      ref.read(calendarFocusedMonthProvider.notifier).state =
          DateTime(today.year, today.month, 1);
    }

    void shiftMonth(int deltaMonths) {
      final nextMonth = DateTime(
        focusedMonth.year,
        focusedMonth.month + deltaMonths,
        1,
      );
      ref.read(calendarFocusedMonthProvider.notifier).state = nextMonth;
      final isNextCurrentMonth =
          nextMonth.year == today.year && nextMonth.month == today.month;
      ref.read(calendarSelectedDateProvider.notifier).state =
          isNextCurrentMonth ? today : nextMonth;
    }

    void shiftWeek(int deltaDays) {
      final target = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day + deltaDays,
      );
      selectDate(target);
    }

    void openCreateForSelectedDate() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CreateRoutineScreen(
            initialDate: selectedDate,
            initialType: isSelectedToday ? null : RoutineType.punctual,
          ),
        ),
      );
    }

    Future<void> handleToggleCheckin(CalendarRoutineEntry entry) async {
      final normalizedEntryDate =
          CalendarScheduleCalculator.normalizeDate(entry.date);
      if (normalizedEntryDate.isAfter(today)) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Check-in disponível apenas a partir do dia agendado.',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        return;
      }

      final routineId = entry.routine.id;
      if (routineId == null) return;

      HapticFeedback.lightImpact();
      await ref
          .read(habitCheckinProvider.notifier)
          .toggleCheckinForDate(routineId, normalizedEntryDate);
    }

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 112),
          children: [
            CalendarHeader(
              palette: palette,
              focusedMonth: focusedMonth,
              showTodayButton: showTodayButton,
              viewMode: viewMode,
              onMenuPressed: onMenuPressed,
              onTodayPressed: goToToday,
              onViewModeChanged: (mode) {
                ref.read(calendarViewModeProvider.notifier).state = mode;
                if (mode == CalendarViewMode.week) {
                  ref.read(calendarFocusedMonthProvider.notifier).state =
                      DateTime(selectedDate.year, selectedDate.month, 1);
                }
              },
            ),
            const SizedBox(height: 16),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 220),
              crossFadeState: viewMode == CalendarViewMode.month
                  ? CrossFadeState.showFirst
                  : CrossFadeState.showSecond,
              firstChild: CalendarMonthGrid(
                palette: palette,
                focusedMonth: focusedMonth,
                selectedDate: selectedDate,
                monthSummary: monthSummary,
                onSelectDate: selectDate,
                onPreviousMonth: () => shiftMonth(-1),
                onNextMonth: () => shiftMonth(1),
              ),
              secondChild: CalendarWeekStrip(
                palette: palette,
                selectedDate: selectedDate,
                daySummaries: monthSummary.daysByKey,
                onSelectDate: selectDate,
                onPreviousWeek: () => shiftWeek(-7),
                onNextWeek: () => shiftWeek(7),
              ),
            ),
            const SizedBox(height: 16),
            CalendarMonthlyMetricsCard(
              palette: palette,
              monthSummary: monthSummary,
              currentStreak: currentStreak,
              recordStreak: recordStreak,
            ),
            const SizedBox(height: 20),
            CalendarDayAgenda(
              palette: palette,
              selectedDate: selectedDate,
              entries: dayEntries,
              focusSeconds: dayFocusSeconds,
              onToggleCheckin: handleToggleCheckin,
              onOpenActions: (entry) {
                CalendarRescheduleSheet.show(
                  context,
                  routine: entry.routine,
                  referenceDate: entry.date,
                );
              },
              onCreateRoutine: openCreateForSelectedDate,
            ),
          ],
        ),
      ),
    );
  }
}
