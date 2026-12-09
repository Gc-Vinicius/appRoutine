import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/supabase_service.dart';
import '../../routine/domain/routine_model.dart';
import '../domain/chat_message_model.dart';
import '../domain/conversation_model.dart';
import '../domain/friend_profile.dart';
import '../domain/friendship_model.dart';

/// Serviço de conexões (amigos), chat 1-para-1/grupos e streaks via Supabase (PostgreSQL + Realtime).
class SocialService {
  static final SocialService _instance = SocialService._internal();
  factory SocialService() => _instance;
  SocialService._internal();

  static const String _profileColumns =
      'id, nome, username, friend_code, foto_url, current_streak, best_streak';

  final SupabaseService _supabase = SupabaseService();

  String? get currentUserId => _supabase.currentUser?.id;

  Future<SupabaseClient> _requireClient() async {
    final c = await _supabase.ensureClient();
    if (c == null) {
      throw Exception('Sem conexão com o servidor (offline).');
    }
    if (c.auth.currentUser == null) {
      throw Exception('Faça login para usar o recurso de Amigos e Chat.');
    }
    return c;
  }

  /// Garante que a linha do usuário exista em `usuarios` e retorna seu perfil social.
  Future<FriendProfile?> fetchMyProfile() async {
    final c = await _supabase.ensureClient();
    final user = c?.auth.currentUser;
    if (c == null || user == null) return null;

    try {
      final existing = await c
          .from('usuarios')
          .select(_profileColumns)
          .eq('id', user.id)
          .maybeSingle();
      if (existing != null) {
        return FriendProfile.fromMap(existing);
      }

      // Cria linha inicial caso o usuário tenha sido cadastrado antes da tabela existir
      final fallbackName = (user.userMetadata?['nome'] as String?) ??
          (user.userMetadata?['name'] as String?) ??
          user.email?.split('@').first ??
          'Usuário';
      final inserted = await c
          .from('usuarios')
          .upsert({'id': user.id, 'nome': fallbackName})
          .select(_profileColumns)
          .single();
      return FriendProfile.fromMap(inserted);
    } catch (e) {
      debugPrint('[SocialService] Erro ao carregar perfil social: $e');
      return null;
    }
  }

  /// Atualiza o @username do usuário atual.
  Future<FriendProfile> updateMyUsername(String rawUsername) async {
    final c = await _requireClient();
    final userId = c.auth.currentUser!.id;
    final clean = rawUsername
        .trim()
        .replaceAll(RegExp(r'^@+'), '')
        .toLowerCase();

    if (clean.length < 3 || !RegExp(r'^[a-z0-9._]+$').hasMatch(clean)) {
      throw Exception(
        'Use de 3 a 24 caracteres (letras, números, ponto ou underline).',
      );
    }

    try {
      final updated = await c
          .from('usuarios')
          .update({'username': clean})
          .eq('id', userId)
          .select(_profileColumns)
          .single();
      return FriendProfile.fromMap(updated);
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('duplicate') || msg.contains('unique')) {
        throw Exception('Este @username já está em uso por outro amigo.');
      }
      rethrow;
    }
  }

  /// Sincroniza a ofensiva (streak) local do usuário para exibição aos amigos.
  Future<void> syncMyStreaks({
    required int currentStreak,
    required int bestStreak,
  }) async {
    final c = _supabase.client;
    final user = c?.auth.currentUser;
    if (c == null || user == null) return;

    try {
      final now = DateTime.now();
      final dateStr =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await c.from('usuarios').update({
        'current_streak': currentStreak,
        'best_streak': bestStreak,
        'last_checkin_date': dateStr,
      }).eq('id', user.id);
    } catch (e) {
      debugPrint('[SocialService] Sync de streaks ignorado (offline): $e');
    }
  }

  /// Busca usuários por nome, @username ou código curto (`friend_code`).
  Future<List<FriendProfile>> searchUsers(String query) async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;
    final clean = query.trim().replaceAll(RegExp(r'^@+'), '');
    if (clean.length < 2) return const [];

    // Sanitiza caracteres especiais do filtro PostgREST
    final safe = clean.replaceAll(RegExp(r'[,()%]'), '');
    if (safe.isEmpty) return const [];

    final rows = await c
        .from('usuarios')
        .select(_profileColumns)
        .neq('id', myId)
        .or('nome.ilike.%$safe%,username.ilike.%$safe%,friend_code.ilike.%$safe%')
        .limit(20);

    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(FriendProfile.fromMap)
        .toList();
  }

  /// Carrega todas as amizades (aceitas e pendentes) do usuário atual.
  Future<List<FriendshipModel>> fetchFriendships() async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;

    final rows = await c
        .from('friendships')
        .select('id, requester_id, addressee_id, status, created_at')
        .or('requester_id.eq.$myId,addressee_id.eq.$myId')
        .order('created_at', ascending: false);

    final rawList = (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .toList();
    if (rawList.isEmpty) return const [];

    final otherIds = <String>{};
    for (final row in rawList) {
      final req = row['requester_id'] as String;
      final addr = row['addressee_id'] as String;
      otherIds.add(req == myId ? addr : req);
    }

    final profilesMap = await _fetchProfilesByIds(c, otherIds.toList());

    final List<FriendshipModel> result = [];
    for (final row in rawList) {
      final req = row['requester_id'] as String;
      final addr = row['addressee_id'] as String;
      final otherId = req == myId ? addr : req;
      final profile = profilesMap[otherId] ??
          FriendProfile(id: otherId, nome: 'Usuário');

      result.add(
        FriendshipModel(
          id: row['id'] as String,
          requesterId: req,
          addresseeId: addr,
          status: FriendshipModel.parseStatus(row['status'] as String?),
          createdAt: row['created_at'] is String
              ? (DateTime.tryParse(row['created_at'] as String)?.toLocal() ??
                  DateTime.now())
              : DateTime.now(),
          otherUser: profile,
        ),
      );
    }

    return result;
  }

  Future<Map<String, FriendProfile>> _fetchProfilesByIds(
    SupabaseClient c,
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    final rows = await c
        .from('usuarios')
        .select(_profileColumns)
        .inFilter('id', ids);
    final map = <String, FriendProfile>{};
    for (final item in (rows as List<dynamic>).whereType<Map<String, dynamic>>()) {
      final p = FriendProfile.fromMap(item);
      map[p.id] = p;
    }
    return map;
  }

  /// Envia pedido de amizade.
  Future<void> sendFriendRequest(String targetUserId) async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;
    try {
      await c.from('friendships').insert({
        'requester_id': myId,
        'addressee_id': targetUserId,
        'status': 'pending',
      });
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('duplicate') || msg.contains('unique')) {
        throw Exception('Já existe um convite ou amizade com este usuário.');
      }
      rethrow;
    }
  }

  /// Aceita um pedido de amizade recebido.
  Future<void> acceptFriendRequest(String friendshipId) async {
    final c = await _requireClient();
    await c
        .from('friendships')
        .update({
          'status': 'accepted',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', friendshipId);
  }

  /// Recusa convite ou remove amizade.
  Future<void> removeFriendship(String friendshipId) async {
    final c = await _requireClient();
    await c.from('friendships').delete().eq('id', friendshipId);
  }

  /// Carrega todas as conversas (DM e Grupos) do usuário atual ordenadas por atividade recente.
  Future<List<ConversationModel>> fetchConversations() async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;

    final myMemberships = await c
        .from('conversation_members')
        .select('conversation_id, last_read_at')
        .eq('user_id', myId);

    final membershipList = (myMemberships as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .toList();
    if (membershipList.isEmpty) return const [];

    final convIds = <String>[];
    final lastReadMap = <String, DateTime?>{};
    for (final m in membershipList) {
      final cid = m['conversation_id'] as String;
      convIds.add(cid);
      lastReadMap[cid] = m['last_read_at'] is String
          ? DateTime.tryParse(m['last_read_at'] as String)?.toLocal()
          : null;
    }

    final convRows = await c
        .from('conversations')
        .select('id, type, title, last_message_at, last_message_preview')
        .inFilter('id', convIds)
        .order('last_message_at', ascending: false);

    final allMembersRows = await c
        .from('conversation_members')
        .select('conversation_id, user_id')
        .inFilter('conversation_id', convIds);

    final memberUserIds = <String>{};
    final convMemberIds = <String, List<String>>{};
    for (final row in (allMembersRows as List<dynamic>)
        .whereType<Map<String, dynamic>>()) {
      final cid = row['conversation_id'] as String;
      final uid = row['user_id'] as String;
      memberUserIds.add(uid);
      convMemberIds.putIfAbsent(cid, () => <String>[]).add(uid);
    }

    final profilesMap = await _fetchProfilesByIds(c, memberUserIds.toList());

    final List<ConversationModel> conversations = [];
    for (final row in (convRows as List<dynamic>)
        .whereType<Map<String, dynamic>>()) {
      final cid = row['id'] as String;
      final uids = convMemberIds[cid] ?? const <String>[];
      final members = uids
          .map((uid) => profilesMap[uid] ?? FriendProfile(id: uid, nome: 'Usuário'))
          .toList();

      conversations.add(
        ConversationModel(
          id: cid,
          type: ConversationModel.parseType(row['type'] as String?),
          title: row['title'] as String?,
          lastMessageAt: row['last_message_at'] is String
              ? (DateTime.tryParse(row['last_message_at'] as String)?.toLocal() ??
                  DateTime.now())
              : DateTime.now(),
          lastMessagePreview: row['last_message_preview'] as String?,
          myLastReadAt: lastReadMap[cid],
          members: members,
        ),
      );
    }

    return conversations;
  }

  /// Abre ou cria conversa direta (1-para-1) com um amigo aceito via RPC.
  Future<String> openOrCreateDirectConversation(String friendId) async {
    final c = await _requireClient();
    final res = await c.rpc(
      'get_or_create_direct_conversation',
      params: {'p_friend_id': friendId},
    );
    return res.toString();
  }

  /// Cria um grupo com nome e lista de amigos aceitos via RPC.
  Future<String> createGroupConversation({
    required String title,
    required List<String> memberIds,
  }) async {
    final c = await _requireClient();
    final res = await c.rpc(
      'create_group_conversation',
      params: {
        'p_title': title.trim(),
        'p_member_ids': memberIds,
      },
    );
    return res.toString();
  }

  /// Marca conversa como lida.
  Future<void> markConversationRead(String conversationId) async {
    final c = _supabase.client;
    if (c == null || c.auth.currentUser == null) return;
    try {
      await c.rpc(
        'mark_conversation_read',
        params: {'p_conversation_id': conversationId},
      );
    } catch (_) {}
  }

  /// Busca mensagens de uma conversa (paginação por cursor `beforeId`, retorna mais recente primeiro).
  Future<List<ChatMessageModel>> fetchMessages(
    String conversationId, {
    int limit = 50,
    int? beforeId,
  }) async {
    final c = await _requireClient();
    var query = c
        .from('messages')
        .select('id, conversation_id, sender_id, type, content, metadata, created_at')
        .eq('conversation_id', conversationId);

    if (beforeId != null) {
      query = query.lt('id', beforeId);
    }

    final rows = await query.order('id', ascending: false).limit(limit);
    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(ChatMessageModel.fromMap)
        .toList();
  }

  /// Envia mensagem de texto simples.
  Future<ChatMessageModel> sendTextMessage({
    required String conversationId,
    required String text,
  }) async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;
    final clean = text.trim();
    if (clean.isEmpty) {
      throw Exception('Mensagem vazia.');
    }

    final inserted = await c
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': myId,
          'type': 'text',
          'content': clean,
          'metadata': const <String, dynamic>{},
        })
        .select('id, conversation_id, sender_id, type, content, metadata, created_at')
        .single();

    return ChatMessageModel.fromMap(inserted);
  }

  /// Compartilha uma rotina do appRoutine como card interativo no chat.
  Future<ChatMessageModel> sendRoutineShare({
    required String conversationId,
    required RoutineModel routine,
  }) async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;
    final inserted = await c
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': myId,
          'type': 'routine_share',
          'content': routine.title,
          'metadata': ChatMessageModel.metadataFromRoutine(routine),
        })
        .select('id, conversation_id, sender_id, type, content, metadata, created_at')
        .single();

    return ChatMessageModel.fromMap(inserted);
  }

  /// Envia uma cutucada / incentivo rápido no chat.
  Future<ChatMessageModel> sendNudge({
    required String conversationId,
    required String emoji,
    required String message,
  }) async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;
    final inserted = await c
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': myId,
          'type': 'nudge',
          'content': message,
          'metadata': {'emoji': emoji},
        })
        .select('id, conversation_id, sender_id, type, content, metadata, created_at')
        .single();

    return ChatMessageModel.fromMap(inserted);
  }

  /// Assina novas mensagens em tempo real para uma conversa via Supabase Realtime.
  RealtimeChannel? subscribeToMessages({
    required String conversationId,
    required void Function(ChatMessageModel message) onNewMessage,
  }) {
    final c = _supabase.client;
    if (c == null) return null;

    final channel = c.channel('chat_messages_$conversationId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'conversation_id',
          value: conversationId,
        ),
        callback: (payload) {
          try {
            final record = payload.newRecord;
            if (record.isNotEmpty) {
              onNewMessage(ChatMessageModel.fromMap(record));
            }
          } catch (e) {
            debugPrint('[SocialService] Erro ao processar mensagem realtime: $e');
          }
        },
      )
      ..subscribe();

    return channel;
  }

  /// Assina atualizações em amizades e conversas para atualizar o hub social em tempo real.
  RealtimeChannel? subscribeToSocialUpdates({
    required void Function() onUpdate,
  }) {
    final c = _supabase.client;
    if (c == null || c.auth.currentUser == null) return null;

    final channel = c.channel('social_hub_${c.auth.currentUser!.id}')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'friendships',
        callback: (_) => onUpdate(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'conversations',
        callback: (_) => onUpdate(),
      )
      ..subscribe();

    return channel;
  }

  Future<void> unsubscribeChannel(RealtimeChannel? channel) async {
    if (channel == null) return;
    final c = _supabase.client;
    if (c != null) {
      try {
        await c.removeChannel(channel);
      } catch (_) {}
    }
  }
}
