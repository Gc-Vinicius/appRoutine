import '../../../core/constants/app_constants.dart';
import '../../routine/domain/routine_model.dart';
import 'friend_profile.dart';

/// Calendário compartilhado isolado (entre 2 amigos ou grupo).
/// Nunca interfere no calendário pessoal offline (`routines.json`).
class SharedCalendarModel {
  final String id;
  final String title;
  final String emoji;
  final String? createdBy;
  final DateTime createdAt;
  final List<FriendProfile> members;

  const SharedCalendarModel({
    required this.id,
    required this.title,
    this.emoji = '📅',
    this.createdBy,
    required this.createdAt,
    this.members = const [],
  });

  String membersSummaryFor(String currentUserId) {
    final others = members.where((m) => m.id != currentUserId).toList();
    if (others.isEmpty) return 'Somente você';
    if (others.length == 1) return 'Com ${others.first.displayName}';
    if (others.length == 2) {
      return 'Com ${others[0].displayName} e ${others[1].displayName}';
    }
    return 'Com ${others[0].displayName} e +${others.length - 1} amigos';
  }
}

/// Evento de um calendário compartilhado (dia inteiro ou com horário marcado).
class SharedCalendarEventModel {
  final int id;
  final String calendarId;
  final String createdBy;
  final String title;
  final String description;
  final String emoji;
  final DateTime eventDate;
  final String? startTime; // 'HH:mm' ou null para dia inteiro
  final String? endTime;
  final DateTime createdAt;

  const SharedCalendarEventModel({
    required this.id,
    required this.calendarId,
    required this.createdBy,
    required this.title,
    this.description = '',
    this.emoji = '📌',
    required this.eventDate,
    this.startTime,
    this.endTime,
    required this.createdAt,
  });

  bool get isAllDay => startTime == null || startTime!.trim().isEmpty;

  String get timeLabel {
    if (isAllDay) return 'Dia inteiro';
    if (endTime != null && endTime!.trim().isNotEmpty) {
      return '$startTime – $endTime';
    }
    return startTime!;
  }

  String get dateKey =>
      '${eventDate.year.toString().padLeft(4, '0')}-${eventDate.month.toString().padLeft(2, '0')}-${eventDate.day.toString().padLeft(2, '0')}';

  static String? _normalizeTime(dynamic raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split(':');
    if (parts.length >= 2) {
      return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
    }
    return trimmed;
  }

  factory SharedCalendarEventModel.fromMap(Map<String, dynamic> map) {
    final rawDate = map['event_date'] as String?;
    DateTime parsedDate = DateTime.now();
    if (rawDate != null && rawDate.isNotEmpty) {
      final parts = rawDate.split('-');
      if (parts.length == 3) {
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        final d = int.tryParse(parts[2]);
        if (y != null && m != null && d != null) {
          parsedDate = DateTime(y, m, d);
        }
      }
    }

    return SharedCalendarEventModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      calendarId: (map['calendar_id'] as String?) ?? '',
      createdBy: (map['created_by'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      emoji: (map['emoji'] as String?) ?? '📌',
      eventDate: parsedDate,
      startTime: _normalizeTime(map['start_time']),
      endTime: _normalizeTime(map['end_time']),
      createdAt: map['created_at'] is String
          ? (DateTime.tryParse(map['created_at'] as String)?.toLocal() ??
              DateTime.now())
          : DateTime.now(),
    );
  }

  /// Constrói um lembrete pontual local para o celular/smartwatch do usuário
  /// sem alterar o evento compartilhado para os demais amigos.
  RoutineModel toPersonalReminderRoutine({bool isAlarm = false}) {
    int hour = 9;
    int minute = 0;
    if (!isAllDay) {
      final parts = startTime!.split(':');
      if (parts.length >= 2) {
        hour = (int.tryParse(parts[0]) ?? 9).clamp(0, 23);
        minute = (int.tryParse(parts[1]) ?? 0).clamp(0, 59);
      }
    }

    final cleanTitle = title.trim().isEmpty ? 'Evento Compartilhado' : title.trim();
    final safeTitle = cleanTitle.length > AppConstants.maxTitleLength
        ? cleanTitle.substring(0, AppConstants.maxTitleLength)
        : cleanTitle;

    final rawBody = description.trim().isNotEmpty
        ? description.trim()
        : 'Evento compartilhado em ${eventDate.day.toString().padLeft(2, '0')}/${eventDate.month.toString().padLeft(2, '0')}';
    final safeBody = rawBody.length > AppConstants.maxBodyLength
        ? rawBody.substring(0, AppConstants.maxBodyLength)
        : rawBody;

    final targetDate = DateTime(
      eventDate.year,
      eventDate.month,
      eventDate.day,
      hour,
      minute,
    );

    return RoutineModel(
      id: null,
      title: safeTitle,
      body: safeBody,
      type: RoutineType.punctual,
      category: RoutineCategory.general,
      customCategoryName: 'Evento',
      customCategoryEmoji: emoji,
      hour: hour,
      minute: minute,
      punctualDate: targetDate,
      isAlarm: isAlarm,
      isOneShot: false,
      isActive: targetDate.isAfter(DateTime.now()),
      createdAt: DateTime.now(),
    );
  }
}
