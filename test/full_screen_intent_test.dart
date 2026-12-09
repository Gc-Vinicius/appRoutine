import 'package:flutter_test/flutter_test.dart';
import 'package:app_routine/core/services/notification_service.dart';
import 'package:app_routine/core/services/permission_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Full Screen Intent & Notification Tests', () {
    test('NotificationService tracks alarm screen open state', () {
      expect(NotificationService.isAlarmScreenOpen, isFalse);
      NotificationService.isAlarmScreenOpen = true;
      expect(NotificationService.isAlarmScreenOpen, isTrue);
      NotificationService.isAlarmScreenOpen = false;
      expect(NotificationService.isAlarmScreenOpen, isFalse);
    });

    test('SystemPermissionStatus handles full screen intent and count', () {
      const grantedStatus = SystemPermissionStatus(
        hasNotification: true,
        hasExactAlarm: true,
        hasBatteryOptimizationExemption: true,
        hasFullScreenIntent: true,
      );
      expect(grantedStatus.isAllGranted, isTrue);
      expect(grantedStatus.grantedCount, equals(4));
      expect(grantedStatus.totalCount, equals(4));

      const missingFullScreen = SystemPermissionStatus(
        hasNotification: true,
        hasExactAlarm: true,
        hasBatteryOptimizationExemption: true,
        hasFullScreenIntent: false,
      );
      expect(missingFullScreen.isAllGranted, isFalse);
      expect(missingFullScreen.grantedCount, equals(3));
    });

    test('AlarmNotificationPayload serializes and parses structured JSON safely', () {
      const original = AlarmNotificationPayload(
        routineId: 105,
        title: 'Acordar',
        body: 'Hora de levantar',
        isAlarm: true,
        isOneShot: false,
        snoozeCount: 2,
        isSnooze: true,
      );

      final parsed = AlarmNotificationPayload.tryParse(original.toJsonString());
      expect(parsed, isNotNull);
      expect(parsed!.routineId, equals(105));
      expect(parsed.title, equals('Acordar'));
      expect(parsed.body, equals('Hora de levantar'));
      expect(parsed.isAlarm, isTrue);
      expect(parsed.snoozeCount, equals(2));
      expect(parsed.isSnooze, isTrue);

      // Legacy plain-text payload must return null without throwing
      expect(AlarmNotificationPayload.tryParse('Legacy title'), isNull);
    });
  });
}
