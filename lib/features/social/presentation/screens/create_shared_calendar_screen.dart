import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/theme_provider.dart';
import '../providers/social_provider.dart';
import 'shared_calendar_detail_screen.dart';

class CreateSharedCalendarScreen extends ConsumerStatefulWidget {
  final List<String> initialSelectedFriendIds;

  const CreateSharedCalendarScreen({
    super.key,
    this.initialSelectedFriendIds = const [],
  });

  @override
  ConsumerState<CreateSharedCalendarScreen> createState() =>
      _CreateSharedCalendarScreenState();
}

class _CreateSharedCalendarScreenState
    extends ConsumerState<CreateSharedCalendarScreen> {
  static const _emojis = [
    '📅', '💑', '🏋️', '✈️', '🎉', '📚', '💼', '🎮', '🍔', '⚽', '🎵', '🌿',
  ];

  final _titleController = TextEditingController();
  late final Set<String> _selectedIds;
  String _selectedEmoji = '📅';
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    _selectedIds = Set<String>.from(widget.initialSelectedFriendIds);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _createCalendar() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um nome para o calendário.')),
      );
      return;
    }
    if (_selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecione pelo menos 1 amigo para compartilhar.'),
        ),
      );
      return;
    }

    setState(() => _isCreating = true);
    try {
      final calId = await ref
          .read(sharedCalendarServiceProvider)
          .createCalendar(
            title: title,
            emoji: _selectedEmoji,
            memberIds: _selectedIds.toList(),
          );
      ref.invalidate(sharedCalendarsProvider);

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => SharedCalendarDetailScreen(
              calendarId: calId,
              title: title,
              emoji: _selectedEmoji,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isCreating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception:', '').trim()),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final friends = ref.watch(acceptedFriendsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Novo Calendário Compartilhado'),
        actions: [
          TextButton(
            onPressed: _isCreating ? null : _createCalendar,
            child: const Text('Criar'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleController,
              maxLength: 50,
              decoration: InputDecoration(
                labelText: 'Nome do Calendário',
                hintText: 'Ex: Nós Dois, Viagem, Treinos...',
                prefixIcon: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _selectedEmoji,
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'ÍCONE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
                color: palette.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _emojis.map((emoji) {
                final isSelected = _selectedEmoji == emoji;
                return InkWell(
                  onTap: () => setState(() => _selectedEmoji = emoji),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? palette.primary.withValues(alpha: 0.2)
                          : palette.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? palette.primary : palette.border,
                        width: isSelected ? 1.6 : 1,
                      ),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 20)),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              'COMPARTILHAR COM (${_selectedIds.length})',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
                color: palette.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: friends.isEmpty
                  ? Center(
                      child: Text(
                        'Adicione amigos primeiro para criar um calendário compartilhado.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: palette.textMuted),
                      ),
                    )
                  : ListView.separated(
                      itemCount: friends.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final friend = friends[index].otherUser;
                        final isChecked = _selectedIds.contains(friend.id);
                        return Material(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(12),
                          child: CheckboxListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isChecked
                                    ? palette.primary
                                    : palette.border,
                              ),
                            ),
                            value: isChecked,
                            onChanged: (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedIds.add(friend.id);
                                } else {
                                  _selectedIds.remove(friend.id);
                                }
                              });
                            },
                            secondary: CircleAvatar(
                              backgroundColor: palette.surfaceVariant,
                              child: Text(
                                friend.initial,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: palette.primary,
                                ),
                              ),
                            ),
                            title: Text(
                              friend.displayName,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: palette.textPrimary,
                              ),
                            ),
                            subtitle: friend.handleLabel.isNotEmpty
                                ? Text(
                                    friend.handleLabel,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: palette.textMuted,
                                    ),
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 12),
            SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isCreating ? null : _createCalendar,
                  icon: const Icon(Icons.calendar_month_rounded),
                  label: Text(
                    _isCreating
                        ? 'Criando calendário...'
                        : 'Criar Calendário Compartilhado',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
