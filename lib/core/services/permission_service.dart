import 'dart:io' show Platform;
import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'notification_service.dart';

class SystemPermissionStatus {
  final bool hasNotification;
  final bool hasExactAlarm;
  final bool hasBatteryOptimizationExemption;
  final bool hasFullScreenIntent;

  const SystemPermissionStatus({
    required this.hasNotification,
    required this.hasExactAlarm,
    required this.hasBatteryOptimizationExemption,
    this.hasFullScreenIntent = true,
  });

  int get totalCount => 4;

  bool get isAllGranted =>
      hasNotification &&
      hasExactAlarm &&
      hasBatteryOptimizationExemption &&
      hasFullScreenIntent;

  int get grantedCount {
    int count = 0;
    if (hasNotification) count++;
    if (hasExactAlarm) count++;
    if (hasBatteryOptimizationExemption) count++;
    if (hasFullScreenIntent) count++;
    return count;
  }
}

class PermissionService {
  static final PermissionService _instance = PermissionService._internal();
  factory PermissionService() => _instance;
  PermissionService._internal();

  static const MethodChannel _alarmWindowChannel =
      MethodChannel('com.example.app_routine/alarm_window');

  /// Verifica se a permissão USE_FULL_SCREEN_INTENT está concedida (Android 14+ / API 34+)
  Future<bool> canUseFullScreenIntent() async {
    if (!Platform.isAndroid) return true;
    try {
      final granted = await _alarmWindowChannel.invokeMethod<bool>(
        'canUseFullScreenIntent',
      );
      return granted ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Verifica o status real das permissões críticas do Android
  Future<SystemPermissionStatus> checkAllPermissions() async {
    final notifStatus = await Permission.notification.status;
    final exactCan = await NotificationService().canScheduleExact();
    final batteryStatus = await Permission.ignoreBatteryOptimizations.status;
    final fullScreenCan = await canUseFullScreenIntent();

    return SystemPermissionStatus(
      hasNotification: notifStatus.isGranted,
      hasExactAlarm: exactCan,
      hasBatteryOptimizationExemption: batteryStatus.isGranted,
      hasFullScreenIntent: fullScreenCan,
    );
  }

  /// Solicita permissão de notificações (Android 13+)
  Future<bool> requestNotificationPermission() async {
    final granted = await NotificationService().requestNotificationPermission();
    if (!granted) {
      final status = await Permission.notification.request();
      return status.isGranted;
    }
    return granted;
  }

  /// Solicita permissão para abrir em tela cheia sobre a tela de bloqueio (Android 14+)
  Future<bool> requestFullScreenIntentPermission() async {
    try {
      final granted =
          await NotificationService().requestFullScreenIntentPermission();
      if (granted) return true;
    } catch (_) {}

    if (Platform.isAndroid) {
      try {
        await _alarmWindowChannel.invokeMethod<bool>(
          'openFullScreenIntentSettings',
        );
      } catch (_) {}
    }
    return await canUseFullScreenIntent();
  }

  /// Redireciona o usuário para ativar 'Alarmes e Lembretes' no Android 12/13/14/15
  Future<void> requestExactAlarmPermission() async {
    bool openedSettings = false;
    try {
      final plugin = NotificationService().androidPlugin;
      if (plugin != null) {
        await plugin.requestExactAlarmsPermission();
        openedSettings = true;
      } else {
        await NotificationService().requestExactAlarmPermission();
        openedSettings = true;
      }
    } catch (_) {
      openedSettings = false;
    }

    if (!openedSettings && Platform.isAndroid) {
      try {
        const intent = AndroidIntent(
          action: 'android.settings.REQUEST_SCHEDULE_EXACT_ALARM',
          data: 'package:dev.vinicius.approutine',
        );
        await intent.launch();
      } catch (_) {
        try {
          const generalIntent = AndroidIntent(
            action: 'android.settings.APPLICATION_DETAILS_SETTINGS',
            data: 'package:dev.vinicius.approutine',
          );
          await generalIntent.launch();
        } catch (_) {}
      }
    }
  }

  /// Solicita isenção de otimização de bateria (Doze Mode / OEMs)
  Future<bool> requestBatteryOptimizationExemption() async {
    final status = await Permission.ignoreBatteryOptimizations.request();
    return status.isGranted;
  }

  /// Abre as configurações do sistema do aplicativo
  Future<bool> openSystemSettings() async {
    return await openAppSettings();
  }
}
