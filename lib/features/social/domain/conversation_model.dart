import 'friend_profile.dart';

enum ConversationType { direct, group }

class ConversationModel {
  final String id;
  final ConversationType type;
  final String? title;
  final DateTime lastMessageAt;
  final String? lastMessagePreview;
  final DateTime? myLastReadAt;
  final List<FriendProfile> members;

  const ConversationModel({
    required this.id,
    required this.type,
    this.title,
    required this.lastMessageAt,
    this.lastMessagePreview,
    this.myLastReadAt,
    this.members = const [],
  });

  bool get isGroup => type == ConversationType.group;

  bool get hasUnread =>
      lastMessagePreview != null &&
      myLastReadAt != null &&
      lastMessageAt.isAfter(myLastReadAt!);

  FriendProfile? otherMemberFor(String currentUserId) {
    for (final m in members) {
      if (m.id != currentUserId) return m;
    }
    return null;
  }

  String displayTitleFor(String currentUserId) {
    if (isGroup) {
      return (title != null && title!.trim().isNotEmpty)
          ? title!.trim()
          : 'Grupo de Amigos';
    }
    return otherMemberFor(currentUserId)?.displayName ?? 'Conversa';
  }

  String? displayPhotoFor(String currentUserId) {
    if (isGroup) return null;
    return otherMemberFor(currentUserId)?.fotoUrl;
  }

  static ConversationType parseType(String? raw) {
    return raw == 'group' ? ConversationType.group : ConversationType.direct;
  }
}
