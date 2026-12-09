import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../routine/presentation/screens/auth_screen.dart';
import '../../domain/conversation_model.dart';
import '../../domain/friendship_model.dart';
import '../providers/social_provider.dart';
import 'add_friend_screen.dart';
import 'chat_screen.dart';
import 'create_group_screen.dart';
import 'create_shared_calendar_screen.dart';
import 'shared_calendar_detail_screen.dart';

class SocialHubScreen extends ConsumerStatefulWidget {
  const SocialHubScreen({super.key});

  @override
  ConsumerState<SocialHubScreen> createState() => _SocialHubScreenState();
}

class _SocialHubScreenState extends ConsumerState<SocialHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  RealtimeChannel? _hubChannel;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _setupRealtime();
    });
  }

  void _setupRealtime() {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    _hubChannel = ref.read(socialServiceProvider).subscribeToSocialUpdates(
      onUpdate: () {
        if (!mounted) return;
        ref.invalidate(friendshipsProvider);
        ref.invalidate(conversationsProvider);
      },
    );
  }

  @override
  void dispose() {
    ref.read(socialServiceProvider).unsubscribeChannel(_hubChannel);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openDirectChat(FriendshipModel friendship) async {
    try {
      final convId = await ref
          .read(socialServiceProvider)
          .openOrCreateDirectConversation(friendship.otherUser.id);
      ref.invalidate(conversationsProvider);
      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              conversationId: convId,
              title: friendship.otherUser.displayName,
              isGroup: false,
              members: [friendship.otherUser],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception:', '').trim()),
          ),
        );
      }
    }
  }

  Future<void> _refreshAll() async {
    ref.invalidate(mySocialProfileProvider);
    ref.invalidate(friendshipsProvider);
    ref.invalidate(conversationsProvider);
    ref.invalidate(sharedCalendarsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final user = ref.watch(currentUserProvider);

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Amigos & Chat')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.people_alt_outlined,
                  size: 64,
                  color: palette.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  'Conecte-se com seus amigos',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Entre na sua conta para adicionar amigos, trocar mensagens em tempo real, acompanhar ofensivas e compartilhar rotinas.',
                  style: TextStyle(fontSize: 13, color: palette.textMuted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AuthScreen()),
                    );
                  },
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('Entrar ou Criar Conta'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final incomingCount = ref.watch(incomingFriendRequestsProvider).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Amigos & Chat'),
        actions: [
          IconButton(
            tooltip: 'Novo Grupo',
            icon: const Icon(Icons.group_add_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Adicionar Amigo',
            icon: const Icon(Icons.person_add_alt_1_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AddFriendScreen()),
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: palette.primary,
          labelColor: palette.primary,
          unselectedLabelColor: palette.textMuted,
          tabs: [
            const Tab(icon: Icon(Icons.chat_bubble_outline), text: 'Conversas'),
            Tab(
              icon: Badge(
                isLabelVisible: incomingCount > 0,
                label: Text('$incomingCount'),
                child: const Icon(Icons.people_outline),
              ),
              text: 'Amigos',
            ),
            const Tab(
              icon: Icon(Icons.calendar_month_outlined),
              text: 'Calendários',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildConversationsTab(palette, user.id),
          _buildFriendsTab(palette, user.id),
          _buildSharedCalendarsTab(palette, user.id),
        ],
      ),
    );
  }

  Widget _buildConversationsTab(AppPaletteData palette, String myId) {
    final convsAsync = ref.watch(conversationsProvider);

    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: convsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Não foi possível carregar as conversas: $err',
              style: TextStyle(color: palette.textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        data: (conversations) {
          if (conversations.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(28),
              children: [
                const SizedBox(height: 48),
                Icon(
                  Icons.forum_outlined,
                  size: 52,
                  color: palette.textMuted,
                ),
                const SizedBox(height: 12),
                Text(
                  'Nenhuma conversa ainda',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Adicione um amigo ou crie um grupo para começar a conversar e compartilhar rotinas.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: palette.textMuted),
                ),
              ],
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: conversations.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final conv = conversations[index];
              return _buildConversationTile(conv, myId, palette);
            },
          );
        },
      ),
    );
  }

  Widget _buildConversationTile(
    ConversationModel conv,
    String myId,
    AppPaletteData palette,
  ) {
    final title = conv.displayTitleFor(myId);
    final photo = conv.displayPhotoFor(myId);
    final hh = conv.lastMessageAt.hour.toString().padLeft(2, '0');
    final mm = conv.lastMessageAt.minute.toString().padLeft(2, '0');

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: conv.hasUnread
                ? palette.primary.withValues(alpha: 0.6)
                : palette.border,
          ),
        ),
        leading: CircleAvatar(
          radius: 22,
          backgroundColor: palette.surfaceVariant,
          backgroundImage:
              (photo != null && photo.isNotEmpty) ? NetworkImage(photo) : null,
          onBackgroundImageError:
              (photo != null && photo.isNotEmpty) ? (_, __) {} : null,
          child: (photo == null || photo.isEmpty)
              ? Icon(
                  conv.isGroup ? Icons.groups_rounded : Icons.person_rounded,
                  color: palette.primary,
                )
              : null,
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: palette.textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          conv.lastMessagePreview ?? 'Toque para iniciar a conversa',
          style: TextStyle(
            fontSize: 12,
            color: conv.hasUnread ? palette.textPrimary : palette.textMuted,
            fontWeight: conv.hasUnread ? FontWeight.w600 : FontWeight.normal,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '$hh:$mm',
              style: TextStyle(fontSize: 11, color: palette.textMuted),
            ),
            if (conv.hasUnread) ...[
              const SizedBox(height: 4),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: palette.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatScreen(
                conversationId: conv.id,
                title: title,
                isGroup: conv.isGroup,
                members: conv.members,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFriendsTab(AppPaletteData palette, String myId) {
    final myProfile = ref.watch(mySocialProfileProvider).value;
    final friendshipsAsync = ref.watch(friendshipsProvider);

    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: friendshipsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Erro ao carregar amigos: $err',
              style: TextStyle(color: palette.textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        data: (all) {
          final incoming = all.where((f) => f.isIncomingFor(myId)).toList();
          final outgoing = all.where((f) => f.isOutgoingFor(myId)).toList();
          final accepted = all.where((f) => f.isAccepted).toList();

          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              if (myProfile?.friendCode != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surfaceVariant,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.badge_outlined,
                        size: 18,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Seu código: ${myProfile!.friendCode}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: myProfile.friendCode!),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Código copiado!'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('Copiar', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              if (incoming.isNotEmpty) ...[
                Text(
                  'CONVITES RECEBIDOS (${incoming.length})',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                    color: palette.primary,
                  ),
                ),
                const SizedBox(height: 8),
                for (final req in incoming)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: palette.primary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: palette.surfaceVariant,
                          child: Text(
                            req.otherUser.initial,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: palette.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                req.otherUser.displayName,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (req.otherUser.handleLabel.isNotEmpty)
                                Text(
                                  req.otherUser.handleLabel,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: palette.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Recusar',
                          icon: const Icon(Icons.close_rounded, color: Colors.redAccent),
                          onPressed: () async {
                            await ref
                                .read(socialServiceProvider)
                                .removeFriendship(req.id);
                            ref.invalidate(friendshipsProvider);
                          },
                        ),
                        ElevatedButton(
                          onPressed: () async {
                            await ref
                                .read(socialServiceProvider)
                                .acceptFriendRequest(req.id);
                            ref.invalidate(friendshipsProvider);
                          },
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          child: const Text(
                            'Aceitar',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
              ],

              Text(
                'MEUS AMIGOS (${accepted.length})',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                  color: palette.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              if (accepted.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'Você ainda não tem amigos conectados.\nToque no ícone + acima para buscar amigos!',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: palette.textMuted, fontSize: 13),
                    ),
                  ),
                )
              else
                for (final f in accepted)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: palette.surfaceVariant,
                          backgroundImage: (f.otherUser.fotoUrl != null &&
                                  f.otherUser.fotoUrl!.isNotEmpty)
                              ? NetworkImage(f.otherUser.fotoUrl!)
                              : null,
                          onBackgroundImageError: (f.otherUser.fotoUrl != null &&
                                  f.otherUser.fotoUrl!.isNotEmpty)
                              ? (_, __) {}
                              : null,
                          child: (f.otherUser.fotoUrl == null ||
                                  f.otherUser.fotoUrl!.isEmpty)
                              ? Text(
                                  f.otherUser.initial,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: palette.primary,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                f.otherUser.displayName,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: palette.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  if (f.otherUser.handleLabel.isNotEmpty) ...[
                                    Text(
                                      f.otherUser.handleLabel,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: palette.textMuted,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.primary.withValues(
                                        alpha: 0.14,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '🔥 ${f.otherUser.currentStreak}d',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: palette.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Conversar',
                          icon: Icon(
                            Icons.chat_rounded,
                            color: palette.primary,
                          ),
                          onPressed: () => _openDirectChat(f),
                        ),
                      ],
                    ),
                  ),

              if (outgoing.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'CONVITES ENVIADOS (${outgoing.length})',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                    color: palette.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                for (final req in outgoing)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: CircleAvatar(
                      backgroundColor: palette.surfaceVariant,
                      child: Text(req.otherUser.initial),
                    ),
                    title: Text(
                      req.otherUser.displayName,
                      style: TextStyle(color: palette.textPrimary),
                    ),
                    subtitle: Text(
                      'Aguardando resposta',
                      style: TextStyle(fontSize: 11.5, color: palette.textMuted),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        await ref
                            .read(socialServiceProvider)
                            .removeFriendship(req.id);
                        ref.invalidate(friendshipsProvider);
                      },
                      child: const Text('Cancelar'),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildSharedCalendarsTab(AppPaletteData palette, String myId) {
    final calsAsync = ref.watch(sharedCalendarsProvider);

    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: calsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'Não foi possível carregar os calendários compartilhados: $err',
              style: TextStyle(color: palette.textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        data: (calendars) {
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CreateSharedCalendarScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Novo Calendário Compartilhado'),
                ),
              ),
              const SizedBox(height: 14),
              if (calendars.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
                  child: Column(
                    children: [
                      Icon(
                        Icons.calendar_month_outlined,
                        size: 52,
                        color: palette.textMuted,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Nenhum calendário compartilhado ainda',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Crie um calendário isolado com 1 amigo ou grupo para combinar eventos sem mexer no seu calendário pessoal.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: palette.textMuted),
                      ),
                    ],
                  ),
                )
              else
                for (final cal in calendars)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(14),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: palette.border),
                        ),
                        leading: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: palette.surfaceVariant,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            cal.emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                        title: Text(
                          cal.title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: palette.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          cal.membersSummaryFor(myId),
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textMuted,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: palette.textMuted,
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => SharedCalendarDetailScreen(
                                calendarId: cal.id,
                                title: cal.title,
                                emoji: cal.emoji,
                                members: cal.members,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
