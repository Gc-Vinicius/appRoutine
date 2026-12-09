import '../../../core/constants/app_constants.dart';
import '../../routine/domain/routine_model.dart';

enum ChatMessageType { text, routineShare, nudge }

class ChatMessageModel {
  final int id;
  final String conversationId;
  final String senderId;
  final ChatMessageType type;
  final String content;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;

  const ChatMessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.type,
    required this.content,
    this.metadata = const {},
    required this.createdAt,
  });

  static ChatMessageType parseType(String? raw) {
    switch (raw) {
      case 'routine_share':
        return ChatMessageType.routineShare;
      case 'nudge':
        return ChatMessageType.nudge;
      case 'text':
      default:
        return ChatMessageType.text;
    }
  }

  static String typeToDb(ChatMessageType type) {
    switch (type) {
      case ChatMessageType.routineShare:
        return 'routine_share';
      case ChatMessageType.nudge:
        return 'nudge';
      case ChatMessageType.text:
        return 'text';
    }
  }

  factory ChatMessageModel.fromMap(Map<String, dynamic> map) {
    final rawMeta = map['metadata'];
    return ChatMessageModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      conversationId: (map['conversation_id'] as String?) ?? '',
      senderId: (map['sender_id'] as String?) ?? '',
      type: parseType(map['type'] as String?),
      content: (map['content'] as String?) ?? '',
      metadata: rawMeta is Map<String, dynamic>
          ? Map<String, dynamic>.from(rawMeta)
          : const {},
      createdAt: map['created_at'] is String
          ? (DateTime.tryParse(map['created_at'] as String)?.toLocal() ??
              DateTime.now())
          : DateTime.now(),
    );
  }

  /// Converte um RoutineModel local para o payload JSONB de compartilhamento no chat.
  static Map<String, dynamic> metadataFromRoutine(RoutineModel routine) {
    return {
      'title': routine.title,
      'body': routine.body,
      'routineType': routine.type.name,
      'category': routine.category.name,
      'customCategoryName': routine.customCategoryName,
      'customCategoryEmoji': routine.customCategoryEmoji,
      'hour': routine.hour,
      'minute': routine.minute,
      'weekdays': routine.weekdays,
      'intervalMinutes': routine.intervalMinutes,
      'windowStartHour': routine.windowStartHour,
      'windowEndHour': routine.windowEndHour,
      'isAlarm': routine.isAlarm,
    };
  }

  /// Constrói um RoutineModel pronto para importar no dispositivo do amigo (1 toque),
  /// respeitando os limites ergonômicos de 30/70 chars do smartwatch.
  RoutineModel? toImportableRoutine() {
    if (type != ChatMessageType.routineShare) return null;
    final rawTitle = ((metadata['title'] as String?) ?? content).trim();
    if (rawTitle.isEmpty) return null;
    final rawBody = ((metadata['body'] as String?) ?? rawTitle).trim();

    final title = rawTitle.length > AppConstants.maxTitleLength
        ? rawTitle.substring(0, AppConstants.maxTitleLength)
        : rawTitle;
    final body = rawBody.length > AppConstants.maxBodyLength
        ? rawBody.substring(0, AppConstants.maxBodyLength)
        : rawBody;

    final routineType = RoutineType.values.firstWhere(
      (t) => t.name == metadata['routineType'],
      orElse: () => RoutineType.recurring,
    );
    final category = RoutineCategory.values.firstWhere(
      (c) => c.name == metadata['category'],
      orElse: () => RoutineCategory.general,
    );

    final hour = ((metadata['hour'] as num?)?.toInt() ?? 8).clamp(0, 23);
    final minute = ((metadata['minute'] as num?)?.toInt() ?? 0).clamp(0, 59);
    final rawWeekdays = (metadata['weekdays'] as List<dynamic>?)
            ?.whereType<num>()
            .map((e) => e.toInt())
            .where((d) => d >= 1 && d <= 7)
            .toList() ??
        const <int>[];
    final weekdays = routineType == RoutineType.recurring
        ? (rawWeekdays.isEmpty ? [1, 2, 3, 4, 5] : rawWeekdays)
        : const <int>[];

    final intervalMinutes = routineType == RoutineType.periodic
        ? (((metadata['intervalMinutes'] as num?)?.toInt() ?? 120)
            .clamp(15, 720))
        : null;
    final windowStart = routineType == RoutineType.periodic
        ? (((metadata['windowStartHour'] as num?)?.toInt() ?? 8).clamp(0, 22))
        : null;
    final windowEnd = routineType == RoutineType.periodic
        ? (((metadata['windowEndHour'] as num?)?.toInt() ?? 20)
            .clamp((windowStart ?? 8) + 1, 23))
        : null;

    DateTime? punctualDate;
    if (routineType == RoutineType.punctual) {
      final now = DateTime.now();
      var candidate = DateTime(now.year, now.month, now.day, hour, minute);
      if (!candidate.isAfter(now)) {
        candidate = DateTime(now.year, now.month, now.day + 1, hour, minute);
      }
      punctualDate = candidate;
    }

    return RoutineModel(
      id: null,
      title: title,
      body: body,
      type: routineType,
      category: category,
      customCategoryName: metadata['customCategoryName'] as String?,
      customCategoryEmoji: metadata['customCategoryEmoji'] as String?,
      hour: hour,
      minute: minute,
      weekdays: weekdays,
      intervalMinutes: intervalMinutes,
      windowStartHour: windowStart,
      windowEndHour: windowEnd,
      punctualDate: punctualDate,
      isAlarm: (metadata['isAlarm'] as bool?) ?? true,
      isOneShot: false,
      isActive: true,
      createdAt: DateTime.now(),
    );
  }
}
