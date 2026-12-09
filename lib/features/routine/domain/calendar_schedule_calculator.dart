import 'calendar_models.dart';
import 'habit_checkin_model.dart';
import 'routine_model.dart';

/// Motor puro e determinístico de projeção de rotinas, grades de datas e heatmap.
class CalendarScheduleCalculator {
  const CalendarScheduleCalculator._();

  /// Normaliza um [DateTime] para 00:00:00 no calendário local.
  static DateTime normalizeDate(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  /// Formata uma data no padrão estável `YYYY-MM-DD`.
  static String dateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Verifica se duas instâncias de [DateTime] representam o mesmo dia do calendário.
  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  /// Constrói a grade mensal completa (35 ou 42 datas, sempre Seg..Dom).
  /// Usa aritmética direta de `DateTime(year, month, day)` para ser imune a viradas de
  /// mês/ano, anos bissextos e transições de horário de verão (DST).
  static List<DateTime> buildMonthGridDays(int year, int month) {
    final firstOfMonth = DateTime(year, month, 1);
    final lastOfMonth = DateTime(year, month + 1, 0);

    final leadingDays = firstOfMonth.weekday - DateTime.monday;
    final trailingDays = DateTime.sunday - lastOfMonth.weekday;
    var totalDays = leadingDays + lastOfMonth.day + trailingDays;
    if (totalDays < 35) {
      totalDays = 35;
    }

    final startDayOffset = 1 - leadingDays;
    return List<DateTime>.generate(
      totalDays,
      (index) => DateTime(year, month, startDayOffset + index),
    );
  }

  /// Constrói os 7 dias (Seg..Dom) da semana que contém [anchorDate].
  static List<DateTime> buildWeekDays(DateTime anchorDate) {
    final normalized = normalizeDate(anchorDate);
    final mondayOffset = normalized.weekday - DateTime.monday;
    return List<DateTime>.generate(
      7,
      (index) => DateTime(
        normalized.year,
        normalized.month,
        normalized.day - mondayOffset + index,
      ),
    );
  }

  /// Determina se [routine] ocorre na data [date].
  ///
  /// Regras:
  /// - `punctual`: ocorre quando `punctualDate` cai no mesmo dia (mesmo se inativa no passado).
  /// - `recurring`: exige `isActive` e `weekdays.contains(date.weekday)`; em datas anteriores
  ///   a `normalizeDate(createdAt)`, só aparece se houver check-in concluído explícito.
  /// - `periodic`: exige `isActive` e segue a mesma regra de corte por `createdAt`.
  static bool occursOnDate(
    RoutineModel routine,
    DateTime date, {
    Set<String>? completedDateKeysForRoutine,
  }) {
    final normalizedDate = normalizeDate(date);

    switch (routine.type) {
      case RoutineType.punctual:
        final punctual = routine.punctualDate;
        if (punctual == null) return false;
        return isSameDay(punctual, normalizedDate);

      case RoutineType.recurring:
        if (!routine.isActive) return false;
        if (!routine.weekdays.contains(normalizedDate.weekday)) return false;
        final createdDay = normalizeDate(routine.createdAt);
        if (normalizedDate.isBefore(createdDay)) {
          return completedDateKeysForRoutine?.contains(dateKey(normalizedDate)) ?? false;
        }
        return true;

      case RoutineType.periodic:
        if (!routine.isActive) return false;
        final createdDay = normalizeDate(routine.createdAt);
        if (normalizedDate.isBefore(createdDay)) {
          return completedDateKeysForRoutine?.contains(dateKey(normalizedDate)) ?? false;
        }
        return true;
    }
  }

  /// Verifica se a ocorrência de [routine] em [date] está coberta por `skippedUntil`.
  /// Apenas datas hoje ou futuras podem ser marcadas como puladas enquanto `now < skippedUntil`.
  static bool isSkippedOnDate(
    RoutineModel routine,
    DateTime date, {
    DateTime? now,
  }) {
    final skippedUntil = routine.skippedUntil;
    if (skippedUntil == null) return false;

    final referenceNow = now ?? DateTime.now();
    if (!referenceNow.isBefore(skippedUntil)) return false;

    final normalizedDate = normalizeDate(date);
    final today = normalizeDate(referenceNow);
    if (normalizedDate.isBefore(today)) return false;

    if (routine.type == RoutineType.periodic) {
      final interval =
          (routine.intervalMinutes != null && routine.intervalMinutes! > 0)
              ? routine.intervalMinutes!
              : 120;
      final startH = routine.windowStartHour ?? 8;
      final endH = routine.windowEndHour ?? 20;

      var slot = DateTime(
        normalizedDate.year,
        normalizedDate.month,
        normalizedDate.day,
        startH,
        0,
      );
      final endSlot = DateTime(
        normalizedDate.year,
        normalizedDate.month,
        normalizedDate.day,
        endH,
        0,
      );

      while (!slot.isAfter(endSlot)) {
        if (!slot.isBefore(referenceNow) && !slot.isAfter(skippedUntil)) {
          return true;
        }
        slot = slot.add(Duration(minutes: interval));
      }
      return false;
    }

    final occurrence = DateTime(
      normalizedDate.year,
      normalizedDate.month,
      normalizedDate.day,
      routine.hour,
      routine.minute,
    );

    if (!occurrence.isBefore(referenceNow) && !occurrence.isAfter(skippedUntil)) {
      return true;
    }

    return false;
  }

  /// Calcula o nível de intensidade do heatmap (5 faixas).
  static HeatmapLevel computeHeatmapLevel({
    required int scheduledCount,
    required int completedCount,
    required bool isFuture,
  }) {
    if (isFuture || scheduledCount <= 0 || completedCount <= 0) {
      return HeatmapLevel.none;
    }

    final rate = (completedCount / scheduledCount).clamp(0.0, 1.0).toDouble();
    if (rate >= 1.0) return HeatmapLevel.perfect;
    if (rate >= 0.8) return HeatmapLevel.high;
    if (rate >= 0.4) return HeatmapLevel.medium;
    return HeatmapLevel.low;
  }

  /// Monta a agenda cronológica de uma data específica com o status contextual de cada rotina.
  static List<CalendarRoutineEntry> buildDayEntries({
    required DateTime date,
    required List<RoutineModel> routines,
    required List<HabitCheckinModel> checkins,
    DateTime? now,
  }) {
    final referenceNow = now ?? DateTime.now();
    final normalizedDate = normalizeDate(date);
    final today = normalizeDate(referenceNow);
    final targetKey = dateKey(normalizedDate);

    final isFuture = normalizedDate.isAfter(today);
    final isPast = normalizedDate.isBefore(today);

    final Map<int, Set<String>> completedKeysByRoutine = {};
    for (final checkin in checkins) {
      if (!checkin.isCompleted) continue;
      completedKeysByRoutine
          .putIfAbsent(checkin.routineId, () => <String>{})
          .add(checkin.dateKey);
    }

    final List<CalendarRoutineEntry> entries = [];
    for (final routine in routines) {
      final routineCompletedKeys =
          routine.id != null ? completedKeysByRoutine[routine.id!] : null;

      if (!occursOnDate(
        routine,
        normalizedDate,
        completedDateKeysForRoutine: routineCompletedKeys,
      )) {
        continue;
      }

      final isCompleted =
          !isFuture && (routineCompletedKeys?.contains(targetKey) ?? false);
      final isSkipped = isSkippedOnDate(
        routine,
        normalizedDate,
        now: referenceNow,
      );

      final CalendarEntryStatus status;
      if (isCompleted) {
        status = CalendarEntryStatus.completed;
      } else if (isSkipped) {
        status = CalendarEntryStatus.skipped;
      } else if (isFuture) {
        status = CalendarEntryStatus.scheduled;
      } else if (isPast) {
        status = CalendarEntryStatus.missed;
      } else {
        status = CalendarEntryStatus.pending;
      }

      entries.add(
        CalendarRoutineEntry(
          routine: routine,
          date: normalizedDate,
          isCompleted: isCompleted,
          isSkipped: isSkipped,
          status: status,
        ),
      );
    }

    entries.sort((a, b) {
      final timeCmp = a.sortMinutes.compareTo(b.sortMinutes);
      if (timeCmp != 0) return timeCmp;
      final lowerCmp =
          a.routine.title.toLowerCase().compareTo(b.routine.title.toLowerCase());
      if (lowerCmp != 0) return lowerCmp;
      return a.routine.title.compareTo(b.routine.title);
    });

    return entries;
  }

  /// Calcula o resumo completo da grade mensal e os KPIs agregados do mês focado.
  static CalendarMonthSummary buildMonthSummary({
    required int year,
    required int month,
    required List<RoutineModel> routines,
    required List<HabitCheckinModel> checkins,
    required Map<String, int> focusSecondsByDate,
    DateTime? now,
  }) {
    final referenceNow = now ?? DateTime.now();
    final today = normalizeDate(referenceNow);
    final gridDays = buildMonthGridDays(year, month);

    final Map<int, Set<String>> completedKeysByRoutine = {};
    final Map<String, Set<int>> completedRoutineIdsByDate = {};
    for (final checkin in checkins) {
      if (!checkin.isCompleted) continue;
      completedKeysByRoutine
          .putIfAbsent(checkin.routineId, () => <String>{})
          .add(checkin.dateKey);
      completedRoutineIdsByDate
          .putIfAbsent(checkin.dateKey, () => <int>{})
          .add(checkin.routineId);
    }

    final Map<String, CalendarDaySummary> daysByKey = {};
    int perfectDaysCount = 0;
    int totalScheduledUpToToday = 0;
    int totalCompletedUpToToday = 0;

    for (final day in gridDays) {
      final key = dateKey(day);
      final isToday = isSameDay(day, today);
      final isFuture = day.isAfter(today);
      final isPast = day.isBefore(today);

      int scheduledCount = 0;
      int completedCount = 0;
      final Set<int> countedRoutineIdsOnDay = {};

      for (final routine in routines) {
        final routineCompletedKeys =
            routine.id != null ? completedKeysByRoutine[routine.id!] : null;

        if (!occursOnDate(
          routine,
          day,
          completedDateKeysForRoutine: routineCompletedKeys,
        )) {
          continue;
        }

        final isCompletedOnDay =
            !isFuture && (routineCompletedKeys?.contains(key) ?? false);
        if (!isFuture &&
            !isCompletedOnDay &&
            isSkippedOnDate(routine, day, now: referenceNow)) {
          continue;
        }

        if (routine.id != null) {
          countedRoutineIdsOnDay.add(routine.id!);
        }
        scheduledCount++;
        if (isCompletedOnDay) {
          completedCount++;
        }
      }

      // Preserva check-ins históricos (rotinas excluídas ou desativadas) em datas passadas/hoje sem violar completed <= scheduled
      if (!isFuture) {
        final completedOnDay = completedRoutineIdsByDate[key];
        if (completedOnDay != null) {
          int extraCompletedCount = 0;
          for (final routineId in completedOnDay) {
            if (!countedRoutineIdsOnDay.contains(routineId)) {
              extraCompletedCount++;
            }
          }
          if (extraCompletedCount > 0) {
            scheduledCount += extraCompletedCount;
            completedCount += extraCompletedCount;
          }
        }
      }

      final heatmapLevel = computeHeatmapLevel(
        scheduledCount: scheduledCount,
        completedCount: completedCount,
        isFuture: isFuture,
      );

      final summary = CalendarDaySummary(
        date: day,
        scheduledCount: scheduledCount,
        completedCount: completedCount,
        focusSeconds: focusSecondsByDate[key] ?? 0,
        isToday: isToday,
        isFuture: isFuture,
        isPast: isPast,
        heatmapLevel: heatmapLevel,
      );

      daysByKey[key] = summary;

      // KPIs mensais consideram apenas dias pertencentes ao mês focado até hoje
      if (day.year == year && day.month == month && !isFuture && scheduledCount > 0) {
        totalScheduledUpToToday += scheduledCount;
        totalCompletedUpToToday += completedCount;
        if (completedCount >= scheduledCount) {
          perfectDaysCount++;
        }
      }
    }

    final double? monthlyComplianceRate = totalScheduledUpToToday == 0
        ? null
        : (totalCompletedUpToToday / totalScheduledUpToToday)
            .clamp(0.0, 1.0)
            .toDouble();

    return CalendarMonthSummary(
      year: year,
      month: month,
      daysByKey: daysByKey,
      monthlyComplianceRate: monthlyComplianceRate,
      perfectDaysCount: perfectDaysCount,
      totalScheduledUpToToday: totalScheduledUpToToday,
      totalCompletedUpToToday: totalCompletedUpToToday,
    );
  }
}
