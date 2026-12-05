import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/calendar_models.dart';
import '../../domain/calendar_schedule_calculator.dart';
import 'routine_provider.dart';

/// Data atualmente selecionada na aba Calendário (normalizada 00:00:00).
final calendarSelectedDateProvider = StateProvider<DateTime>(
  (ref) => CalendarScheduleCalculator.normalizeDate(DateTime.now()),
);

/// Primeiro dia do mês atualmente focado no calendário (YYYY-MM-01).
final calendarFocusedMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, 1);
});

/// Modo de visualização atual do calendário (grade mensal ou tira semanal).
final calendarViewModeProvider = StateProvider<CalendarViewMode>(
  (ref) => CalendarViewMode.month,
);

/// Resumo reativo completo da grade mensal + métricas agregadas do mês focado.
final calendarMonthSummaryProvider = Provider<CalendarMonthSummary>((ref) {
  final focusedMonth = ref.watch(calendarFocusedMonthProvider);
  final routines = ref.watch(routineListProvider);
  final checkins = ref.watch(habitCheckinProvider);
  final focusHistory = ref.watch(focusTimeHistoryProvider);

  return CalendarScheduleCalculator.buildMonthSummary(
    year: focusedMonth.year,
    month: focusedMonth.month,
    routines: routines,
    checkins: checkins,
    focusSecondsByDate: focusHistory,
  );
});

/// Agenda cronológica reativa das rotinas previstas para a data selecionada.
final calendarSelectedDayEntriesProvider = Provider<List<CalendarRoutineEntry>>((ref) {
  final selectedDate = ref.watch(calendarSelectedDateProvider);
  final routines = ref.watch(routineListProvider);
  final checkins = ref.watch(habitCheckinProvider);

  return CalendarScheduleCalculator.buildDayEntries(
    date: selectedDate,
    routines: routines,
    checkins: checkins,
  );
});

/// Tempo de foco acumulado (em segundos) na data atualmente selecionada.
final calendarSelectedDayFocusSecondsProvider = Provider<int>((ref) {
  final selectedDate = ref.watch(calendarSelectedDateProvider);
  final focusHistory = ref.watch(focusTimeHistoryProvider);
  final key = CalendarScheduleCalculator.dateKey(selectedDate);
  return focusHistory[key] ?? 0;
});
