import 'package:flutter/material.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../domain/calendar_models.dart';
import '../../../domain/calendar_schedule_calculator.dart';

class CalendarMonthGrid extends StatelessWidget {
  final AppPaletteData palette;
  final DateTime focusedMonth;
  final DateTime selectedDate;
  final CalendarMonthSummary monthSummary;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;

  const CalendarMonthGrid({
    super.key,
    required this.palette,
    required this.focusedMonth,
    required this.selectedDate,
    required this.monthSummary,
    required this.onSelectDate,
    required this.onPreviousMonth,
    required this.onNextMonth,
  });

  static const Color _emerald = Color(0xFF10B981);
  static const Color _lightModeEmeraldText = Color(0xFF064E3B);

  static const List<String> _monthNames = [
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];

  static const List<String> _weekdayHeaders = [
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

  Color _dayTextColor({
    required bool isCurrentMonth,
    required bool isSelected,
    required HeatmapLevel level,
  }) {
    if (isSelected) return palette.onPrimary;
    if (!isCurrentMonth) return palette.textMuted.withValues(alpha: 0.35);

    if (level == HeatmapLevel.none) {
      return palette.textPrimary;
    }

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

  @override
  Widget build(BuildContext context) {
    final days = CalendarScheduleCalculator.buildMonthGridDays(
      focusedMonth.year,
      focusedMonth.month,
    );
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final monthIndex = (focusedMonth.month - 1).clamp(0, 11).toInt();
    final monthTitle = '${_monthNames[monthIndex]} ${focusedMonth.year}';
    final weekCount = days.length ~/ 7;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          // Barra de navegação < Dezembro 2026 >
          Row(
            children: [
              _NavArrowButton(
                palette: palette,
                icon: Icons.chevron_left_rounded,
                tooltip: 'Mês anterior',
                onPressed: onPreviousMonth,
              ),
              Expanded(
                child: Text(
                  monthTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _NavArrowButton(
                palette: palette,
                icon: Icons.chevron_right_rounded,
                tooltip: 'Próximo mês',
                onPressed: onNextMonth,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Cabeçalho S T Q Q S S D
          Row(
            children: _weekdayHeaders
                .map(
                  (label) => Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            color: palette.border.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 8),

          // Grade 35/42 células
          Column(
            children: List.generate(weekCount, (weekIndex) {
              final start = weekIndex * 7;
              return Padding(
                padding: EdgeInsets.only(bottom: weekIndex == weekCount - 1 ? 0 : 4),
                child: Row(
                  children: List.generate(7, (dayIndex) {
                    final day = days[start + dayIndex];
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: _buildDayCell(day, today),
                      ),
                    );
                  }),
                ),
              );
            }),
          ),

          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: palette.border.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 8),

          // Legenda discreta do Heatmap
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'Menos',
                style: TextStyle(
                  fontSize: 10,
                  color: palette.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 6),
              _LegendBox(
                color: palette.surfaceVariant,
                borderColor: palette.border.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 4),
              _LegendBox(color: _heatmapColor(HeatmapLevel.low)!),
              const SizedBox(width: 4),
              _LegendBox(color: _heatmapColor(HeatmapLevel.medium)!),
              const SizedBox(width: 4),
              _LegendBox(color: _heatmapColor(HeatmapLevel.high)!),
              const SizedBox(width: 4),
              _LegendBox(color: _heatmapColor(HeatmapLevel.perfect)!),
              const SizedBox(width: 6),
              Text(
                'Mais',
                style: TextStyle(
                  fontSize: 10,
                  color: palette.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayCell(DateTime day, DateTime today) {
    final isCurrentMonth =
        day.year == focusedMonth.year && day.month == focusedMonth.month;
    final isSelected = CalendarScheduleCalculator.isSameDay(day, selectedDate);
    final summary = monthSummary.summaryForDate(day);
    final isToday =
        summary?.isToday ?? CalendarScheduleCalculator.isSameDay(day, today);
    final isFuture = summary?.isFuture ?? day.isAfter(today);
    final isPast = summary?.isPast ?? day.isBefore(today);
    final heatmapLevel =
        isCurrentMonth ? (summary?.heatmapLevel ?? HeatmapLevel.none) : HeatmapLevel.none;
    final scheduledCount = summary?.scheduledCount ?? 0;
    final completedCount = summary?.completedCount ?? 0;

    final Color? fillColor =
        isSelected ? palette.primary : _heatmapColor(heatmapLevel);

    final BoxBorder? border;
    if (isSelected) {
      border = Border.all(color: palette.primary, width: 2);
    } else if (isToday && isCurrentMonth) {
      border = Border.all(color: palette.primary, width: 1.5);
    } else {
      border = null;
    }

    final textColor = _dayTextColor(
      isCurrentMonth: isCurrentMonth,
      isSelected: isSelected,
      level: heatmapLevel,
    );

    return Material(
      color: fillColor ?? Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: () => onSelectDate(day),
        borderRadius: BorderRadius.circular(11),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: border,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: (isSelected || isToday)
                      ? FontWeight.bold
                      : FontWeight.w600,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 5,
                child: _buildIndicatorDots(
                  isCurrentMonth: isCurrentMonth,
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
    required bool isCurrentMonth,
    required bool isSelected,
    required bool isToday,
    required bool isFuture,
    required bool isPast,
    required int scheduledCount,
    required int completedCount,
  }) {
    if (!isCurrentMonth || scheduledCount <= 0) {
      return const SizedBox.shrink();
    }

    final accentColor = _readableAccentColor();

    if (isFuture) {
      final dotColor = isSelected ? palette.onPrimary : accentColor;
      final dotCount = scheduledCount >= 3 ? 2 : 1;
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(dotCount, (index) {
          return Container(
            width: 4.5,
            height: 4.5,
            margin: EdgeInsets.only(left: index == 0 ? 0 : 2.5),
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

class _NavArrowButton extends StatelessWidget {
  final AppPaletteData palette;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _NavArrowButton({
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

class _LegendBox extends StatelessWidget {
  final Color color;
  final Color? borderColor;

  const _LegendBox({
    required this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
    );
  }
}
