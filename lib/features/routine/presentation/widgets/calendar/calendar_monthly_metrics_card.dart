import 'package:flutter/material.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../domain/calendar_models.dart';

class CalendarMonthlyMetricsCard extends StatelessWidget {
  final AppPaletteData palette;
  final CalendarMonthSummary monthSummary;
  final int currentStreak;
  final int recordStreak;

  const CalendarMonthlyMetricsCard({
    super.key,
    required this.palette,
    required this.monthSummary,
    required this.currentStreak,
    required this.recordStreak,
  });

  static const Color _emeraldDark = Color(0xFF10B981);
  static const Color _emeraldLight = Color(0xFF047857);
  static const Color _amberDark = Color(0xFFF59E0B);
  static const Color _amberLight = Color(0xFFB45309);

  @override
  Widget build(BuildContext context) {
    final emerald = palette.isDark ? _emeraldDark : _emeraldLight;
    final amber = palette.isDark ? _amberDark : _amberLight;
    final rate = monthSummary.monthlyComplianceRate;
    final complianceText = rate == null ? '—' : '${(rate * 100).round()}%';
    final complianceFactor = rate == null ? 0.0 : rate.clamp(0.0, 1.0).toDouble();
    final complianceSubtitle = monthSummary.totalScheduledUpToToday == 0
        ? 'Sem dados'
        : '${monthSummary.totalCompletedUpToToday}/${monthSummary.totalScheduledUpToToday} feitos';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Card 1: Consistência do mês
          Expanded(
            child: _MetricTile(
              palette: palette,
              label: 'CONSISTÊNCIA',
              valueWidget: Text(
                complianceText,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: rate == null ? palette.textMuted : emerald,
                  letterSpacing: -0.3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              middleWidget: Container(
                margin: const EdgeInsets.symmetric(vertical: 6),
                height: 4,
                decoration: BoxDecoration(
                  color: palette.border.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: complianceFactor,
                  child: Container(
                    decoration: BoxDecoration(
                      color: emerald,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
              subtitle: complianceSubtitle,
            ),
          ),
          const SizedBox(width: 8),

          // Card 2: Dias Perfeitos
          Expanded(
            child: _MetricTile(
              palette: palette,
              label: 'DIAS PERFEITOS',
              valueWidget: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.verified_rounded,
                    size: 16,
                    color: emerald,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '${monthSummary.perfectDaysCount}d',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              middleWidget: const SizedBox(height: 4),
              subtitle: '100% no mês',
            ),
          ),
          const SizedBox(width: 8),

          // Card 3: Sequência (Streak)
          Expanded(
            child: _MetricTile(
              palette: palette,
              label: 'SEQUÊNCIA',
              valueWidget: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.local_fire_department_rounded,
                    size: 18,
                    color: amber,
                  ),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      '${currentStreak}d',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: amber,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              middleWidget: const SizedBox(height: 4),
              subtitle: 'Recorde: ${recordStreak}d',
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final AppPaletteData palette;
  final String label;
  final Widget valueWidget;
  final Widget middleWidget;
  final String subtitle;

  const _MetricTile({
    required this.palette,
    required this.label,
    required this.valueWidget,
    required this.middleWidget,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 88),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border.withValues(alpha: 0.85)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: palette.textMuted,
              letterSpacing: 0.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          valueWidget,
          middleWidget,
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
              color: palette.textMuted,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
