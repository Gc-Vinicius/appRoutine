import 'package:flutter/material.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../domain/calendar_models.dart';
import '../../../domain/calendar_schedule_calculator.dart';

class CalendarWeekStrip extends StatelessWidget {
  final AppPaletteData palette;
  final DateTime selectedDate;
  final Map<String, CalendarDaySummary> daySummaries;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;

  const CalendarWeekStrip({
    super.key,
    required this.palette,
    required this.selectedDate,
    required this.daySummaries,
    required this.onSelectDate,
    required this.onPreviousWeek,
    required this.onNextWeek,
  });

  static const Color _emerald = Color(0xFF10B981);
  static const Color _lightModeEmeraldText = Color(0xFF064E3B);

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

  static const List<String> _weekdayLetters = [
    'S',
    'T',
    'Q',
    'Q',
    'S',
    'S',
    'D',
  ];

  Color _readableAccentColor() {
    if (palette.isDark &&
        ThemeData.estimateBrightnessForColor(palette.primary) ==
            Brightness.dark) {
      return palette.textPrimary;
    }
    return palette.primary;
  }

  String _formatRange(DateTime start, DateTime end) {
    final startDay = start.day.toString().padLeft(2, '0');
    final endDay = end.day.toString().padLeft(2, '0');
    final startMonth = _shortMonths[(start.month - 1).clamp(0, 11).toInt()];
    final endMonth = _shortMonths[(end.month - 1).clamp(0, 11).toInt()];

    if (start.year != end.year) {
      return '$startDay $startMonth ${start.year} – $endDay $endMonth ${end.year}';
    }
    return '$startDay $startMonth – $endDay $endMonth';
  }

  Color? _heatmapColor(HeatmapLevel level) {
    switch (level) {
      case HeatmapLevel.none:
        return null;
      case HeatmapLevel.low:
        return _emerald.withValues(alpha: palette.isDark ? 0.18 : 0.16);
      case HeatmapLevel.medium:
        return _emerald.withValues(alpha: palette.isDark ? 0.38 : 0.34);
      case HeatmapLevel.high:
        return _emerald.withValues(alpha: palette.isDark ? 0.62 : 0.58);
      case HeatmapLevel.perfect:
        return _emerald.withValues(alpha: palette.isDark ? 0.88 : 0.85);
    }
  }

  Color _dayNumberColor({
    required bool isSelected,
    required HeatmapLevel level,
  }) {
    if (isSelected) return palette.onPrimary;
    if (level == HeatmapLevel.none) return palette.textPrimary;

    if (palette.isDark) {
      if (level == HeatmapLevel.perfect || level == HeatmapLevel.high) {
        return Colors.white;
      }
      return palette.textPrimary;
    } else {
      if (level == HeatmapLevel.low) {
        return palette.textPrimary;
      }
      return _lightModeEmeraldText;
    }
  }

  Color _weekdayLabelColor({
    required bool isSelected,
    required HeatmapLevel level,
  }) {
    if (isSelected) return palette.onPrimary.withValues(alpha: 0.85);
    if (level == HeatmapLevel.perfect || level == HeatmapLevel.high) {
      return palette.isDark
          ? Colors.white.withValues(alpha: 0.85)
          : _lightModeEmeraldText.withValues(alpha: 0.85);
    }
    return palette.textMuted;
  }

  @override
  Widget build(BuildContext context) {
    final weekDays = CalendarScheduleCalculator.buildWeekDays(selectedDate);
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final rangeLabel = _formatRange(weekDays.first, weekDays.last);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          // Barra semanal < 30 Nov – 06 Dez >
          Row(
            children: [
              _WeekNavButton(
                palette: palette,
                icon: Icons.chevron_left_rounded,
                tooltip: 'Semana anterior',
                onPressed: onPreviousWeek,
              ),
              Expanded(
                child: Text(
                  rangeLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _WeekNavButton(
                palette: palette,
                icon: Icons.chevron_right_rounded,
                tooltip: 'Próxima semana',
                onPressed: onNextWeek,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Tira interativa de 7 dias
          Row(
            children: List.generate(weekDays.length, (index) {
              final day = weekDays[index];
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5),
                  child: _buildDayTile(day, index, today),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildDayTile(DateTime day, int index, DateTime today) {
    final key = CalendarScheduleCalculator.dateKey(day);
    final summary = daySummaries[key];
    final isSelected = CalendarScheduleCalculator.isSameDay(day, selectedDate);
    final isToday =
        summary?.isToday ?? CalendarScheduleCalculator.isSameDay(day, today);
    final isFuture = summary?.isFuture ?? day.isAfter(today);
    final isPast = summary?.isPast ?? day.isBefore(today);
    final heatmapLevel = summary?.heatmapLevel ?? HeatmapLevel.none;
    final scheduledCount = summary?.scheduledCount ?? 0;
    final completedCount = summary?.completedCount ?? 0;

    final Color bgColor;
    if (isSelected) {
      bgColor = palette.primary;
    } else {
      bgColor = _heatmapColor(heatmapLevel) ?? palette.surfaceVariant;
    }

    final BoxBorder border;
    if (isSelected) {
      border = Border.all(color: palette.primary, width: 2);
    } else if (isToday) {
      border = Border.all(color: palette.primary, width: 1.5);
    } else {
      border = Border.all(color: palette.border.withValues(alpha: 0.5));
    }

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: () => onSelectDate(day),
        borderRadius: BorderRadius.circular(13),
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: border,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _weekdayLetters[index],
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: _weekdayLabelColor(
                    isSelected: isSelected,
                    level: heatmapLevel,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: _dayNumberColor(
                    isSelected: isSelected,
                    level: heatmapLevel,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 5,
                child: _buildIndicatorDots(
                  isSelected: isSelected,
                  isToday: isToday,
                  isFuture: isFuture,
                  isPast: isPast,
                  scheduledCount: scheduledCount,
                  completedCount: completedCount,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIndicatorDots({
    required bool isSelected,
    required bool isToday,
    required bool isFuture,
    required bool isPast,
    required int scheduledCount,
    required int completedCount,
  }) {
    if (scheduledCount <= 0) return const SizedBox.shrink();

    final accentColor = _readableAccentColor();

    if (isFuture) {
      final dotColor = isSelected ? palette.onPrimary : accentColor;
      final dotCount = scheduledCount >= 3 ? 2 : 1;
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(dotCount, (i) {
          return Container(
            width: 4.5,
            height: 4.5,
            margin: EdgeInsets.only(left: i == 0 ? 0 : 2.5),
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          );
        }),
      );
    }

    if (isPast && completedCount == 0) {
      return Container(
        width: 4.5,
        height: 4.5,
        decoration: BoxDecoration(
          color: isSelected
              ? palette.onPrimary.withValues(alpha: 0.7)
              : palette.textMuted.withValues(alpha: 0.55),
          shape: BoxShape.circle,
        ),
      );
    }

    if (isToday && completedCount == 0) {
      return Container(
        width: 4.5,
        height: 4.5,
        decoration: BoxDecoration(
          color: isSelected ? palette.onPrimary : accentColor,
          shape: BoxShape.circle,
        ),
      );
    }

    if (isSelected && completedCount > 0) {
      return Container(
        width: 4.5,
        height: 4.5,
        decoration: BoxDecoration(
          color: palette.onPrimary.withValues(alpha: 0.9),
          shape: BoxShape.circle,
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _WeekNavButton extends StatelessWidget {
  final AppPaletteData palette;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _WeekNavButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: palette.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border.withValues(alpha: 0.6)),
      ),
      child: IconButton(
        icon: Icon(icon, size: 20, color: palette.textPrimary),
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
