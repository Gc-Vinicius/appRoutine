import 'package:flutter/material.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../domain/calendar_models.dart';
import '../../../domain/calendar_schedule_calculator.dart';
import '../../../domain/routine_model.dart';

class CalendarDayAgenda extends StatelessWidget {
  final AppPaletteData palette;
  final DateTime selectedDate;
  final List<CalendarRoutineEntry> entries;
  final int focusSeconds;
  final ValueChanged<CalendarRoutineEntry> onToggleCheckin;
  final ValueChanged<CalendarRoutineEntry> onOpenActions;
  final VoidCallback onCreateRoutine;
  final ValueChanged<RoutineModel>? onOpenHistory;

  const CalendarDayAgenda({
    super.key,
    required this.palette,
    required this.selectedDate,
    required this.entries,
    required this.focusSeconds,
    required this.onToggleCheckin,
    required this.onOpenActions,
    required this.onCreateRoutine,
    this.onOpenHistory,
  });

  static const Color _emerald = Color(0xFF10B981);
  static const Color _amber = Color(0xFFF59E0B);
  static const Color _crimson = Color(0xFFEF4444);

  static const List<String> _shortMonths = [
    'Jan',
    'Fev',
    'Mar',
    'Abr',
    'Mai',
    'Jun',
    'Jul',
    'Ago',
    'Set',
    'Out',
    'Nov',
    'Dez',
  ];

  static const List<String> _shortWeekdays = [
    'Seg',
    'Ter',
    'Qua',
    'Qui',
    'Sex',
    'Sáb',
    'Dom',
  ];

  Color _readableAccentColor() {
    if (palette.isDark &&
        ThemeData.estimateBrightnessForColor(palette.primary) ==
            Brightness.dark) {
      return palette.textPrimary;
    }
    return palette.primary;
  }

  String _formatDateHeader(DateTime date, DateTime today) {
    final dayStr = date.day.toString().padLeft(2, '0');
    final monthStr = _shortMonths[(date.month - 1).clamp(0, 11).toInt()];
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);

    if (CalendarScheduleCalculator.isSameDay(date, today)) {
      return 'Hoje • $dayStr $monthStr';
    }
    if (CalendarScheduleCalculator.isSameDay(date, yesterday)) {
      return 'Ontem • $dayStr $monthStr';
    }
    if (CalendarScheduleCalculator.isSameDay(date, tomorrow)) {
      return 'Amanhã • $dayStr $monthStr';
    }

    final weekdayStr = _shortWeekdays[(date.weekday - 1).clamp(0, 6).toInt()];
    return '$weekdayStr • $dayStr $monthStr';
  }

  String _formatFocusTime(int seconds) {
    final totalMinutes = seconds ~/ 60;
    if (totalMinutes <= 0) {
      return '${seconds}s';
    }
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (hours == 0) return '${minutes}m';
    if (minutes == 0) return '${hours}h';
    return '${hours}h ${minutes}m';
  }

  String _buildProgressSubtitle(DateTime normalizedDate, DateTime today) {
    if (entries.isEmpty) return 'Nenhuma rotina agendada';

    if (normalizedDate.isAfter(today)) {
      return entries.length == 1
          ? '1 agendada'
          : '${entries.length} agendadas';
    }

    final completedCount = entries.where((entry) => entry.isCompleted).length;
    return '$completedCount de ${entries.length} concluídos';
  }

  @override
  Widget build(BuildContext context) {
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final normalizedSelected =
        CalendarScheduleCalculator.normalizeDate(selectedDate);
    final accentColor = _readableAccentColor();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Cabeçalho da data selecionada
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatDateHeader(normalizedSelected, today),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: palette.textPrimary,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _buildProgressSubtitle(normalizedSelected, today),
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (focusSeconds > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: palette.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: palette.border.withValues(alpha: 0.7),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 13,
                      color: accentColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _formatFocusTime(focusSeconds),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(width: 8),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onCreateRoutine,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: palette.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '+ Novo',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: palette.onPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (entries.isEmpty)
          _buildEmptyState(accentColor)
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) => _buildAgendaItem(
              entries[index],
              accentColor,
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyState(Color accentColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.border.withValues(alpha: 0.75)),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: palette.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.calendar_today_rounded,
              size: 22,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Nenhuma rotina para este dia.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Planeje um hábito, alarme ou lembrete nesta data.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: palette.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onCreateRoutine,
            style: OutlinedButton.styleFrom(
              foregroundColor: accentColor,
              side: BorderSide(color: palette.primary.withValues(alpha: 0.75)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text(
              'Agendar rotina nesta data',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAgendaItem(CalendarRoutineEntry entry, Color accentColor) {
    final routine = entry.routine;
    final status = entry.status;

    final Color cardBg;
    final Border cardBorder;

    switch (status) {
      case CalendarEntryStatus.completed:
        cardBg = palette.surfaceVariant.withValues(alpha: 0.55);
        cardBorder = Border.all(color: _emerald.withValues(alpha: 0.35));
      case CalendarEntryStatus.pending:
        cardBg = palette.surface;
        cardBorder = Border.all(color: palette.border.withValues(alpha: 0.85));
      case CalendarEntryStatus.missed:
        cardBg = palette.surfaceVariant.withValues(alpha: 0.75);
        cardBorder = Border.all(color: palette.border.withValues(alpha: 0.6));
      case CalendarEntryStatus.scheduled:
        cardBg = palette.surfaceVariant;
        cardBorder = Border.all(color: palette.border.withValues(alpha: 0.6));
      case CalendarEntryStatus.skipped:
        cardBg = palette.surfaceVariant.withValues(alpha: 0.45);
        cardBorder = Border.all(color: _amber.withValues(alpha: 0.35));
    }

    final isStruckThrough = status == CalendarEntryStatus.completed ||
        status == CalendarEntryStatus.skipped;

    final Color titleColor;
    if (isStruckThrough) {
      titleColor = palette.textMuted;
    } else if (status == CalendarEntryStatus.pending) {
      titleColor = palette.textPrimary;
    } else {
      titleColor = palette.textSecondary;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onToggleCheckin(entry),
        onLongPress: () => onOpenActions(entry),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: cardBorder,
          ),
          child: Row(
            children: [
              _buildStatusIndicator(status, accentColor),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${routine.formattedTime} • ${routine.title}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: status == CalendarEntryStatus.pending
                            ? FontWeight.bold
                            : FontWeight.w600,
                        color: titleColor,
                        decoration:
                            isStruckThrough ? TextDecoration.lineThrough : null,
                        decorationColor: palette.textMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _buildEntrySubtitle(entry),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: palette.textMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _buildStatusBadge(status, accentColor),
              if (onOpenHistory != null)
                IconButton(
                  icon: Icon(
                    Icons.history_rounded,
                    size: 18,
                    color: palette.textMuted,
                  ),
                  tooltip: 'Histórico',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onOpenHistory?.call(routine),
                ),
              IconButton(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: palette.textMuted,
                ),
                tooltip: 'Opções',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 30,
                  minHeight: 30,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => onOpenActions(entry),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusIndicator(CalendarEntryStatus status, Color accentColor) {
    switch (status) {
      case CalendarEntryStatus.completed:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: palette.isDark
                ? const Color(0xFF064E3B)
                : const Color(0xFFD1FAE5),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.check_rounded,
            size: 14,
            color: palette.isDark
                ? const Color(0xFF34D399)
                : const Color(0xFF059669),
          ),
        );

      case CalendarEntryStatus.pending:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: palette.primary.withValues(alpha: 0.16),
            shape: BoxShape.circle,
            border: Border.all(color: palette.primary, width: 1.5),
          ),
          child: Center(
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: accentColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
        );

      case CalendarEntryStatus.missed:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _crimson.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.close_rounded,
            size: 13,
            color: _crimson,
          ),
        );

      case CalendarEntryStatus.scheduled:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: palette.border.withValues(alpha: 0.45),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.schedule_rounded,
            size: 13,
            color: palette.textMuted,
          ),
        );

      case CalendarEntryStatus.skipped:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _amber.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.fast_forward_rounded,
            size: 13,
            color: _amber,
          ),
        );
    }
  }

  String _buildEntrySubtitle(CalendarRoutineEntry entry) {
    final routine = entry.routine;
    final prefix =
        '${routine.displayCategoryEmoji} ${routine.displayCategoryName}';

    switch (entry.status) {
      case CalendarEntryStatus.completed:
        return '$prefix • ${routine.alertTypeLabel}';
      case CalendarEntryStatus.skipped:
        return '$prefix • Próximo disparo pulado';
      case CalendarEntryStatus.missed:
        return '$prefix • ${routine.alertTypeLabel}';
      case CalendarEntryStatus.pending:
        return '$prefix • ${routine.alertTypeLabel}';
      case CalendarEntryStatus.scheduled:
        return '$prefix • ${routine.alertTypeLabel}';
    }
  }

  Widget _buildStatusBadge(CalendarEntryStatus status, Color accentColor) {
    switch (status) {
      case CalendarEntryStatus.completed:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: _emerald.withValues(alpha: palette.isDark ? 0.16 : 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'Feito',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: palette.isDark ? _emerald : const Color(0xFF047857),
            ),
          ),
        );

      case CalendarEntryStatus.pending:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: palette.primary.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'Pendente',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: accentColor,
            ),
          ),
        );

      case CalendarEntryStatus.missed:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: _crimson.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'Não feito',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: palette.isDark ? _crimson : const Color(0xFFB91C1C),
            ),
          ),
        );

      case CalendarEntryStatus.scheduled:
        return Text(
          'Agendado',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: palette.textMuted,
          ),
        );

      case CalendarEntryStatus.skipped:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: _amber.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'Pulado',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: palette.isDark ? _amber : const Color(0xFFB45309),
            ),
          ),
        );
    }
  }
}
