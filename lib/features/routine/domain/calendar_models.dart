import 'routine_model.dart';

/// Modo de exibição do calendário (grade mensal completa ou tira semanal compacta).
enum CalendarViewMode { month, week }

/// Nível de consistência diária para colorização do heatmap.
enum HeatmapLevel { none, low, medium, high, perfect }

/// Status contextual de uma rotina projetada em uma data específica do calendário.
enum CalendarEntryStatus { completed, pending, missed, scheduled, skipped }

/// Entrada projetada de uma rotina em uma data específica do calendário.
class CalendarRoutineEntry {
  final RoutineModel routine;
  final DateTime date; // Normalizada 00:00:00
  final bool isCompleted;
  final bool isSkipped;
  final CalendarEntryStatus status;

  const CalendarRoutineEntry({
    required this.routine,
    required this.date,
    required this.isCompleted,
    required this.isSkipped,
    required this.status,
  });

  /// Minutos a partir de 00:00 para ordenação cronológica.
  int get sortMinutes => routine.hour * 60 + routine.minute;

  CalendarRoutineEntry copyWith({
    RoutineModel? routine,
    DateTime? date,
    bool? isCompleted,
    bool? isSkipped,
    CalendarEntryStatus? status,
  }) {
    return CalendarRoutineEntry(
      routine: routine ?? this.routine,
      date: date ?? this.date,
      isCompleted: isCompleted ?? this.isCompleted,
      isSkipped: isSkipped ?? this.isSkipped,
      status: status ?? this.status,
    );
  }
}

/// Resumo consolidado de uma data no calendário (métricas diárias + nível de heatmap).
class CalendarDaySummary {
  final DateTime date; // Normalizada 00:00:00
  final int scheduledCount;
  final int completedCount;
  final int focusSeconds;
  final bool isToday;
  final bool isFuture;
  final bool isPast;
  final HeatmapLevel heatmapLevel;

  const CalendarDaySummary({
    required this.date,
    required this.scheduledCount,
    required this.completedCount,
    this.focusSeconds = 0,
    required this.isToday,
    required this.isFuture,
    required this.isPast,
    required this.heatmapLevel,
  });

  /// Taxa de conclusão do dia no intervalo [0.0, 1.0], ou `null` se não houver rotinas agendadas.
  double? get completionRate =>
      scheduledCount == 0 ? null : (completedCount / scheduledCount).clamp(0.0, 1.0).toDouble();

  bool get hasScheduled => scheduledCount > 0;

  bool get isPerfect => !isFuture && scheduledCount > 0 && completedCount >= scheduledCount;

  bool get isMissedDay => isPast && scheduledCount > 0 && completedCount == 0;

  String get dateKey =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

/// Resumo consolidado de um mês exibido no calendário (incluindo todos os dias da grade).
class CalendarMonthSummary {
  final int year;
  final int month;
  final Map<String, CalendarDaySummary> daysByKey; // 'YYYY-MM-DD' -> resumo
  final double? monthlyComplianceRate; // Apenas dias do mês <= hoje com scheduledCount > 0
  final int perfectDaysCount;
  final int totalScheduledUpToToday;
  final int totalCompletedUpToToday;

  const CalendarMonthSummary({
    required this.year,
    required this.month,
    required this.daysByKey,
    required this.monthlyComplianceRate,
    required this.perfectDaysCount,
    required this.totalScheduledUpToToday,
    required this.totalCompletedUpToToday,
  });

  /// Recupera o resumo de uma data específica presente na grade do mês.
  CalendarDaySummary? summaryForDate(DateTime date) {
    final key =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return daysByKey[key];
  }
}
