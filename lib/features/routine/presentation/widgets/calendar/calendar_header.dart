import 'package:flutter/material.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../domain/calendar_models.dart';

class CalendarHeader extends StatelessWidget {
  final AppPaletteData palette;
  final DateTime focusedMonth;
  final bool showTodayButton;
  final CalendarViewMode viewMode;
  final VoidCallback? onMenuPressed;
  final VoidCallback onTodayPressed;
  final ValueChanged<CalendarViewMode> onViewModeChanged;

  const CalendarHeader({
    super.key,
    required this.palette,
    required this.focusedMonth,
    required this.showTodayButton,
    required this.viewMode,
    this.onMenuPressed,
    required this.onTodayPressed,
    required this.onViewModeChanged,
  });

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

  Color _readableAccentColor() {
    if (palette.isDark &&
        ThemeData.estimateBrightnessForColor(palette.primary) ==
            Brightness.dark) {
      return palette.textPrimary;
    }
    return palette.primary;
  }

  @override
  Widget build(BuildContext context) {
    final monthIndex = (focusedMonth.month - 1).clamp(0, 11).toInt();
    final monthLabel = '${_monthNames[monthIndex]} ${focusedMonth.year}';
    final accentColor = _readableAccentColor();

    return Row(
      children: [
        if (onMenuPressed != null) ...[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.surfaceVariant,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border.withValues(alpha: 0.6)),
            ),
            child: IconButton(
              icon: Icon(
                Icons.menu_rounded,
                color: palette.textPrimary,
                size: 22,
              ),
              padding: EdgeInsets.zero,
              tooltip: 'Menu',
              onPressed: onMenuPressed,
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Calendário',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: palette.textPrimary,
                  letterSpacing: -0.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                monthLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  color: palette.textMuted,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (showTodayButton) ...[
          const SizedBox(width: 6),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTodayPressed,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.primary),
                ),
                child: Text(
                  'Hoje',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: palette.surfaceVariant,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: palette.border.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ViewModeSegment(
                label: 'Mês',
                isSelected: viewMode == CalendarViewMode.month,
                palette: palette,
                onTap: () => onViewModeChanged(CalendarViewMode.month),
              ),
              _ViewModeSegment(
                label: 'Sem',
                isSelected: viewMode == CalendarViewMode.week,
                palette: palette,
                onTap: () => onViewModeChanged(CalendarViewMode.week),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ViewModeSegment extends StatelessWidget {
  final String label;
  final bool isSelected;
  final AppPaletteData palette;
  final VoidCallback onTap;

  const _ViewModeSegment({
    required this.label,
    required this.isSelected,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? palette.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            color: isSelected ? palette.onPrimary : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}
