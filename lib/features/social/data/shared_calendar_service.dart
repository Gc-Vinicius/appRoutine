import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/supabase_service.dart';
import '../domain/friend_profile.dart';
import '../domain/shared_calendar_model.dart';

/// Serviço de Calendários Compartilhados Isolados (PostgreSQL + Supabase Realtime).
class SharedCalendarService {
  static final SharedCalendarService _instance =
      SharedCalendarService._internal();
  factory SharedCalendarService() => _instance;
  SharedCalendarService._internal();

  static const String _profileColumns =
      'id, nome, username, friend_code, foto_url, current_streak, best_streak';

  final SupabaseService _supabase = SupabaseService();

  Future<SupabaseClient> _requireClient() async {
    final c = await _supabase.ensureClient();
    if (c == null) {
      throw Exception('Sem conexão com o servidor (offline).');
    }
    if (c.auth.currentUser == null) {
      throw Exception('Faça login para acessar os Calendários Compartilhados.');
    }
    return c;
  }

  /// Lista todos os calendários compartilhados dos quais o usuário participa.
  Future<List<SharedCalendarModel>> fetchMyCalendars() async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;

    final myMemberships = await c
        .from('shared_calendar_members')
        .select('calendar_id')
        .eq('user_id', myId);

    final calIds = (myMemberships as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map((m) => m['calendar_id'] as String)
        .toList();
    if (calIds.isEmpty) return const [];

    final calRows = await c
        .from('shared_calendars')
        .select('id, title, emoji, created_by, created_at')
        .inFilter('id', calIds)
        .order('created_at', ascending: false);

    final allMembersRows = await c
        .from('shared_calendar_members')
        .select('calendar_id, user_id')
        .inFilter('calendar_id', calIds);

    final userIds = <String>{};
    final calMemberIds = <String, List<String>>{};
    for (final row in (allMembersRows as List<dynamic>)
        .whereType<Map<String, dynamic>>()) {
      final cid = row['calendar_id'] as String;
      final uid = row['user_id'] as String;
      userIds.add(uid);
      calMemberIds.putIfAbsent(cid, () => <String>[]).add(uid);
    }

    final profilesMap = <String, FriendProfile>{};
    if (userIds.isNotEmpty) {
      final profileRows = await c
          .from('usuarios')
          .select(_profileColumns)
          .inFilter('id', userIds.toList());
      for (final item in (profileRows as List<dynamic>)
          .whereType<Map<String, dynamic>>()) {
        final p = FriendProfile.fromMap(item);
        profilesMap[p.id] = p;
      }
    }

    final List<SharedCalendarModel> result = [];
    for (final row in (calRows as List<dynamic>)
        .whereType<Map<String, dynamic>>()) {
      final cid = row['id'] as String;
      final memberUids = calMemberIds[cid] ?? const <String>[];
      final members = memberUids
          .map((uid) => profilesMap[uid] ?? FriendProfile(id: uid, nome: 'Usuário'))
          .toList();

      result.add(
        SharedCalendarModel(
          id: cid,
          title: (row['title'] as String?) ?? 'Calendário',
          emoji: (row['emoji'] as String?) ?? '📅',
          createdBy: row['created_by'] as String?,
          createdAt: row['created_at'] is String
              ? (DateTime.tryParse(row['created_at'] as String)?.toLocal() ??
                  DateTime.now())
              : DateTime.now(),
          members: members,
        ),
      );
    }

    return result;
  }

  /// Cria um novo calendário compartilhado com 1 ou mais amigos aceitos via RPC.
  Future<String> createCalendar({
    required String title,
    required String emoji,
    required List<String> memberIds,
  }) async {
    final c = await _requireClient();
    final res = await c.rpc(
      'create_shared_calendar',
      params: {
        'p_title': title.trim(),
        'p_emoji': emoji.trim().isEmpty ? '📅' : emoji.trim(),
        'p_member_ids': memberIds,
      },
    );
    return res.toString();
  }

  /// Busca todos os eventos de um calendário compartilhado em um intervalo de datas.
  Future<List<SharedCalendarEventModel>> fetchEventsForRange({
    required String calendarId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final c = await _requireClient();
    final startStr = _formatIsoDate(startDate);
    final endStr = _formatIsoDate(endDate);

    final rows = await c
        .from('shared_calendar_events')
        .select(
          'id, calendar_id, created_by, title, description, emoji, event_date, start_time, end_time, created_at',
        )
        .eq('calendar_id', calendarId)
        .gte('event_date', startStr)
        .lte('event_date', endStr)
        .order('event_date', ascending: true)
        .order('start_time', ascending: true);

    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(SharedCalendarEventModel.fromMap)
        .toList();
  }

  /// Cria um evento no calendário compartilhado.
  Future<SharedCalendarEventModel> createEvent({
    required String calendarId,
    required String title,
    String description = '',
    String emoji = '📌',
    required DateTime eventDate,
    String? startTime,
    String? endTime,
  }) async {
    final c = await _requireClient();
    final myId = c.auth.currentUser!.id;

    final inserted = await c
        .from('shared_calendar_events')
        .insert({
          'calendar_id': calendarId,
          'created_by': myId,
          'title': title.trim(),
          'description': description.trim(),
          'emoji': emoji.trim().isEmpty ? '📌' : emoji.trim(),
          'event_date': _formatIsoDate(eventDate),
          'start_time': startTime,
          'end_time': endTime,
        })
        .select(
          'id, calendar_id, created_by, title, description, emoji, event_date, start_time, end_time, created_at',
        )
        .single();

    return SharedCalendarEventModel.fromMap(inserted);
  }

  /// Exclui um evento do calendário compartilhado.
  Future<void> deleteEvent(int eventId) async {
    final c = await _requireClient();
    await c.from('shared_calendar_events').delete().eq('id', eventId);
  }

  /// Assina alterações em tempo real nos eventos de um calendário compartilhado.
  RealtimeChannel? subscribeToCalendarEvents({
    required String calendarId,
    required void Function() onChanged,
  }) {
    final c = _supabase.client;
    if (c == null) return null;

    final channel = c.channel('shared_cal_events_$calendarId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'shared_calendar_events',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'calendar_id',
          value: calendarId,
        ),
        callback: (_) {
          try {
            onChanged();
          } catch (e) {
            debugPrint('[SharedCalendarService] Realtime callback erro: $e');
          }
        },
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

  static String _formatIsoDate(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
