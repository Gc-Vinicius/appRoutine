import 'package:app_routine/core/theme/app_colors.dart';
import 'package:app_routine/core/theme/theme_provider.dart';
import 'package:app_routine/features/routine/data/routine_repository.dart';
import 'package:app_routine/features/routine/domain/calendar_models.dart';
import 'package:app_routine/features/routine/domain/calendar_schedule_calculator.dart';
import 'package:app_routine/features/routine/domain/habit_checkin_model.dart';
import 'package:app_routine/features/routine/domain/routine_model.dart';
import 'package:app_routine/features/routine/presentation/providers/calendar_provider.dart';
import 'package:app_routine/features/routine/presentation/providers/routine_provider.dart';
import 'package:app_routine/features/routine/presentation/screens/calendar_screen.dart';
import 'package:app_routine/features/routine/presentation/widgets/calendar/calendar_day_agenda.dart';
import 'package:app_routine/features/routine/presentation/widgets/calendar/calendar_month_grid.dart';
import 'package:app_routine/features/routine/presentation/widgets/calendar/calendar_monthly_metrics_card.dart';
import 'package:app_routine/features/routine/presentation/widgets/calendar/calendar_week_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRoutineRepository implements RoutineRepository {
  final List<RoutineModel> _routines;

  _FakeRoutineRepository([List<RoutineModel> initial = const []])
      : _routines = List<RoutineModel>.from(initial);

  @override
  Future<List<RoutineModel>> getRoutines() async => List.unmodifiable(_routines);

  @override
  Future<RoutineModel> saveRoutine(RoutineModel routine) async {
    final index = _routines.indexWhere(
      (item) => routine.id != null && item.id == routine.id,
    );
    if (index >= 0) {
      _routines[index] = routine;
    } else {
      _routines.add(routine);
    }
    return routine;
  }

  @override
  Future<void> deleteRoutine(int id) async {
    _routines.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> toggleRoutineActive(int id, bool isActive) async {
    final index = _routines.indexWhere((item) => item.id == id);
    if (index >= 0) {
      _routines[index] = _routines[index].copyWith(isActive: isActive);
    }
  }

  @override
  Future<void> toggleSkipNext(int id) async {}

  @override
  Future<void> reloadFromStorage() async {}

  @override
  Future<List<RoutineModel>> cleanExpiredOneShotRoutines() async => const [];
}

class _FakeHabitCheckinNotifier extends HabitCheckinNotifier {
  _FakeHabitCheckinNotifier([List<HabitCheckinModel> initial = const []]) {
    state = List<HabitCheckinModel>.from(initial);
  }

  @override
  Future<void> loadCheckins() async {}
}

class _FakeFocusTimeHistoryNotifier extends FocusTimeHistoryNotifier {
  _FakeFocusTimeHistoryNotifier([Map<String, int> initial = const {}]) {
    state = Map<String, int>.from(initial);
  }

  @override
  Future<void> loadHistory() async {}
}

List<Override> _baseCalendarOverrides({
  List<RoutineModel> routines = const [],
  List<HabitCheckinModel> checkins = const [],
  Map<String, int> focusHistory = const {},
  AppThemePalette themePalette = AppThemePalette.amoledMonocromatico,
}) {
  return [
    initialThemePaletteProvider.overrideWithValue(themePalette),
    routineRepositoryProvider.overrideWithValue(_FakeRoutineRepository(routines)),
    habitCheckinProvider.overrideWith(
      (ref) => _FakeHabitCheckinNotifier(checkins),
    ),
    focusTimeHistoryProvider.overrideWith(
      (ref) => _FakeFocusTimeHistoryNotifier(focusHistory),
    ),
  ];
}

void main() {
  group('CalendarScheduleCalculator — Grid & Week', () {
    test('buildMonthGridDays handles 28, 29 (leap), 30, 31-day months and year rollover', () {
      const testCases = <(int, int, int)>[
        (2026, 2, 28), // Fevereiro 2026 (não bissexto)
        (2024, 2, 29), // Fevereiro 2024 (bissexto)
        (2026, 4, 30), // Abril 2026 (30 dias)
        (2026, 1, 31), // Janeiro 2026 (31 dias)
        (2026, 12, 31), // Dezembro 2026 (virada de ano Dez -> Jan)
      ];

      for (final (year, month, expectedMonthDays) in testCases) {
        final days = CalendarScheduleCalculator.buildMonthGridDays(year, month);

        expect(days.length % 7, equals(0), reason: '$year-$month must be multiple of 7');
        expect(
          days.length == 35 || days.length == 42,
          isTrue,
          reason: '$year-$month grid must have 35 or 42 cells',
        );
        expect(days.first.weekday, equals(DateTime.monday));
        expect(days.last.weekday, equals(DateTime.sunday));

        // Verifica continuidade exata de datas consecutivas sem saltos
        for (int i = 1; i < days.length; i++) {
          final expectedNext = DateTime(
            days[i - 1].year,
            days[i - 1].month,
            days[i - 1].day + 1,
          );
          expect(
            CalendarScheduleCalculator.isSameDay(days[i], expectedNext),
            isTrue,
          );
        }

        // Todos os dias do mês focado devem estar presentes
        final inMonthDays =
            days.where((d) => d.year == year && d.month == month).toList();
        expect(inMonthDays.length, equals(expectedMonthDays));
        expect(inMonthDays.first.day, equals(1));
        expect(inMonthDays.last.day, equals(expectedMonthDays));
      }

      // Valida explicitamente virada de ano em Dezembro 2026 -> Janeiro 2027
      final dec2026 = CalendarScheduleCalculator.buildMonthGridDays(2026, 12);
      expect(dec2026.first, equals(DateTime(2026, 11, 30)));
      expect(dec2026.last, equals(DateTime(2027, 1, 3)));
      expect(dec2026.any((d) => d.year == 2027 && d.month == 1 && d.day == 1), isTrue);
    });

    test('buildWeekDays handles month and year boundaries without invalid days', () {
      // 01/12/2026 (Terça-feira) -> deve gerar 30/11/2026 (Seg) .. 06/12/2026 (Dom)
      final decStartWeek =
          CalendarScheduleCalculator.buildWeekDays(DateTime(2026, 12, 1));

      expect(decStartWeek.length, equals(7));
      expect(decStartWeek.first, equals(DateTime(2026, 11, 30)));
      expect(decStartWeek.first.weekday, equals(DateTime.monday));
      expect(decStartWeek.last, equals(DateTime(2026, 12, 6)));
      expect(decStartWeek.last.weekday, equals(DateTime.sunday));

      for (final day in decStartWeek) {
        expect(day.day, greaterThanOrEqualTo(1));
        expect(day.day, lessThanOrEqualTo(31));
      }

      // Virada de ano: 31/12/2026 (Quinta) -> 28/12/2026 (Seg) .. 03/01/2027 (Dom)
      final yearRolloverWeek =
          CalendarScheduleCalculator.buildWeekDays(DateTime(2026, 12, 31));
      expect(yearRolloverWeek.length, equals(7));
      expect(yearRolloverWeek.first, equals(DateTime(2026, 12, 28)));
      expect(yearRolloverWeek.last, equals(DateTime(2027, 1, 3)));
    });
  });

  group('CalendarScheduleCalculator — Projection & Heatmap', () {
    test('occursOnDate respects weekdays, createdAt cutoff, explicit checkins, periodic and punctual', () {
      // Criada em 10/06/2026 (Quarta-feira)
      final recurring = RoutineModel(
        id: 1,
        title: 'Correr',
        body: '5km',
        type: RoutineType.recurring,
        hour: 7,
        minute: 0,
        weekdays: const [DateTime.monday, DateTime.wednesday, DateTime.friday],
        isActive: true,
        createdAt: DateTime(2026, 6, 10, 8, 30),
      );

      // Mesma data da criação (Quarta) -> true
      expect(
        CalendarScheduleCalculator.occursOnDate(recurring, DateTime(2026, 6, 10)),
        isTrue,
      );
      // Quinta-feira após criação (fora de weekdays) -> false
      expect(
        CalendarScheduleCalculator.occursOnDate(recurring, DateTime(2026, 6, 11)),
        isFalse,
      );
      // Sexta-feira após criação -> true
      expect(
        CalendarScheduleCalculator.occursOnDate(recurring, DateTime(2026, 6, 12)),
        isTrue,
      );
      // Segunda anterior à criação sem check-in -> false
      expect(
        CalendarScheduleCalculator.occursOnDate(recurring, DateTime(2026, 6, 8)),
        isFalse,
      );
      // Segunda anterior à criação COM check-in explícito -> true
      expect(
        CalendarScheduleCalculator.occursOnDate(
          recurring,
          DateTime(2026, 6, 8),
          completedDateKeysForRoutine: const {'2026-06-08'},
        ),
        isTrue,
      );

      // Periódica projeta diariamente a partir de createdAt
      final periodic = RoutineModel(
        id: 2,
        title: 'Beber Água',
        body: '250ml',
        type: RoutineType.periodic,
        hour: 8,
        minute: 0,
        intervalMinutes: 120,
        windowStartHour: 8,
        windowEndHour: 20,
        isActive: true,
        createdAt: DateTime(2026, 6, 10, 9, 0),
      );
      expect(
        CalendarScheduleCalculator.occursOnDate(periodic, DateTime(2026, 6, 9)),
        isFalse,
      );
      expect(
        CalendarScheduleCalculator.occursOnDate(periodic, DateTime(2026, 6, 10)),
        isTrue,
      );
      expect(
        CalendarScheduleCalculator.occursOnDate(periodic, DateTime(2026, 6, 14)),
        isTrue,
      );

      // Pontual projeta apenas na punctualDate, mesmo quando inativa no passado
      final punctualInactive = RoutineModel(
        id: 3,
        title: 'Consulta Médica',
        body: 'Retorno',
        type: RoutineType.punctual,
        hour: 15,
        minute: 0,
        punctualDate: DateTime(2026, 6, 5, 15, 0),
        isActive: false,
        createdAt: DateTime(2026, 6, 1, 10, 0),
      );
      expect(
        CalendarScheduleCalculator.occursOnDate(
          punctualInactive,
          DateTime(2026, 6, 5),
        ),
        isTrue,
      );
      expect(
        CalendarScheduleCalculator.occursOnDate(
          punctualInactive,
          DateTime(2026, 6, 6),
        ),
        isFalse,
      );
    });

    test('isSkippedOnDate detects future occurrence within skippedUntil window', () {
      final referenceNow = DateTime(2026, 6, 10, 8, 0);
      final skippedRoutine = RoutineModel(
        id: 4,
        title: 'Meditar',
        body: '10 minutos',
        type: RoutineType.recurring,
        hour: 9,
        minute: 0,
        weekdays: const [1, 2, 3, 4, 5, 6, 7],
        skippedUntil: DateTime(2026, 6, 11, 9, 5),
        createdAt: DateTime(2026, 6, 1),
      );

      // Hoje às 09:00 está entre now (08:00) e skippedUntil -> skipped
      expect(
        CalendarScheduleCalculator.isSkippedOnDate(
          skippedRoutine,
          DateTime(2026, 6, 10),
          now: referenceNow,
        ),
        isTrue,
      );
      // Amanhã às 09:00 está dentro de skippedUntil -> skipped
      expect(
        CalendarScheduleCalculator.isSkippedOnDate(
          skippedRoutine,
          DateTime(2026, 6, 11),
          now: referenceNow,
        ),
        isTrue,
      );
      // Depois de amanhã às 09:00 ultrapassa skippedUntil -> false
      expect(
        CalendarScheduleCalculator.isSkippedOnDate(
          skippedRoutine,
          DateTime(2026, 6, 12),
          now: referenceNow,
        ),
        isFalse,
      );
      // Data passada nunca é marcada como pulada
      expect(
        CalendarScheduleCalculator.isSkippedOnDate(
          skippedRoutine,
          DateTime(2026, 6, 9),
          now: referenceNow,
        ),
        isFalse,
      );
    });

    test('computeHeatmapLevel respects exact thresholds and always returns none for future', () {
      expect(
        CalendarScheduleCalculator.computeHeatmapLevel(
          scheduledCount: 3,
          completedCount: 0,
          isFuture: false,
        ),
        equals(HeatmapLevel.none),
      );
      expect(
        CalendarScheduleCalculator.computeHeatmapLevel(
          scheduledCount: 1,
          completedCount: 0,
          isFuture: false,
        ),
        equals(HeatmapLevel.none),
      );
      expect(
        CalendarScheduleCalculator.computeHeatmapLevel(
          scheduledCount: 3,
          completedCount: 1,
          isFuture: false,
        ),
        equals(HeatmapLevel.low),
      );
      expect(
        CalendarScheduleCalculator.computeHeatmapLevel(
          scheduledCount: 4,
          completedCount: 2,
          isFuture: false,
        ),
        equals(HeatmapLevel.medium),
      );
      expect(
        CalendarScheduleCalculator.computeHeatmapLevel(
          scheduledCount: 5,
          completedCount: 4,
          isFuture: false,
        ),
        equals(HeatmapLevel.high),
      );
      expect(
        CalendarScheduleCalculator.computeHeatmapLevel(
          scheduledCount: 3,
          completedCount: 3,
          isFuture: false,
        ),
        equals(HeatmapLevel.perfect),
      );
      expect(
        CalendarScheduleCalculator.computeHeatmapLevel(
          scheduledCount: 3,
          completedCount: 3,
          isFuture: true,
        ),
        equals(HeatmapLevel.none),
      );
    });

    test('buildDayEntries sorts chronologically with title tiebreak and sets exact statuses', () {
      final now = DateTime(2026, 6, 10, 8, 0); // Quarta-feira
      final routines = [
        RoutineModel(
          id: 1,
          title: 'Zumba',
          body: 'Cardio',
          type: RoutineType.recurring,
          hour: 9,
          minute: 0,
          weekdays: const [1, 2, 3, 4, 5, 6, 7],
          createdAt: DateTime(2026, 6, 1),
        ),
        RoutineModel(
          id: 2,
          title: 'Alongamento',
          body: 'Mobilidade',
          type: RoutineType.recurring,
          hour: 9,
          minute: 0,
          weekdays: const [1, 2, 3, 4, 5, 6, 7],
          skippedUntil: DateTime(2026, 6, 10, 9, 5),
          createdAt: DateTime(2026, 6, 1),
        ),
        RoutineModel(
          id: 3,
          title: 'Acordar & Água',
          body: 'Hidratação',
          type: RoutineType.recurring,
          hour: 6,
          minute: 30,
          weekdays: const [1, 2, 3, 4, 5, 6, 7],
          createdAt: DateTime(2026, 6, 1),
        ),
      ];

      final checkins = [
        HabitCheckinModel(
          routineId: 3,
          date: DateTime(2026, 6, 10),
          completedAt: DateTime(2026, 6, 10, 6, 35),
        ),
      ];

      // Hoje: 06:30 completed, 09:00 Alongamento skipped, 09:00 Zumba pending
      final todayEntries = CalendarScheduleCalculator.buildDayEntries(
        date: DateTime(2026, 6, 10),
        routines: routines,
        checkins: checkins,
        now: now,
      );

      expect(todayEntries.length, equals(3));
      expect(todayEntries[0].routine.title, equals('Acordar & Água'));
      expect(todayEntries[0].status, equals(CalendarEntryStatus.completed));
      expect(todayEntries[1].routine.title, equals('Alongamento'));
      expect(todayEntries[1].status, equals(CalendarEntryStatus.skipped));
      expect(todayEntries[2].routine.title, equals('Zumba'));
      expect(todayEntries[2].status, equals(CalendarEntryStatus.pending));

      // Passado (09/06/2026) sem check-ins -> todos missed
      final pastEntries = CalendarScheduleCalculator.buildDayEntries(
        date: DateTime(2026, 6, 9),
        routines: routines,
        checkins: checkins,
        now: now,
      );
      expect(pastEntries.length, equals(3));
      expect(
        pastEntries.every((e) => e.status == CalendarEntryStatus.missed),
        isTrue,
      );

      // Futuro (12/06/2026) -> todos scheduled
      final futureEntries = CalendarScheduleCalculator.buildDayEntries(
        date: DateTime(2026, 6, 12),
        routines: routines,
        checkins: checkins,
        now: now,
      );
      expect(futureEntries.length, equals(3));
      expect(
        futureEntries.every((e) => e.status == CalendarEntryStatus.scheduled),
        isTrue,
      );
    });

    test('buildMonthSummary computes monthlyComplianceRate, perfectDaysCount up to today and aggregates focusSeconds', () {
      // Hoje = 03/06/2026 (Quarta-feira)
      final now = DateTime(2026, 6, 3, 12, 0);
      final routines = [
        RoutineModel(
          id: 10,
          title: 'Rotina A',
          body: 'A',
          type: RoutineType.recurring,
          hour: 8,
          minute: 0,
          weekdays: const [1, 2, 3, 4, 5, 6, 7],
          createdAt: DateTime(2026, 6, 1),
        ),
        RoutineModel(
          id: 11,
          title: 'Rotina B',
          body: 'B',
          type: RoutineType.recurring,
          hour: 18,
          minute: 0,
          weekdays: const [1, 2, 3, 4, 5, 6, 7],
          createdAt: DateTime(2026, 6, 1),
        ),
      ];

      // 01/06: 2/2 (perfeito)
      // 02/06: 1/2 (parcial)
      // 03/06 (hoje): 0/2
      // 04/06 (futuro): ignorado nas métricas e no heatmap
      final checkins = [
        HabitCheckinModel(
          routineId: 10,
          date: DateTime(2026, 6, 1),
          completedAt: DateTime(2026, 6, 1, 8, 5),
        ),
        HabitCheckinModel(
          routineId: 11,
          date: DateTime(2026, 6, 1),
          completedAt: DateTime(2026, 6, 1, 18, 5),
        ),
        HabitCheckinModel(
          routineId: 10,
          date: DateTime(2026, 6, 2),
          completedAt: DateTime(2026, 6, 2, 8, 5),
        ),
      ];

      const focusHistory = <String, int>{
        '2026-06-01': 3600,
        '2026-06-02': 1800,
      };

      final summary = CalendarScheduleCalculator.buildMonthSummary(
        year: 2026,
        month: 6,
        routines: routines,
        checkins: checkins,
        focusSecondsByDate: focusHistory,
        now: now,
      );

      // 3 dias úteis até hoje * 2 rotinas = 6 agendadas; 3 concluídas => 50%
      expect(summary.totalScheduledUpToToday, equals(6));
      expect(summary.totalCompletedUpToToday, equals(3));
      expect(summary.monthlyComplianceRate, closeTo(0.5, 0.0001));
      expect(summary.perfectDaysCount, equals(1));

      final day1 = summary.summaryForDate(DateTime(2026, 6, 1));
      final day2 = summary.summaryForDate(DateTime(2026, 6, 2));
      final day4 = summary.summaryForDate(DateTime(2026, 6, 4));

      expect(day1, isNotNull);
      expect(day1!.heatmapLevel, equals(HeatmapLevel.perfect));
      expect(day1.focusSeconds, equals(3600));

      expect(day2, isNotNull);
      expect(day2!.heatmapLevel, equals(HeatmapLevel.medium));
      expect(day2.focusSeconds, equals(1800));

      expect(day4, isNotNull);
      expect(day4!.isFuture, isTrue);
      expect(day4.scheduledCount, equals(2));
      expect(day4.completedCount, equals(0));
      expect(day4.heatmapLevel, equals(HeatmapLevel.none));
    });
  });

  group('CalendarScreen & Calendar Widgets — Widget Tests', () {
    testWidgets('CalendarScreen renders month grid and switches to week strip on tapping Sem', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _baseCalendarOverrides(),
          child: const MaterialApp(
            home: CalendarScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CalendarMonthGrid), findsOneWidget);
      final crossFadeBefore =
          tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
      expect(crossFadeBefore.crossFadeState, equals(CrossFadeState.showFirst));

      await tester.tap(find.text('Sem'));
      await tester.pumpAndSettle();

      final crossFadeAfter =
          tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
      expect(crossFadeAfter.crossFadeState, equals(CrossFadeState.showSecond));
      expect(find.byType(CalendarWeekStrip), findsOneWidget);
      expect(find.byTooltip('Semana anterior'), findsOneWidget);
      expect(find.byTooltip('Próxima semana'), findsOneWidget);
    });

    testWidgets('CalendarScreen renders without errors in dark and light palettes', (tester) async {
      // Paleta escura (amoledMonocromatico)
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('dark-calendar'),
          overrides: _baseCalendarOverrides(
            themePalette: AppThemePalette.amoledMonocromatico,
          ),
          child: const MaterialApp(
            home: CalendarScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      final darkScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(
        darkScaffold.backgroundColor,
        equals(AppPalettes.amoledMonocromatico.background),
      );

      // Paleta clara (brisaCosteira)
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('light-calendar'),
          overrides: _baseCalendarOverrides(
            themePalette: AppThemePalette.brisaCosteira,
          ),
          child: const MaterialApp(
            home: CalendarScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      final lightScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(
        lightScaffold.backgroundColor,
        equals(AppPalettes.brisaCosteira.background),
      );
    });

    testWidgets('CalendarDayAgenda displays routines, focus chip, triggers callbacks and shows empty state', (tester) async {
      final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
      final routine = RoutineModel(
        id: 77,
        title: 'Leitura Matinal',
        body: '20 páginas',
        type: RoutineType.recurring,
        category: RoutineCategory.study,
        hour: 7,
        minute: 30,
        weekdays: const [1, 2, 3, 4, 5, 6, 7],
        createdAt: today,
      );
      final entry = CalendarRoutineEntry(
        routine: routine,
        date: today,
        isCompleted: false,
        isSkipped: false,
        status: CalendarEntryStatus.pending,
      );

      CalendarRoutineEntry? toggledEntry;
      CalendarRoutineEntry? actionEntry;
      bool createCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CalendarDayAgenda(
                palette: AppPalettes.amoledMonocromatico,
                selectedDate: today,
                entries: [entry],
                focusSeconds: 3600,
                onToggleCheckin: (e) => toggledEntry = e,
                onOpenActions: (e) => actionEntry = e,
                onCreateRoutine: () => createCalled = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('07:30 • Leitura Matinal'), findsOneWidget);
      expect(find.text('Pendente'), findsOneWidget);
      expect(find.text('1h'), findsOneWidget);

      await tester.tap(find.text('07:30 • Leitura Matinal'));
      expect(toggledEntry, equals(entry));

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      expect(actionEntry, equals(entry));

      // Valida formatação com horas e minutos (5400s -> 1h 30m)
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CalendarDayAgenda(
                palette: AppPalettes.amoledMonocromatico,
                selectedDate: today,
                entries: [entry],
                focusSeconds: 5400,
                onToggleCheckin: (_) {},
                onOpenActions: (_) {},
                onCreateRoutine: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('1h 30m'), findsOneWidget);

      // Empty state
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CalendarDayAgenda(
                palette: AppPalettes.amoledMonocromatico,
                selectedDate: today,
                entries: const [],
                focusSeconds: 0,
                onToggleCheckin: (_) {},
                onOpenActions: (_) {},
                onCreateRoutine: () => createCalled = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Nenhuma rotina para este dia.'), findsOneWidget);
      await tester.tap(find.text('Agendar rotina nesta data'));
      expect(createCalled, isTrue);
    });

    testWidgets('CalendarMonthlyMetricsCard displays compliance rate, perfect days and streak/record', (tester) async {
      const monthSummary = CalendarMonthSummary(
        year: 2026,
        month: 6,
        daysByKey: {},
        monthlyComplianceRate: 0.75,
        perfectDaysCount: 4,
        totalScheduledUpToToday: 8,
        totalCompletedUpToToday: 6,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CalendarMonthlyMetricsCard(
              palette: AppPalettes.amoledMonocromatico,
              monthSummary: monthSummary,
              currentStreak: 5,
              recordStreak: 12,
            ),
          ),
        ),
      );

      expect(find.text('CONSISTÊNCIA'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('6/8 feitos'), findsOneWidget);
      expect(find.text('DIAS PERFEITOS'), findsOneWidget);
      expect(find.text('4d'), findsOneWidget);
      expect(find.text('SEQUÊNCIA'), findsOneWidget);
      expect(find.text('5d'), findsOneWidget);
      expect(find.text('Recorde: 12d'), findsOneWidget);
    });

    testWidgets('CalendarScreen blocks check-in on future date and displays feedback SnackBar', (tester) async {
      final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
      final futureDate = DateTime(today.year, today.month, today.day + 2);
      final futureRoutine = RoutineModel(
        id: 99,
        title: 'Revisão Semanal',
        body: 'Planejar próximas entregas',
        type: RoutineType.punctual,
        hour: 10,
        minute: 0,
        punctualDate: futureDate,
        createdAt: today,
      );
      final futureEntry = CalendarRoutineEntry(
        routine: futureRoutine,
        date: futureDate,
        isCompleted: false,
        isSkipped: false,
        status: CalendarEntryStatus.scheduled,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._baseCalendarOverrides(routines: [futureRoutine]),
            calendarSelectedDateProvider.overrideWith((ref) => futureDate),
            calendarFocusedMonthProvider.overrideWith(
              (ref) => DateTime(futureDate.year, futureDate.month, 1),
            ),
            calendarSelectedDayEntriesProvider.overrideWithValue([futureEntry]),
            calendarSelectedDayFocusSecondsProvider.overrideWithValue(0),
            calendarMonthSummaryProvider.overrideWithValue(
              CalendarMonthSummary(
                year: futureDate.year,
                month: futureDate.month,
                daysByKey: const {},
                monthlyComplianceRate: null,
                perfectDaysCount: 0,
                totalScheduledUpToToday: 0,
                totalCompletedUpToToday: 0,
              ),
            ),
          ],
          child: const MaterialApp(
            home: CalendarScreen(),
          ),
        ),
      );
      await tester.pump();

      final itemFinder = find.text('10:00 • Revisão Semanal');
      await tester.scrollUntilVisible(
        itemFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(itemFinder);
      await tester.pump();
      expect(itemFinder, findsOneWidget);

      await tester.tap(itemFinder);
      await tester.pump();

      expect(
        find.text('Check-in disponível apenas a partir do dia agendado.'),
        findsOneWidget,
      );
    });
  });
}
