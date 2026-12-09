import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../data/shared_calendar_service.dart';
import '../../data/social_service.dart';
import '../../domain/conversation_model.dart';
import '../../domain/friend_profile.dart';
import '../../domain/friendship_model.dart';
import '../../domain/shared_calendar_model.dart';

final socialServiceProvider = Provider<SocialService>((ref) {
  return SocialService();
});

final sharedCalendarServiceProvider = Provider<SharedCalendarService>((ref) {
  return SharedCalendarService();
});

/// Lista de calendários compartilhados isolados do usuário autenticado
final sharedCalendarsProvider =
    FutureProvider<List<SharedCalendarModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return await ref.read(sharedCalendarServiceProvider).fetchMyCalendars();
});

/// Perfil social do usuário autenticado (com @username, friend_code e streaks)
final mySocialProfileProvider = FutureProvider<FriendProfile?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return await ref.read(socialServiceProvider).fetchMyProfile();
});

/// Lista completa de amizades (aceitas e pendentes)
final friendshipsProvider = FutureProvider<List<FriendshipModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return await ref.read(socialServiceProvider).fetchFriendships();
});

/// Amigos aceitos
final acceptedFriendsProvider = Provider<List<FriendshipModel>>((ref) {
  final list = ref.watch(friendshipsProvider).value ?? const [];
  return list.where((f) => f.isAccepted).toList();
});

/// Pedidos de amizade recebidos (pendentes)
final incomingFriendRequestsProvider = Provider<List<FriendshipModel>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  final list = ref.watch(friendshipsProvider).value ?? const [];
  return list.where((f) => f.isIncomingFor(user.id)).toList();
});

/// Lista de conversas (DM e Grupos)
final conversationsProvider =
    FutureProvider<List<ConversationModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return await ref.read(socialServiceProvider).fetchConversations();
});

/// Total de badges pendentes (convites recebidos + conversas não lidas)
final socialBadgeCountProvider = Provider<int>((ref) {
  final incoming = ref.watch(incomingFriendRequestsProvider).length;
  final unreadConvs = (ref.watch(conversationsProvider).value ?? const [])
      .where((c) => c.hasUnread)
      .length;
  return incoming + unreadConvs;
});
