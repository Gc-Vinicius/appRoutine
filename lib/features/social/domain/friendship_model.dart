import 'friend_profile.dart';

enum FriendshipStatus { pending, accepted, blocked }

class FriendshipModel {
  final String id;
  final String requesterId;
  final String addresseeId;
  final FriendshipStatus status;
  final DateTime createdAt;
  final FriendProfile otherUser;

  const FriendshipModel({
    required this.id,
    required this.requesterId,
    required this.addresseeId,
    required this.status,
    required this.createdAt,
    required this.otherUser,
  });

  bool isIncomingFor(String currentUserId) =>
      status == FriendshipStatus.pending && addresseeId == currentUserId;

  bool isOutgoingFor(String currentUserId) =>
      status == FriendshipStatus.pending && requesterId == currentUserId;

  bool get isAccepted => status == FriendshipStatus.accepted;

  static FriendshipStatus parseStatus(String? raw) {
    switch (raw) {
      case 'accepted':
        return FriendshipStatus.accepted;
      case 'blocked':
        return FriendshipStatus.blocked;
      case 'pending':
      default:
        return FriendshipStatus.pending;
    }
  }
}
