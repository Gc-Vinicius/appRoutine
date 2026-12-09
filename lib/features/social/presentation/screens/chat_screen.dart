import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../routine/domain/routine_model.dart';
import '../../../routine/presentation/providers/routine_provider.dart';
import '../../domain/chat_message_model.dart';
import '../../domain/friend_profile.dart';
import '../providers/social_provider.dart';
import 'create_shared_calendar_screen.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final String conversationId;
  final String title;
  final bool isGroup;
  final List<FriendProfile> members;

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.isGroup = false,
    this.members = const [],
  });

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  List<ChatMessageModel> _messages = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _isSending = false;
  final Set<int> _importedMessageIds = <int>{};
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadInitialMessages();
    _scrollController.addListener(_onScroll);
  }

  Future<void> _loadInitialMessages() async {
    final service = ref.read(socialServiceProvider);
    try {
      final list = await service.fetchMessages(widget.conversationId, limit: 50);
      await service.markConversationRead(widget.conversationId);
      ref.invalidate(conversationsProvider);

      if (mounted) {
        setState(() {
          _messages = list;
          _isLoading = false;
          _hasMore = list.length >= 50;
        });
      }

      _channel = service.subscribeToMessages(
        conversationId: widget.conversationId,
        onNewMessage: (msg) {
          if (!mounted) return;
          if (_messages.any((m) => m.id == msg.id)) return;
          setState(() {
            _messages = [msg, ..._messages];
          });
          service.markConversationRead(widget.conversationId);
          ref.invalidate(conversationsProvider);
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar chat: $e')),
        );
      }
    }
  }

  void _onScroll() {
    if (_isLoadingMore || !_hasMore || _messages.isEmpty) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 160) {
      _loadOlderMessages();
    }
  }

  Future<void> _loadOlderMessages() async {
    setState(() => _isLoadingMore = true);
    try {
      final oldestId = _messages.last.id;
      final older = await ref.read(socialServiceProvider).fetchMessages(
            widget.conversationId,
            limit: 40,
            beforeId: oldestId,
          );
      if (mounted) {
        setState(() {
          _messages = [..._messages, ...older];
          _hasMore = older.length >= 40;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  @override
  void dispose() {
    ref.read(socialServiceProvider).unsubscribeChannel(_channel);
    _scrollController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _sendText() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isSending) return;

    _inputController.clear();
    setState(() => _isSending = true);
    try {
      final sent = await ref.read(socialServiceProvider).sendTextMessage(
            conversationId: widget.conversationId,
            text: text,
          );
      if (mounted && !_messages.any((m) => m.id == sent.id)) {
        setState(() => _messages = [sent, ..._messages]);
      }
      ref.invalidate(conversationsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception:', '').trim()),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _showShareRoutineSheet(AppPaletteData palette) async {
    final routines = ref.read(routineListProvider);
    if (routines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Você ainda não tem rotinas criadas para compartilhar.'),
        ),
      );
      return;
    }

    final selected = await showModalBottomSheet<RoutineModel>(
      context: context,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Compartilhar Rotina no Chat',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: routines.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final r = routines[i];
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: palette.border),
                      ),
                      leading: Text(
                        r.displayCategoryEmoji,
                        style: const TextStyle(fontSize: 22),
                      ),
                      title: Text(
                        r.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: palette.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        '${r.formattedTime} • ${r.recurrenceSubtitle}',
                        style: TextStyle(fontSize: 12, color: palette.textMuted),
                      ),
                      trailing: Icon(
                        Icons.send_rounded,
                        size: 18,
                        color: palette.primary,
                      ),
                      onTap: () => Navigator.pop(ctx, r),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (selected == null || !mounted) return;
    try {
      final sent = await ref.read(socialServiceProvider).sendRoutineShare(
            conversationId: widget.conversationId,
            routine: selected,
          );
      if (mounted && !_messages.any((m) => m.id == sent.id)) {
        setState(() => _messages = [sent, ..._messages]);
      }
      ref.invalidate(conversationsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao compartilhar rotina: $e')),
        );
      }
    }
  }

  Future<void> _showNudgeSheet(AppPaletteData palette) async {
    const nudges = <({String emoji, String text})>[
      (emoji: '🔥', text: 'Bora manter a ofensiva hoje!'),
      (emoji: '💧', text: 'Lembrete amigo: já bebeu água?'),
      (emoji: '⏰', text: 'Não esquece da sua rotina agora!'),
      (emoji: '💪', text: 'Foco total! Você consegue!'),
    ];

    final chosen = await showModalBottomSheet<({String emoji, String text})>(
      context: context,
      backgroundColor: palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enviar Cutucada / Incentivo',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              for (final item in nudges)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: palette.border),
                    ),
                    leading: Text(
                      item.emoji,
                      style: const TextStyle(fontSize: 22),
                    ),
                    title: Text(
                      item.text,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, item),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (chosen == null || !mounted) return;
    try {
      final sent = await ref.read(socialServiceProvider).sendNudge(
            conversationId: widget.conversationId,
            emoji: chosen.emoji,
            message: chosen.text,
          );
      if (mounted && !_messages.any((m) => m.id == sent.id)) {
        setState(() => _messages = [sent, ..._messages]);
      }
      ref.invalidate(conversationsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao enviar cutucada: $e')),
        );
      }
    }
  }

  Future<void> _importRoutineFromMessage(ChatMessageModel msg) async {
    final routine = msg.toImportableRoutine();
    if (routine == null) return;
    await ref.read(routineListProvider.notifier).addOrUpdateRoutine(routine);
    if (mounted) {
      setState(() => _importedMessageIds.add(msg.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Rotina "${routine.title}" importada e agendada!'),
        ),
      );
    }
  }

  String _senderNameFor(String senderId) {
    for (final m in widget.members) {
      if (m.id == senderId) return m.displayName;
    }
    return 'Amigo';
  }

  String _formatHour(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final myId = ref.watch(currentUserProvider)?.id ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            if (widget.isGroup && widget.members.isNotEmpty)
              Text(
                '${widget.members.length} participantes',
                style: TextStyle(fontSize: 11, color: palette.textMuted),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Criar Calendário Compartilhado',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () {
              final otherIds = widget.members
                  .where((m) => m.id != myId)
                  .map((m) => m.id)
                  .toList();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CreateSharedCalendarScreen(
                    initialSelectedFriendIds: otherIds,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? Center(
                        child: Text(
                          'Nenhuma mensagem ainda.\nMande um oi ou compartilhe uma rotina!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        itemCount: _messages.length + (_isLoadingMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (_isLoadingMore && index == _messages.length) {
                            return const Padding(
                              padding: EdgeInsets.all(12),
                              child: Center(
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            );
                          }
                          final msg = _messages[index];
                          final isMine = msg.senderId == myId;
                          return _buildMessageBubble(msg, isMine, palette);
                        },
                      ),
          ),

          // Barra de entrada + atalhos de Rotina e Cutucada
          Container(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            decoration: BoxDecoration(
              color: palette.surface,
              border: Border(top: BorderSide(color: palette.border)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Compartilhar rotina',
                    icon: Icon(
                      Icons.alarm_add_rounded,
                      color: palette.primary,
                    ),
                    onPressed: () => _showShareRoutineSheet(palette),
                  ),
                  IconButton(
                    tooltip: 'Enviar cutucada',
                    icon: Icon(
                      Icons.local_fire_department_rounded,
                      color: palette.primary,
                    ),
                    onPressed: () => _showNudgeSheet(palette),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 1,
                      maxLines: 4,
                      onSubmitted: (_) => _sendText(),
                      decoration: InputDecoration(
                        hintText: 'Escreva uma mensagem...',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(color: palette.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(color: palette.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: palette.onPrimary,
                    ),
                    onPressed: _isSending ? null : _sendText,
                    icon: const Icon(Icons.send_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(
    ChatMessageModel msg,
    bool isMine,
    AppPaletteData palette,
  ) {
    final alignment = isMine ? Alignment.centerRight : Alignment.centerLeft;
    final showSenderName = widget.isGroup && !isMine;

    if (msg.type == ChatMessageType.nudge) {
      final emoji = (msg.metadata['emoji'] as String?) ?? '🔥';
      return Align(
        alignment: alignment,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: const BoxConstraints(maxWidth: 290),
          decoration: BoxDecoration(
            color: palette.primary.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.primary.withValues(alpha: 0.55)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showSenderName)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    _senderNameFor(msg.senderId),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: palette.primary,
                    ),
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      msg.content,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  _formatHour(msg.createdAt),
                  style: TextStyle(fontSize: 10, color: palette.textMuted),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (msg.type == ChatMessageType.routineShare) {
      final preview = msg.toImportableRoutine();
      final alreadyImported = _importedMessageIds.contains(msg.id);
      return Align(
        alignment: alignment,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.all(14),
          constraints: const BoxConstraints(maxWidth: 300),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: palette.primary.withValues(alpha: 0.5),
              width: 1.2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showSenderName)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    _senderNameFor(msg.senderId),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: palette.primary,
                    ),
                  ),
                ),
              Row(
                children: [
                  Text(
                    preview?.displayCategoryEmoji ?? '⏰',
                    style: const TextStyle(fontSize: 20),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      preview?.title ?? msg.content,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              if (preview != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${preview.formattedTime} • ${preview.alertTypeLabel} • ${preview.recurrenceSubtitle}',
                  style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
                ),
              ],
              const SizedBox(height: 10),
              if (!isMine && preview != null)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: alreadyImported
                        ? null
                        : () => _importRoutineFromMessage(msg),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                    ),
                    icon: Icon(
                      alreadyImported
                          ? Icons.check_circle_rounded
                          : Icons.download_rounded,
                      size: 16,
                    ),
                    label: Text(
                      alreadyImported
                          ? 'Rotina Importada'
                          : 'Importar em 1 Toque',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  _formatHour(msg.createdAt),
                  style: TextStyle(fontSize: 10, color: palette.textMuted),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Mensagem de texto padrão
    return Align(
      alignment: alignment,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 290),
        decoration: BoxDecoration(
          color: isMine ? palette.primary : palette.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMine ? 16 : 4),
            bottomRight: Radius.circular(isMine ? 4 : 16),
          ),
          border: isMine ? null : Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showSenderName)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  _senderNameFor(msg.senderId),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: palette.primary,
                  ),
                ),
              ),
            Text(
              msg.content,
              style: TextStyle(
                fontSize: 14,
                color: isMine ? palette.onPrimary : palette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                _formatHour(msg.createdAt),
                style: TextStyle(
                  fontSize: 10,
                  color: isMine
                      ? palette.onPrimary.withValues(alpha: 0.75)
                      : palette.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
