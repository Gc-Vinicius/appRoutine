import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/theme_provider.dart';
import '../../../domain/calendar_schedule_calculator.dart';
import '../../../domain/routine_model.dart';
import '../../providers/routine_provider.dart';
import '../../screens/create_routine_screen.dart';
import '../habit_history_sheet.dart';
import '../time_wheel_picker_dialog.dart';

/// Modal BottomSheet para reagendamento rápido de rotinas pontuais
/// ou pausa/reativação da próxima ocorrência de rotinas recorrentes e periódicas.
class CalendarRescheduleSheet extends ConsumerStatefulWidget {
  final RoutineModel routine;
  final DateTime? referenceDate;

  const CalendarRescheduleSheet({
    super.key,
    required this.routine,
    this.referenceDate,
  });

  static Future<void> show(
    BuildContext context, {
    required RoutineModel routine,
    DateTime? referenceDate,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CalendarRescheduleSheet(
        routine: routine,
        referenceDate: referenceDate,
      ),
    );
  }

  @override
  ConsumerState<CalendarRescheduleSheet> createState() =>
      _CalendarRescheduleSheetState();
}

class _CalendarRescheduleSheetState
    extends ConsumerState<CalendarRescheduleSheet> {
  late DateTime _baseDate;
  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  bool _isSaving = false;
  String? _errorMessage;

  static const List<String> _weekdayShorts = [
    'Seg',
    'Ter',
    'Qua',
    'Qui',
    'Sex',
    'Sáb',
    'Dom',
  ];

  static const List<String> _monthShorts = [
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

  @override
  void initState() {
    super.initState();
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    if (widget.referenceDate != null) {
      final normalizedRef =
          CalendarScheduleCalculator.normalizeDate(widget.referenceDate!);
      _baseDate = normalizedRef.isAfter(today) ? normalizedRef : today;
    } else {
      _baseDate = today;
    }

    _selectedDate = _addDays(_baseDate, 1);
    _selectedTime = TimeOfDay(
      hour: widget.routine.hour,
      minute: widget.routine.minute,
    );
  }

  DateTime _addDays(DateTime date, int days) {
    return DateTime(date.year, date.month, date.day + days);
  }

  /// Garante contraste legível para textos/ícones de destaque nas 10 paletas.
  Color _readableAccentColor(AppPaletteData palette) {
    if (palette.isDark && palette.primary.computeLuminance() < 0.22) {
      return palette.textPrimary;
    }
    return palette.primary;
  }

  String _formatTime(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatDateLabel(DateTime date) {
    final weekday = _weekdayShorts[date.weekday - 1];
    final day = date.day.toString().padLeft(2, '0');
    final month = _monthShorts[date.month - 1];
    return '$weekday, $day $month ${date.year}';
  }

  String _formatDateShort(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  Future<void> _pickCustomDate(AppPaletteData palette) async {
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final initialDate = _selectedDate.isBefore(today) ? today : _selectedDate;
    final lastDate = _addDays(today, 730);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isAfter(lastDate) ? lastDate : initialDate,
      firstDate: today,
      lastDate: lastDate,
      builder: (dialogContext, child) {
        final baseTheme = Theme.of(dialogContext);
        final colorScheme = palette.isDark
            ? ColorScheme.dark(
                primary: palette.primary,
                onPrimary: palette.onPrimary,
                surface: palette.surface,
                onSurface: palette.textPrimary,
              )
            : ColorScheme.light(
                primary: palette.primary,
                onPrimary: palette.onPrimary,
                surface: palette.surface,
                onSurface: palette.textPrimary,
              );
        return Theme(
          data: baseTheme.copyWith(
            colorScheme: colorScheme,
            dialogTheme: DialogThemeData(
              backgroundColor: palette.surface,
              surfaceTintColor: Colors.transparent,
            ),
            datePickerTheme: DatePickerThemeData(
              backgroundColor: palette.surface,
              headerBackgroundColor: palette.surface,
              headerForegroundColor: palette.textPrimary,
              todayForegroundColor:
                  WidgetStateProperty.all(_readableAccentColor(palette)),
              dayForegroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return palette.onPrimary;
                }
                return palette.textPrimary;
              }),
              dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return palette.primary;
                }
                return null;
              }),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedDate = CalendarScheduleCalculator.normalizeDate(picked);
        _errorMessage = null;
      });
    }
  }

  Future<void> _pickTime(AppPaletteData palette) async {
    final picked = await TimeWheelPickerDialog.show(
      context: context,
      initialTime: _selectedTime,
      palette: palette,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedTime = picked;
        _errorMessage = null;
      });
    }
  }

  Future<void> _confirmPunctualReschedule(RoutineModel currentRoutine) async {
    if (_isSaving) return;

    final newDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );

    if (!newDateTime.isAfter(DateTime.now())) {
      setState(() {
        _errorMessage = 'Escolha uma data e horário futuros para reagendar.';
      });
      return;
    }

    setState(() {
      _errorMessage = null;
      _isSaving = true;
    });
    HapticFeedback.lightImpact();

    final messenger = ScaffoldMessenger.of(context);
    final updated = currentRoutine.copyWith(
      punctualDate: newDateTime,
      hour: _selectedTime.hour,
      minute: _selectedTime.minute,
      clearSkippedUntil: true,
      isActive: true,
    );

    try {
      await ref.read(routineListProvider.notifier).addOrUpdateRoutine(updated);
      if (!context.mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Reagendado "${updated.title}" para ${_formatDateShort(newDateTime)} às ${_formatTime(_selectedTime)}.',
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _toggleSkipNext(RoutineModel currentRoutine) async {
    if (_isSaving || currentRoutine.id == null) return;

    setState(() => _isSaving = true);
    HapticFeedback.lightImpact();

    final wasSkipped = currentRoutine.isCurrentlySkipped;
    final messenger = ScaffoldMessenger.of(context);

    try {
      await ref
          .read(routineListProvider.notifier)
          .toggleSkipNext(currentRoutine.id!);
      if (!context.mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            wasSkipped
                ? 'Próxima ocorrência de "${currentRoutine.title}" reativada.'
                : 'Próxima ocorrência de "${currentRoutine.title}" pulada.',
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final routines = ref.watch(routineListProvider);

    RoutineModel currentRoutine = widget.routine;
    if (widget.routine.id != null) {
      for (final item in routines) {
        if (item.id == widget.routine.id) {
          currentRoutine = item;
          break;
        }
      }
    }

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: palette.border, width: 1.2),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Puxador visual (Drag handle)
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Header: emoji, título, horário atual e badge do tipo
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: palette.surfaceVariant,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      currentRoutine.displayCategoryEmoji,
                      style: const TextStyle(fontSize: 24),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          currentRoutine.title,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: palette.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              currentRoutine.formattedTime,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _readableAccentColor(palette),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.badgeBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  currentRoutine.typeLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.4,
                                    color: palette.badgeText,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close, color: palette.textMuted),
                    tooltip: 'Fechar',
                  ),
                ],
              ),
            ),

            Divider(height: 1, color: palette.border),

            // Conteúdo rolável
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (currentRoutine.type == RoutineType.punctual)
                      _buildPunctualSection(palette, currentRoutine)
                    else
                      _buildRecurringOrPeriodicSection(palette, currentRoutine),

                    const SizedBox(height: 18),
                    Divider(height: 1, color: palette.border),
                    const SizedBox(height: 10),

                    // Ações comuns no rodapé
                    _buildFooterAction(
                      palette: palette,
                      icon: Icons.history_rounded,
                      label: 'Ver histórico de hábitos',
                      onTap: () {
                        final navigator = Navigator.of(context);
                        final hostContext = navigator.context;
                        navigator.pop();
                        HabitHistorySheet.show(
                          hostContext,
                          routine: currentRoutine,
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    _buildFooterAction(
                      palette: palette,
                      icon: Icons.edit_outlined,
                      label: 'Editar rotina completa',
                      onTap: () {
                        final navigator = Navigator.of(context);
                        navigator.pop();
                        navigator.push(
                          MaterialPageRoute<void>(
                            builder: (_) => CreateRoutineScreen(
                              routineToEdit: currentRoutine,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPunctualSection(
    AppPaletteData palette,
    RoutineModel currentRoutine,
  ) {
    final accent = _readableAccentColor(palette);
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final isBaseToday = CalendarScheduleCalculator.isSameDay(_baseDate, today);
    final tomorrowDate = _addDays(_baseDate, 1);
    final plus3DaysDate = _addDays(_baseDate, 3);
    final nextWeekDate = _addDays(_baseDate, 7);

    final isToday = CalendarScheduleCalculator.isSameDay(_selectedDate, today);
    final isTomorrow =
        CalendarScheduleCalculator.isSameDay(_selectedDate, tomorrowDate);
    final isPlus3 =
        CalendarScheduleCalculator.isSameDay(_selectedDate, plus3DaysDate);
    final isNextWeek =
        CalendarScheduleCalculator.isSameDay(_selectedDate, nextWeekDate);
    final isCustom = !isToday && !isTomorrow && !isPlus3 && !isNextWeek;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'REAGENDAR PARA',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.1,
            fontWeight: FontWeight.bold,
            color: palette.textMuted,
          ),
        ),
        const SizedBox(height: 10),

        // Chips rápidos de data
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildDateChip(
              palette: palette,
              label: 'Hoje',
              isSelected: isToday,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedDate = today;
                  _errorMessage = null;
                });
              },
            ),
            _buildDateChip(
              palette: palette,
              label: isBaseToday ? 'Amanhã' : '+1 dia',
              isSelected: isTomorrow,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedDate = tomorrowDate;
                  _errorMessage = null;
                });
              },
            ),
            _buildDateChip(
              palette: palette,
              label: '+3 dias',
              isSelected: isPlus3,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedDate = plus3DaysDate;
                  _errorMessage = null;
                });
              },
            ),
            _buildDateChip(
              palette: palette,
              label: 'Próx. semana',
              isSelected: isNextWeek,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedDate = nextWeekDate;
                  _errorMessage = null;
                });
              },
            ),
            _buildDateChip(
              palette: palette,
              label: 'Escolher data',
              icon: Icons.calendar_month_rounded,
              isSelected: isCustom,
              onTap: () => _pickCustomDate(palette),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Seletor opcional de horário
        Text(
          'HORÁRIO',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.1,
            fontWeight: FontWeight.bold,
            color: palette.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: () => _pickTime(palette),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: palette.surfaceVariant,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.access_time_rounded,
                  size: 20,
                  color: accent,
                ),
                const SizedBox(width: 10),
                Text(
                  _formatTime(_selectedTime),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  'Alterar horário',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: accent,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Preview da nova data e horário selecionados
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accent.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.event_repeat_rounded,
                size: 20,
                color: accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Novo agendamento',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_formatDateLabel(_selectedDate)} às ${_formatTime(_selectedTime)}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        if (_errorMessage != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFEF4444).withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 16,
                  color: Color(0xFFEF4444),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: palette.isDark
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFFB91C1C),
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // CTA primário
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _isSaving
                ? null
                : () => _confirmPunctualReschedule(currentRoutine),
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: _isSaving
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(palette.onPrimary),
                    ),
                  )
                : const Icon(Icons.check_rounded, size: 20),
            label: const Text(
              'Confirmar reagendamento',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecurringOrPeriodicSection(
    AppPaletteData palette,
    RoutineModel currentRoutine,
  ) {
    final isSkipped = currentRoutine.isCurrentlySkipped;
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final isPastReference = widget.referenceDate != null &&
        CalendarScheduleCalculator.normalizeDate(widget.referenceDate!)
            .isBefore(today);

    final String noteText;
    if (isPastReference) {
      noteText =
          'Atua sobre o próximo disparo futuro sem alterar o histórico deste dia.';
    } else if (currentRoutine.type == RoutineType.periodic) {
      noteText =
          'Pula apenas o próximo disparo sem alterar a janela de repetição configurada.';
    } else {
      noteText =
          'Pula apenas o próximo disparo sem alterar os dias da semana configurados.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PRÓXIMA OCORRÊNCIA',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.1,
            fontWeight: FontWeight.bold,
            color: palette.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: (_isSaving || currentRoutine.id == null)
                ? null
                : () => _toggleSkipNext(currentRoutine),
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: Icon(
              isSkipped ? Icons.play_arrow_rounded : Icons.skip_next_rounded,
              size: 20,
            ),
            label: Text(
              isSkipped
                  ? 'Reativar próxima ocorrência'
                  : 'Pular próxima ocorrência',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: palette.surfaceVariant.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.border.withValues(alpha: 0.6)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: palette.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  noteText,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.textSecondary,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDateChip({
    required AppPaletteData palette,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? palette.primary : palette.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? palette.primary : palette.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 15,
                color: isSelected ? palette.onPrimary : palette.textPrimary,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? palette.onPrimary : palette.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooterAction({
    required AppPaletteData palette,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: palette.surfaceVariant.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: palette.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: palette.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
