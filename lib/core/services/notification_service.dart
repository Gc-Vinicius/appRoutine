import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../constants/app_constants.dart';
import 'local_storage_service.dart';
import '../../main.dart';
import '../../features/routine/domain/routine_model.dart';
import '../../features/routine/presentation/screens/alarm_ringing_screen.dart';
import '../../features/routine/data/routine_repository.dart';

/// Payload JSON estruturado para notificações e ações de alarme/soneca.
/// Mantém compatibilidade com payloads legados em texto simples.
class AlarmNotificationPayload {
  final int routineId;
  final String title;
  final String body;
  final bool isAlarm;
  final bool isOneShot;
  final int snoozeCount;
  final bool isSnooze;

  const AlarmNotificationPayload({
    required this.routineId,
    required this.title,
    this.body = '',
    this.isAlarm = true,
    this.isOneShot = false,
    this.snoozeCount = 0,
    this.isSnooze = false,
  });

  String toJsonString() => jsonEncode({
        'routineId': routineId,
        'title': title,
        'body': body,
        'isAlarm': isAlarm,
        'isOneShot': isOneShot,
        'snoozeCount': snoozeCount,
        'isSnooze': isSnooze,
      });

  static AlarmNotificationPayload? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final routineId = (decoded['routineId'] as num?)?.toInt();
        if (routineId == null) return null;
        return AlarmNotificationPayload(
          routineId: routineId,
          title: (decoded['title'] as String?) ?? 'Hora da Rotina!',
          body: (decoded['body'] as String?) ?? '',
          isAlarm: (decoded['isAlarm'] as bool?) ?? true,
          isOneShot: (decoded['isOneShot'] as bool?) ?? false,
          snoozeCount: (decoded['snoozeCount'] as num?)?.toInt() ?? 0,
          isSnooze: (decoded['isSnooze'] as bool?) ?? false,
        );
      }
    } catch (_) {
      // Payload legado em texto simples
    }
    return null;
  }
}

/// Handler executado em isolate de background quando o usuário toca em ações da notificação
/// (ex.: "Concluir ✓" ou "Soneca") com o aplicativo fechado ou em segundo plano.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await NotificationService().handleBackgroundAction(response);
  } catch (e) {
    debugPrint('[NotificationService] Erro em notificationTapBackground: $e');
  }
}

/// Serviço responsável por emitir e agendar notificações locais nativas com motor único.
/// O app ponte do smartwatch (Haylou Fun) intercepta as notificações de lembrete via BLE.
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const int _snoozeIdOffset = 500000;
  static const int _maxPeriodicSlots = 48;
  static const int _flagInsistent = 4; // android.app.Notification.FLAG_INSISTENT

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  bool _isInitialized = false;
  static bool isAlarmScreenOpen = false;

  AndroidFlutterLocalNotificationsPlugin? get androidPlugin =>
      _notificationsPlugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  static int snoozeNotificationId(int routineId) => _snoozeIdOffset + routineId;

  Future<void> initialize() async {
    if (_isInitialized) return;

    tz.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      debugPrint('[NotificationService] Falha ao obter fuso horário real: $e');
      try {
        tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
      } catch (_) {}
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    await _createHighPriorityChannel();
    _isInitialized = true;

    // Trata inicialização via cold start (quando app é acordado fechado pela notificação/fullScreenIntent)
    _checkLaunchNotificationDetails();
  }

  Future<void> _checkLaunchNotificationDetails() async {
    try {
      final launchDetails =
          await _notificationsPlugin.getNotificationAppLaunchDetails();
      if (launchDetails != null &&
          launchDetails.didNotificationLaunchApp &&
          launchDetails.notificationResponse != null) {
        // Aguarda a montagem do appNavigatorKey na árvore de widgets
        for (int i = 0; i < 15; i++) {
          if (appNavigatorKey.currentState != null) {
            await _handleNotificationResponse(
              launchDetails.notificationResponse!,
            );
            break;
          }
          await Future.delayed(const Duration(milliseconds: 150));
        }
      }
    } catch (e) {
      debugPrint('[NotificationService] _checkLaunchNotificationDetails: $e');
    }
  }

  /// Resolve a rotina real a partir do payload JSON estruturado ou, em fallback, do ID.
  Future<RoutineModel?> _resolveRoutine({
    int? notificationId,
    AlarmNotificationPayload? parsedPayload,
  }) async {
    final routines = await LocalStorageService.loadRoutines();
    if (routines == null || routines.isEmpty) return null;

    if (parsedPayload != null) {
      for (final r in routines) {
        if (r.id == parsedPayload.routineId) return r;
      }
    }

    if (notificationId != null) {
      for (final r in routines) {
        if (r.id == notificationId) return r;
      }
      if (notificationId >= _snoozeIdOffset) {
        final baseId = notificationId - _snoozeIdOffset;
        for (final r in routines) {
          if (r.id == baseId) return r;
        }
      }
      for (final r in routines) {
        if (r.id != null &&
            (notificationId ~/ 10 == r.id || notificationId ~/ 100 == r.id)) {
          return r;
        }
      }
    }

    return null;
  }

  /// Processa ações de notificação ("Concluir ✓" e "Soneca") sem depender da UI (background isolate).
  Future<void> handleBackgroundAction(NotificationResponse response) async {
    await initialize();
    final parsed = AlarmNotificationPayload.tryParse(response.payload);

    if (response.actionId == 'action_done') {
      final target = await _resolveRoutine(
        notificationId: response.id,
        parsedPayload: parsed,
      );
      final targetId = target?.id ?? parsed?.routineId;
      if (targetId != null) {
        await LocalStorageService.markCheckinCompletedToday(targetId);
        if ((target?.isOneShot ?? parsed?.isOneShot ?? false)) {
          await LocalRoutineRepository().deleteRoutine(targetId);
        }
      }
      if (response.id != null) {
        await cancelActiveNotification(response.id);
      }
    } else if (response.actionId == 'action_snooze' ||
        response.actionId == 'action_snooze_10') {
      final target = await _resolveRoutine(
        notificationId: response.id,
        parsedPayload: parsed,
      );
      final settings = await LocalStorageService.loadAlarmSettings();
      final currentSnoozeCount = parsed?.snoozeCount ?? 0;
      if (currentSnoozeCount >= settings.maxSnoozeCount) return;

      final routineId = target?.id ?? parsed?.routineId ?? response.id ?? 9999;
      final title = target?.title ?? parsed?.title ?? response.payload ?? 'Alarme em Soneca';
      final body = target?.body ??
          (parsed != null && parsed.body.isNotEmpty
              ? parsed.body
              : 'Soneca ativada (+${settings.snoozeDurationMinutes} min)');
      final isAlarm = target?.isAlarm ?? parsed?.isAlarm ?? true;

      await snoozeRoutine(
        id: routineId,
        title: title,
        body: body,
        minutes: settings.snoozeDurationMinutes,
        isAlarm: isAlarm,
        snoozeCount: currentSnoozeCount + 1,
      );
      if (response.id != null) {
        await cancelActiveNotification(response.id);
      }
    }
  }

  Future<void> _handleNotificationResponse(NotificationResponse response) async {
    if (response.actionId == 'action_done' ||
        response.actionId == 'action_snooze' ||
        response.actionId == 'action_snooze_10') {
      await handleBackgroundAction(response);
      return;
    }

    // Usuário tocou na notificação principal ou SO disparou o fullScreenIntent
    final parsed = AlarmNotificationPayload.tryParse(response.payload);
    final target = await _resolveRoutine(
      notificationId: response.id,
      parsedPayload: parsed,
    );

    if (target != null && target.isOneShot && !target.isAlarm && target.id != null) {
      await LocalRoutineRepository().deleteRoutine(target.id!);
    }

    await openAlarmScreenForId(
      response.id,
      payload: response.payload,
      explicitRoutine: target,
    );
  }

  /// Abre a tela imersiva de alarme tocando caso seja um alarme e ainda não esteja aberta
  Future<void> openAlarmScreenForId(
    int? notificationId, {
    String? payload,
    RoutineModel? explicitRoutine,
    int? snoozeCountOverride,
  }) async {
    if (isAlarmScreenOpen) return;

    final nav = appNavigatorKey.currentState;
    if (nav == null) return;

    final parsed = AlarmNotificationPayload.tryParse(payload);
    final int snoozeCount = snoozeCountOverride ?? parsed?.snoozeCount ?? 0;

    RoutineModel? target = explicitRoutine;
    target ??= await _resolveRoutine(
      notificationId: notificationId,
      parsedPayload: parsed,
    );

    target ??= RoutineModel(
      id: parsed?.routineId ?? notificationId ?? 9999,
      title: parsed?.title ?? payload ?? 'Hora da Rotina!',
      body: (parsed != null && parsed.body.isNotEmpty)
          ? parsed.body
          : 'Alarme disparado no seu celular.',
      type: RoutineType.recurring,
      category: RoutineCategory.general,
      hour: DateTime.now().hour,
      minute: DateTime.now().minute,
      isAlarm: parsed?.isAlarm ?? true,
      isOneShot: parsed?.isOneShot ?? false,
      isActive: true,
      createdAt: DateTime.now(),
    );

    // Somente alarmes abrem a tela cheia de despertar. Lembretes apenas abrem o app.
    if (target.isAlarm) {
      isAlarmScreenOpen = true;
      nav.push(
        MaterialPageRoute(
          builder: (_) => AlarmRingingScreen(
            routine: target!,
            snoozeCount: snoozeCount,
            notificationId: notificationId,
          ),
        ),
      ).then((_) {
        isAlarmScreenOpen = false;
      });
    }
  }

  /// Cancela uma notificação ativa específica na bandeja do sistema
  Future<void> cancelActiveNotification(int? notificationId) async {
    if (notificationId == null) return;
    try {
      await _notificationsPlugin.cancel(notificationId);
    } catch (_) {}
  }

  /// Checa se o sistema operacional autorizou agendamento de alarmes exatos
  Future<bool> canScheduleExact() async {
    try {
      final plugin = androidPlugin;
      if (plugin == null) return false;
      return await plugin.canScheduleExactNotifications() ?? false;
    } catch (e) {
      debugPrint('[NotificationService] canScheduleExact: $e');
      return false;
    }
  }

  /// Redireciona para o painel nativo do Android para ativar 'Alarmes e Lembretes'
  Future<void> requestExactAlarmPermission() async {
    try {
      final plugin = androidPlugin;
      if (plugin != null) {
        await plugin.requestExactAlarmsPermission();
      }
    } catch (e) {
      debugPrint('[NotificationService] requestExactAlarmPermission: $e');
    }
  }

  /// Solicita permissão de notificações nativas (Android 13+)
  Future<bool> requestNotificationPermission() async {
    try {
      final plugin = androidPlugin;
      if (plugin != null) {
        final granted = await plugin.requestNotificationsPermission();
        return granted ?? false;
      }
    } catch (e) {
      debugPrint('[NotificationService] requestNotificationPermission: $e');
    }
    return false;
  }

  /// Solicita permissão nativa de tela cheia / sobreposição ao bloquear (Android 14+)
  Future<bool> requestFullScreenIntentPermission() async {
    try {
      final plugin = androidPlugin;
      if (plugin != null) {
        final granted = await plugin.requestFullScreenIntentPermission();
        return granted ?? false;
      }
    } catch (e) {
      debugPrint('[NotificationService] requestFullScreenIntentPermission: $e');
    }
    return false;
  }

  /// Cria os canais nativos: Alarmes v2 (USAGE_ALARM + máxima prioridade) e Lembretes (discreto para smartwatch)
  Future<void> _createHighPriorityChannel() async {
    const alarmChannel = AndroidNotificationChannel(
      AppConstants.alarmChannelId,
      AppConstants.alarmChannelName,
      description: AppConstants.alarmChannelDescription,
      importance: Importance.max,
      playSound: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      enableVibration: true,
      showBadge: true,
    );

    const reminderChannel = AndroidNotificationChannel(
      AppConstants.reminderChannelId,
      AppConstants.reminderChannelName,
      description: AppConstants.reminderChannelDescription,
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );

    const legacyChannel = AndroidNotificationChannel(
      AppConstants.notificationChannelId,
      AppConstants.notificationChannelName,
      description: AppConstants.notificationChannelDescription,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );

    await androidPlugin?.createNotificationChannel(alarmChannel);
    await androidPlugin?.createNotificationChannel(reminderChannel);
    await androidPlugin?.createNotificationChannel(legacyChannel);
  }

  NotificationDetails _buildNotificationDetails(
    String title, {
    bool isAlarm = true,
    bool allowSnooze = true,
    int snoozeMinutes = 10,
  }) {
    if (isAlarm) {
      return NotificationDetails(
        android: AndroidNotificationDetails(
          AppConstants.alarmChannelId,
          AppConstants.alarmChannelName,
          channelDescription: AppConstants.alarmChannelDescription,
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          additionalFlags: Int32List.fromList(<int>[_flagInsistent]),
          enableVibration: true,
          ticker: title,
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
          fullScreenIntent: true,
          actions: <AndroidNotificationAction>[
            const AndroidNotificationAction(
              'action_done',
              'Concluir ✓',
              showsUserInterface: false,
              cancelNotification: true,
            ),
            if (allowSnooze)
              AndroidNotificationAction(
                'action_snooze',
                'Soneca (+${snoozeMinutes}m)',
                showsUserInterface: false,
                cancelNotification: true,
              ),
          ],
        ),
      );
    } else {
      // Lembrete: formato otimizado para o relógio BLE e notificação heads-up limpa
      return NotificationDetails(
        android: AndroidNotificationDetails(
          AppConstants.reminderChannelId,
          AppConstants.reminderChannelName,
          channelDescription: AppConstants.reminderChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          ticker: title,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.public,
          fullScreenIntent: false,
          actions: const <AndroidNotificationAction>[
            AndroidNotificationAction(
              'action_done',
              'Concluir ✓',
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
      );
    }
  }

  AndroidScheduleMode _resolveScheduleMode({
    required bool isAlarm,
    required bool canExact,
  }) {
    if (!canExact) return AndroidScheduleMode.inexactAllowWhileIdle;
    return isAlarm
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.exactAllowWhileIdle;
  }

  /// Dispara um alarme ou lembrete de soneca (+X minutos ou horário explícito)
  Future<void> snoozeRoutine({
    required int id,
    required String title,
    required String body,
    int minutes = 10,
    bool isAlarm = true,
    int snoozeCount = 1,
    DateTime? scheduledAt,
  }) async {
    await initialize();
    final settings = await LocalStorageService.loadAlarmSettings();
    final canExact = await canScheduleExact();
    final scheduleMode = _resolveScheduleMode(
      isAlarm: isAlarm,
      canExact: canExact,
    );

    final tz.TZDateTime snoozeTime;
    if (scheduledAt != null) {
      snoozeTime = tz.TZDateTime.from(scheduledAt, tz.local);
    } else {
      snoozeTime = tz.TZDateTime.now(tz.local).add(Duration(minutes: minutes));
    }

    final payload = AlarmNotificationPayload(
      routineId: id,
      title: title,
      body: body,
      isAlarm: isAlarm,
      snoozeCount: snoozeCount,
      isSnooze: true,
    ).toJsonString();

    final allowFurtherSnooze = isAlarm && snoozeCount < settings.maxSnoozeCount;

    await _notificationsPlugin.zonedSchedule(
      snoozeNotificationId(id),
      isAlarm ? '[Soneca] $title' : title,
      body,
      snoozeTime,
      _buildNotificationDetails(
        title,
        isAlarm: isAlarm,
        allowSnooze: allowFurtherSnooze,
        snoozeMinutes: settings.snoozeDurationMinutes,
      ),
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
    );
  }

  /// Dispara notificação local nativa imediata
  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    bool isAlarm = true,
    bool isOneShot = false,
    int snoozeCount = 0,
  }) async {
    await initialize();
    final settings = await LocalStorageService.loadAlarmSettings();
    final payload = AlarmNotificationPayload(
      routineId: id,
      title: title,
      body: body,
      isAlarm: isAlarm,
      isOneShot: isOneShot,
      snoozeCount: snoozeCount,
    ).toJsonString();

    await _notificationsPlugin.show(
      id,
      title,
      body,
      _buildNotificationDetails(
        title,
        isAlarm: isAlarm,
        allowSnooze: isAlarm && snoozeCount < settings.maxSnoozeCount,
        snoozeMinutes: settings.snoozeDurationMinutes,
      ),
      payload: payload,
    );
  }

  /// Agenda alarme/lembrete no motor único (alarmClock para alarmes, respeitando skippedUntil e periódicos reais)
  Future<void> scheduleRoutineNotification(RoutineModel routine) async {
    if (routine.id == null || !routine.isActive) return;
    await initialize();

    final now = DateTime.now();
    final tzNow = tz.TZDateTime.now(tz.local);
    final settings = await LocalStorageService.loadAlarmSettings();
    final details = _buildNotificationDetails(
      routine.title,
      isAlarm: routine.isAlarm,
      allowSnooze: routine.isAlarm,
      snoozeMinutes: settings.snoozeDurationMinutes,
    );
    final payload = AlarmNotificationPayload(
      routineId: routine.id!,
      title: routine.title,
      body: routine.body,
      isAlarm: routine.isAlarm,
      isOneShot: routine.isOneShot,
      snoozeCount: 0,
    ).toJsonString();

    final canExact = await canScheduleExact();
    final scheduleMode = _resolveScheduleMode(
      isAlarm: routine.isAlarm,
      canExact: canExact,
    );

    // Limpar agendamentos anteriores do mesmo ID
    await cancelRoutine(routine.id!);

    final tz.TZDateTime? skippedUntilTz =
        routine.isCurrentlySkipped && routine.skippedUntil != null
            ? tz.TZDateTime.from(routine.skippedUntil!, tz.local)
            : null;

    Future<void> scheduleWithMode(AndroidScheduleMode mode) async {
      if (routine.type == RoutineType.punctual) {
        DateTime target = routine.punctualDate ??
            DateTime(now.year, now.month, now.day, routine.hour, routine.minute);
        target = DateTime(
          target.year,
          target.month,
          target.day,
          routine.hour,
          routine.minute,
        );

        if (target.isAfter(now)) {
          final tzTarget = tz.TZDateTime(
            tz.local,
            target.year,
            target.month,
            target.day,
            routine.hour,
            routine.minute,
          );
          if (skippedUntilTz != null && !tzTarget.isAfter(skippedUntilTz)) {
            return;
          }
          await _notificationsPlugin.zonedSchedule(
            routine.id!,
            routine.title,
            routine.body,
            tzTarget,
            details,
            androidScheduleMode: mode,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: payload,
          );
        }
      } else if (routine.type == RoutineType.recurring) {
        if (routine.weekdays.isEmpty) return;

        for (final weekday in routine.weekdays) {
          final subId = (routine.id! * 10) + weekday;
          tz.TZDateTime tzTarget =
              _nextInstanceOfDay(weekday, routine.hour, routine.minute);
          while (skippedUntilTz != null && !tzTarget.isAfter(skippedUntilTz)) {
            tzTarget = tzTarget.add(const Duration(days: 7));
          }

          await _notificationsPlugin.zonedSchedule(
            subId,
            routine.title,
            routine.body,
            tzTarget,
            details,
            androidScheduleMode: mode,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            payload: payload,
          );
        }
      } else if (routine.type == RoutineType.periodic) {
        final interval =
            (routine.intervalMinutes != null && routine.intervalMinutes! > 0)
                ? routine.intervalMinutes!
                : 120;
        final startH = (routine.windowStartHour ?? 8).clamp(0, 23);
        final endH = (routine.windowEndHour ?? 20).clamp(startH, 23);

        tz.TZDateTime slotTime = tz.TZDateTime(
          tz.local,
          tzNow.year,
          tzNow.month,
          tzNow.day,
          startH,
          0,
        );
        final tz.TZDateTime endSlot = tz.TZDateTime(
          tz.local,
          tzNow.year,
          tzNow.month,
          tzNow.day,
          endH,
          0,
        );

        int slotIndex = 0;
        while (!slotTime.isAfter(endSlot) && slotIndex < _maxPeriodicSlots) {
          final subId = (routine.id! * 100) + slotIndex;
          tz.TZDateTime target = slotTime;
          while (!target.isAfter(tzNow) ||
              (skippedUntilTz != null && !target.isAfter(skippedUntilTz))) {
            target = target.add(const Duration(days: 1));
          }

          await _notificationsPlugin.zonedSchedule(
            subId,
            routine.title,
            routine.body,
            target,
            details,
            androidScheduleMode: mode,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            matchDateTimeComponents: DateTimeComponents.time,
            payload: payload,
          );

          slotIndex++;
          slotTime = slotTime.add(Duration(minutes: interval));
        }
      }
    }

    try {
      await scheduleWithMode(scheduleMode);
    } catch (e) {
      debugPrint(
        '[NotificationService] Falha no agendamento ($scheduleMode): $e. Tentando fallback inexato...',
      );
      if (scheduleMode != AndroidScheduleMode.inexactAllowWhileIdle) {
        try {
          await scheduleWithMode(AndroidScheduleMode.inexactAllowWhileIdle);
        } catch (fallbackErr) {
          debugPrint('[NotificationService] Fallback inexato falhou: $fallbackErr');
        }
      }
    }
  }

  tz.TZDateTime _nextInstanceOfDay(int targetWeekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    while (scheduledDate.weekday != targetWeekday ||
        !scheduledDate.isAfter(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    return scheduledDate;
  }

  /// Cancela a rotina, eventual soneca pendente e todas as instâncias associadas
  Future<void> cancelRoutine(int id) async {
    await _notificationsPlugin.cancel(id);
    await _notificationsPlugin.cancel(snoozeNotificationId(id));
    for (int day = 1; day <= 7; day++) {
      await _notificationsPlugin.cancel((id * 10) + day);
    }
    for (int slot = 0; slot < _maxPeriodicSlots; slot++) {
      await _notificationsPlugin.cancel((id * 100) + slot);
    }
  }

  /// Dispara alarme de teste agendado (ex: daqui a 10 segundos) com tela bloqueada
  Future<void> testScheduledNotificationInSeconds({int seconds = 10}) async {
    await initialize();
    final canExact = await canScheduleExact();
    final scheduleMode = _resolveScheduleMode(isAlarm: true, canExact: canExact);

    final targetTime = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
    final payload = const AlarmNotificationPayload(
      routineId: 888888,
      title: 'Teste Agendado (10s)',
      body: 'O sistema operacional acordou e disparou o alarme!',
      isAlarm: true,
    ).toJsonString();

    await _notificationsPlugin.zonedSchedule(
      888888,
      'Teste Agendado (10s)',
      'O sistema operacional acordou e disparou o alarme!',
      targetTime,
      _buildNotificationDetails(
        'Teste Agendado',
        isAlarm: true,
        allowSnooze: false,
      ),
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
    );
  }

  /// Dispara notificação de teste imediato no canal de Lembrete (smartwatch Haylou Solar Neo)
  Future<void> testWatchNotification() async {
    await showNotification(
      id: 99999,
      title: 'Teste: Haylou Solar Neo',
      body: 'Seu relogio esta conectado e pronto para vibrar nos lembretes.',
      isAlarm: false,
    );
  }

  /// Agenda notificação de fim de Temporizador no canal de Lembrete (não abre tela de alarme)
  Future<void> scheduleTimerNotification(DateTime targetEndTime) async {
    await initialize();
    final now = DateTime.now();
    if (!targetEndTime.isAfter(now)) return;

    final canExact = await canScheduleExact();
    final scheduleMode = _resolveScheduleMode(isAlarm: false, canExact: canExact);
    final tzTarget = tz.TZDateTime.from(targetEndTime, tz.local);

    await _notificationsPlugin.cancel(777777);
    await _notificationsPlugin.zonedSchedule(
      777777,
      'Tempo Esgotado!',
      'Seu temporizador no appRoutine foi concluido.',
      tzTarget,
      _buildNotificationDetails(
        'Tempo Esgotado!',
        isAlarm: false,
        allowSnooze: false,
      ),
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: const AlarmNotificationPayload(
        routineId: 777777,
        title: 'Tempo Esgotado!',
        body: 'Seu temporizador no appRoutine foi concluido.',
        isAlarm: false,
      ).toJsonString(),
    );
  }

  /// Cancela notificação agendada de fim de Temporizador
  Future<void> cancelTimerNotification() async {
    try {
      await _notificationsPlugin.cancel(777777);
    } catch (_) {}
  }

  /// Retorna lista de agendamentos pendentes ativos no sistema operacional
  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    await initialize();
    return await _notificationsPlugin.pendingNotificationRequests();
  }

  Future<void> cancelNotification(int id) async {
    await cancelRoutine(id);
  }
}
