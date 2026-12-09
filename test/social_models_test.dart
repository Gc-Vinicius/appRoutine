import 'package:flutter_test/flutter_test.dart';
import 'package:app_routine/core/constants/app_constants.dart';
import 'package:app_routine/features/routine/domain/routine_model.dart';
import 'package:app_routine/features/social/domain/chat_message_model.dart';
import 'package:app_routine/features/social/domain/conversation_model.dart';
import 'package:app_routine/features/social/domain/friend_profile.dart';
import 'package:app_routine/features/social/domain/friendship_model.dart';
import 'package:app_routine/features/social/domain/shared_calendar_model.dart';

void main() {
  group('Social Domain Models Tests', () {
    test('FriendProfile parses map and resolves handleLabel fallback', () {
      final withUsername = FriendProfile.fromMap({
        'id': 'u1',
        'nome': 'Vinicius',
        'username': 'vini',
        'friend_code': 'VINI-4821',
        'current_streak': 7,
        'best_streak': 14,
      });
      expect(withUsername.displayName, equals('Vinicius'));
      expect(withUsername.handleLabel, equals('@vini'));
      expect(withUsername.currentStreak, equals(7));
      expect(withUsername.bestStreak, equals(14));

      final onlyCode = FriendProfile.fromMap({
        'id': 'u2',
        'nome': 'Ana',
        'friend_code': 'ANA-1234',
      });
      expect(onlyCode.handleLabel, equals('ANA-1234'));
    });

    test('FriendshipModel detects incoming, outgoing and accepted states', () {
      const friend = FriendProfile(id: 'u2', nome: 'Ana');
      final incoming = FriendshipModel(
        id: 'f1',
        requesterId: 'u2',
        addresseeId: 'u1',
        status: FriendshipStatus.pending,
        createdAt: DateTime(2026, 12, 9),
        otherUser: friend,
      );
      expect(incoming.isIncomingFor('u1'), isTrue);
      expect(incoming.isOutgoingFor('u1'), isFalse);
      expect(incoming.isAccepted, isFalse);

      final accepted = FriendshipModel(
        id: 'f2',
        requesterId: 'u1',
        addresseeId: 'u2',
        status: FriendshipStatus.accepted,
        createdAt: DateTime(2026, 12, 9),
        otherUser: friend,
      );
      expect(accepted.isAccepted, isTrue);
    });

    test('ConversationModel computes displayTitle and unread status', () {
      final now = DateTime(2026, 12, 9, 12, 0);
      final dm = ConversationModel(
        id: 'c1',
        type: ConversationType.direct,
        lastMessageAt: now,
        lastMessagePreview: 'Bora treinar!',
        myLastReadAt: now.subtract(const Duration(minutes: 5)),
        members: const [
          FriendProfile(id: 'u1', nome: 'Vinicius'),
          FriendProfile(id: 'u2', nome: 'Ana'),
        ],
      );
      expect(dm.displayTitleFor('u1'), equals('Ana'));
      expect(dm.hasUnread, isTrue);

      final group = ConversationModel(
        id: 'c2',
        type: ConversationType.group,
        title: 'Time Academia',
        lastMessageAt: now,
        lastMessagePreview: 'Partiu',
        myLastReadAt: now.add(const Duration(seconds: 1)),
      );
      expect(group.displayTitleFor('u1'), equals('Time Academia'));
      expect(group.hasUnread, isFalse);
    });

    test('ChatMessageModel routineShare round-trips and enforces 30/70 smartwatch limits', () {
      final longRoutine = RoutineModel(
        id: 101,
        title: 'Titulo Muito Grande Que Ultrapassa Os 30 Caracteres Permitidos',
        body:
            'Corpo extremamente longo que certamente ultrapassa o limite rigido de setenta caracteres do relogio Haylou Solar Neo',
        type: RoutineType.periodic,
        category: RoutineCategory.water,
        hour: 8,
        minute: 0,
        intervalMinutes: 90,
        windowStartHour: 8,
        windowEndHour: 20,
        isAlarm: false,
        createdAt: DateTime(2026, 12, 9),
      );

      final meta = ChatMessageModel.metadataFromRoutine(longRoutine);
      final msg = ChatMessageModel.fromMap({
        'id': 42,
        'conversation_id': 'c1',
        'sender_id': 'u2',
        'type': 'routine_share',
        'content': longRoutine.title,
        'metadata': meta,
        'created_at': '2026-12-09T12:00:00Z',
      });

      final imported = msg.toImportableRoutine();
      expect(imported, isNotNull);
      expect(imported!.id, isNull);
      expect(imported.title.length, lessThanOrEqualTo(AppConstants.maxTitleLength));
      expect(imported.body.length, lessThanOrEqualTo(AppConstants.maxBodyLength));
      expect(imported.type, equals(RoutineType.periodic));
      expect(imported.intervalMinutes, equals(90));
      expect(imported.windowStartHour, equals(8));
      expect(imported.windowEndHour, equals(20));
      expect(imported.isAlarm, isFalse);
    });

    test('SharedCalendarModel & SharedCalendarEventModel parse and create local reminders safely', () {
      final cal = SharedCalendarModel(
        id: 'cal1',
        title: 'Nós Dois',
        emoji: '💑',
        createdAt: DateTime(2026, 12, 9),
        members: const [
          FriendProfile(id: 'u1', nome: 'Vinicius'),
          FriendProfile(id: 'u2', nome: 'Ana'),
        ],
      );
      expect(cal.membersSummaryFor('u1'), equals('Com Ana'));

      final event = SharedCalendarEventModel.fromMap({
        'id': 77,
        'calendar_id': 'cal1',
        'created_by': 'u2',
        'title': 'Jantar Comemorativo Muito Longo Que Passa De Trinta Caracteres',
        'description': 'Restaurante no centro com os amigos',
        'emoji': '🍽️',
        'event_date': '2026-12-20',
        'start_time': '20:30:00',
        'created_at': '2026-12-09T12:00:00Z',
      });
      expect(event.isAllDay, isFalse);
      expect(event.timeLabel, equals('20:30'));
      expect(event.dateKey, equals('2026-12-20'));

      final reminder = event.toPersonalReminderRoutine();
      expect(reminder.type, equals(RoutineType.punctual));
      expect(reminder.isAlarm, isFalse);
      expect(reminder.hour, equals(20));
      expect(reminder.minute, equals(30));
      expect(reminder.title.length, lessThanOrEqualTo(AppConstants.maxTitleLength));
      expect(reminder.body.length, lessThanOrEqualTo(AppConstants.maxBodyLength));
    });
  });
}
