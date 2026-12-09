import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../routine/domain/calendar_schedule_calculator.dart';
import '../../../routine/presentation/providers/routine_provider.dart';
import '../../domain/friend_profile.dart';
import '../../domain/shared_calendar_model.dart';
import '../providers/social_provider.dart';

/// Tela de Calendário Compartilhado Isolado (grade mensal + agenda de eventos em tempo real).
/// Totalmente independente do calendário pessoal offline (`routines.json`).
class SharedCalendarDetailScreen extends ConsumerStatefulWidget {
  final String calendarId;
  final String title;
  final String emoji;
  final List<FriendProfile> members;

  const SharedCalendarDetailScreen({
    super.key,
    required this.calendarId,
    required this.title,
    this.emoji = '📅',
    this.members = const [],
  });

  @override
  ConsumerState<SharedCalendarDetailScreen> createState() =>
      _SharedCalendarDetailScreenState();
}

class _SharedCalendarDetailScreenState
    extends ConsumerState<SharedCalendarDetailScreen> {
  static const _monthNames = [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
    'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
  ];
  static const _weekHeaders = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];

  late DateTime _focusedMonth;
  late DateTime _selectedDate;
  List<SharedCalendarEventModel> _events = const [];
  bool _isLoading = true;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _focusedMonth = DateTime(now.year, now.month, 1);
    _loadMonthEvents();
    _setupRealtime();
  }

  void _setupRealtime() {
    _channel = ref
        .read(sharedCalendarServiceProvider)
        .subscribeToCalendarEvents(
          calendarId: widget.calendarId,
          onChanged: () {
            if (mounted) _loadMonthEvents(silent: true);
          },
        );
  }

  Future<void> _loadMonthEvents({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final start = DateTime(_focusedMonth.year, _focusedMonth.month, 1)
          .subtract(const Duration(days: 7));
      final end = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0)
          .add(const Duration(days: 7));

      final list = await ref
          .read(sharedCalendarServiceProvider)
          .fetchEventsForRange(
            calendarId: widget.calendarId,
            startDate: start,
            endDate: end,
          );
      if (mounted) {
        setState(() {
          _events = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar eventos: $e')),
        );
      }
    }
  }

  @override
  void dispose() {
    ref.read(sharedCalendarServiceProvider).unsubscribeChannel(_channel);
    super.dispose();
  }

  void _changeMonth(int delta) {
    final nextMonth = DateTime(_focusedMonth.year, _focusedMonth.month + delta, 1);
    final now = DateTime.now();
    final isCurrentMonth =
        nextMonth.year == now.year && nextMonth.month == now.month;
    setState(() {
      _focusedMonth = nextMonth;
      _selectedDate = isCurrentMonth
          ? DateTime(now.year, now.month, now.day)
          : nextMonth;
    });
    _loadMonthEvents();
  }

  void _goToToday() {
    final now = DateTime.now();
    setState(() {
      _focusedMonth = DateTime(now.year, now.month, 1);
      _selectedDate = DateTime(now.year, now.month, now.day);
    });
    _loadMonthEvents();
  }

  Future<void> _showCreateEventDialog(AppPaletteData palette) async {
    final result = await showDialog<
        ({
          String title,
          String description,
          String emoji,
          String? startTime,
          String? endTime,
        })>(
      context: context,
      builder: (_) => _CreateSharedEventDialog(
        selectedDate: _selectedDate,
        palette: palette,
      ),
    );
    if (result == null || !mounted) return;

    try {
      await ref.read(sharedCalendarServiceProvider).createEvent(
            calendarId: widget.calendarId,
            title: result.title,
            description: result.description,
            emoji: result.emoji,
            eventDate: _selectedDate,
            startTime: result.startTime,
            endTime: result.endTime,
          );
      await _loadMonthEvents(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao criar evento: $e')),
        );
      }
    }
  }

  Future<void> _addPersonalReminder(SharedCalendarEventModel event) async {
    final routine = event.toPersonalReminderRoutine(isAlarm: false);
    await ref.read(routineListProvider.notifier).addOrUpdateRoutine(routine);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Lembrete pessoal "${routine.title}" salvo no seu celular/relógio!',
          ),
        ),
      );
    }
  }

  Future<void> _deleteEvent(SharedCalendarEventModel event) async {
    try {
      await ref.read(sharedCalendarServiceProvider).deleteEvent(event.id);
      await _loadMonthEvents(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao excluir evento: $e')),
        );
      }
    }
  }

  String _creatorName(String userId) {
    for (final m in widget.members) {
      if (m.id == userId) return m.displayName;
    }
    return 'Amigo';
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final gridDays = CalendarScheduleCalculator.buildMonthGridDays(
      _focusedMonth.year,
      _focusedMonth.month,
    );
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final selectedKey = CalendarScheduleCalculator.dateKey(_selectedDate);

    final eventsByDate = <String, List<SharedCalendarEventModel>>{};
    for (final ev in _events) {
      eventsByDate.putIfAbsent(ev.dateKey, () => []).add(ev);
    }
    final selectedEvents = eventsByDate[selectedKey] ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                widget.title,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _goToToday,
            child: const Text('Hoje'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateEventDialog(palette),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Novo Evento'),
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadMonthEvents(silent: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
          children: [
            // Banner discreto reforçando isolamento do calendário pessoal
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: palette.surfaceVariant,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.groups_outlined, size: 16, color: palette.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Calendário compartilhado isolado — não altera suas rotinas pessoais.',
                      style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Navegação de Mês
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => _changeMonth(-1),
                ),
                Text(
                  '${_monthNames[_focusedMonth.month - 1]} ${_focusedMonth.year}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => _changeMonth(1),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Cabeçalho Seg..Dom
            Row(
              children: _weekHeaders
                  .map(
                    (d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 6),

            // Grade Mensal
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: gridDays.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 1.0,
              ),
              itemBuilder: (context, index) {
                final day = gridDays[index];
                final isCurrentMonth = day.month == _focusedMonth.month;
                final isSelected =
                    CalendarScheduleCalculator.isSameDay(day, _selectedDate);
                final isToday = CalendarScheduleCalculator.isSameDay(day, today);
                final dayEvents =
                    eventsByDate[CalendarScheduleCalculator.dateKey(day)] ??
                        const [];

                return Material(
                  color: isSelected
                      ? palette.primary
                      : (isToday
                          ? palette.primary.withValues(alpha: 0.14)
                          : palette.surface),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _selectedDate = day),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? palette.primary
                              : (isToday
                                  ? palette.primary.withValues(alpha: 0.6)
                                  : palette.border.withValues(alpha: 0.5)),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${day.day}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected || isToday
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSelected
                                  ? palette.onPrimary
                                  : (isCurrentMonth
                                      ? palette.textPrimary
                                      : palette.textMuted.withValues(alpha: 0.45)),
                            ),
                          ),
                          if (dayEvents.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(
                                dayEvents.length.clamp(1, 3),
                                (_) => Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(horizontal: 1),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isSelected
                                        ? palette.onPrimary
                                        : palette.primary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),

            // Agenda do Dia Selecionado
            Text(
              'EVENTOS EM ${_selectedDate.day.toString().padLeft(2, '0')}/${_selectedDate.month.toString().padLeft(2, '0')}/${_selectedDate.year}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
                color: palette.textMuted,
              ),
            ),
            const SizedBox(height: 10),

            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (selectedEvents.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.border),
                ),
                child: Text(
                  'Nenhum evento combinado para esta data.\nToque em "+ Novo Evento" para adicionar!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: palette.textMuted),
                ),
              )
            else
              for (final ev in selectedEvents)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(ev.emoji, style: const TextStyle(fontSize: 22)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ev.title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${ev.timeLabel} • Criado por ${_creatorName(ev.createdBy)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: palette.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Excluir evento',
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: Colors.redAccent,
                            ),
                            onPressed: () => _deleteEvent(ev),
                          ),
                        ],
                      ),
                      if (ev.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          ev.description,
                          style: TextStyle(
                            fontSize: 13,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _addPersonalReminder(ev),
                          icon: const Icon(Icons.notifications_active_outlined, size: 16),
                          label: const Text(
                            'Lembrar no meu celular/relógio',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _CreateSharedEventDialog extends StatefulWidget {
  final DateTime selectedDate;
  final AppPaletteData palette;

  const _CreateSharedEventDialog({
    required this.selectedDate,
    required this.palette,
  });

  @override
  State<_CreateSharedEventDialog> createState() =>
      _CreateSharedEventDialogState();
}

class _CreateSharedEventDialogState extends State<_CreateSharedEventDialog> {
  static const _emojis = ['📌', '🎉', '🍽️', '🏋️', '✈️', '🎬', '💼', '❤️'];

  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  String _emoji = '📌';
  bool _isAllDay = true;
  TimeOfDay _startTime = const TimeOfDay(hour: 19, minute: 0);

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final dateStr =
        '${widget.selectedDate.day.toString().padLeft(2, '0')}/${widget.selectedDate.month.toString().padLeft(2, '0')}/${widget.selectedDate.year}';

    return AlertDialog(
      backgroundColor: palette.surface,
      title: Text('Evento em $dateStr'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _emojis.map((e) {
                final selected = _emoji == e;
                return InkWell(
                  onTap: () => setState(() => _emoji = e),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: selected
                          ? palette.primary.withValues(alpha: 0.2)
                          : palette.surfaceVariant,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: selected ? palette.primary : palette.border,
                      ),
                    ),
                    child: Text(e, style: const TextStyle(fontSize: 18)),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Título do Evento',
                hintText: 'Ex: Jantar, Cinema, Treino...',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Detalhes (opcional)',
                hintText: 'Local, observações...',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dia inteiro', style: TextStyle(fontSize: 13)),
              value: _isAllDay,
              onChanged: (val) => setState(() => _isAllDay = val),
            ),
            if (!_isAllDay)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.access_time, color: palette.primary),
                title: Text(
                  'Horário: ${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}',
                ),
                trailing: const Text('Alterar'),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _startTime,
                  );
                  if (picked != null && mounted) {
                    setState(() => _startTime = picked);
                  }
                },
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancelar', style: TextStyle(color: palette.textMuted)),
        ),
        ElevatedButton(
          onPressed: () {
            final title = _titleController.text.trim();
            if (title.isEmpty) return;
            final startStr = _isAllDay
                ? null
                : '${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}:00';
            Navigator.pop(
              context,
              (
                title: title,
                description: _descController.text.trim(),
                emoji: _emoji,
                startTime: startStr,
                endTime: null,
              ),
            );
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
