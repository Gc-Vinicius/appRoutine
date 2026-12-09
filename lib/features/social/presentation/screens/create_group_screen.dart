import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/theme_provider.dart';
import '../providers/social_provider.dart';
import 'chat_screen.dart';

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _titleController = TextEditingController();
  final Set<String> _selectedIds = <String>{};
  bool _isCreating = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _createGroup() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um nome para o grupo.')),
      );
      return;
    }
    if (_selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione pelo menos 1 amigo.')),
      );
      return;
    }

    setState(() => _isCreating = true);
    try {
      final convId = await ref
          .read(socialServiceProvider)
          .createGroupConversation(
            title: title,
            memberIds: _selectedIds.toList(),
          );
      ref.invalidate(conversationsProvider);
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              conversationId: convId,
              title: title,
              isGroup: true,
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
        title: const Text('Novo Grupo'),
        actions: [
          TextButton(
            onPressed: _isCreating ? null : _createGroup,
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
              decoration: const InputDecoration(
                labelText: 'Nome do Grupo',
                hintText: 'Ex: Time Academia, Estudos...',
                prefixIcon: Icon(Icons.group_outlined),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'SELECIONE OS AMIGOS (${_selectedIds.length})',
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
                        'Adicione amigos primeiro para criar um grupo.',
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
                              backgroundImage: (friend.fotoUrl != null &&
                                      friend.fotoUrl!.isNotEmpty)
                                  ? NetworkImage(friend.fotoUrl!)
                                  : null,
                              onBackgroundImageError: (friend.fotoUrl != null &&
                                      friend.fotoUrl!.isNotEmpty)
                                  ? (_, __) {}
                                  : null,
                              child: (friend.fotoUrl == null ||
                                      friend.fotoUrl!.isEmpty)
                                  ? Text(
                                      friend.initial,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: palette.primary,
                                      ),
                                    )
                                  : null,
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
                  onPressed: _isCreating ? null : _createGroup,
                  icon: const Icon(Icons.group_add_rounded),
                  label: Text(
                    _isCreating ? 'Criando grupo...' : 'Criar Grupo',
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
