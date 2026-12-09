import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/widgets.dart';
import 'notification_service.dart';
import '../../features/routine/domain/routine_model.dart';

/// Callback legado mantido apenas por compatibilidade caso algum alarme antigo
/// ainda esteja registrado no AndroidAlarmManager antes da atualização.
@pragma('vm:entry-point')
void alarmDispatchCallback(int id) async {
  debugPrint('[AlarmManager] Callback legado ignorado (motor unificado ativo) para ID: $id');
}

/// Serviço de agendamento unificado (motor único via flutter_local_notifications / alarmClock).
/// Elimina disparos duplicados entre AndroidAlarmManager e NotificationService.
class AlarmSchedulerService {
  static final AlarmSchedulerService _instance = AlarmSchedulerService._internal();
  factory AlarmSchedulerService() => _instance;
  AlarmSchedulerService._internal();

  Future<void> initialize() async {
    try {
      await AndroidAlarmManager.initialize();
      debugPrint('[AlarmManager] Inicializado (limpeza de agendamentos legados disponível).');
    } catch (e) {
      debugPrint('[AlarmManager] Erro ao inicializar: $e');
    }
  }

  /// Agenda a rotina no motor único (`AndroidScheduleMode.alarmClock` para alarmes)
  /// e limpa eventual agendamento legado no `AndroidAlarmManager` para evitar duplicidade.
  Future<bool> scheduleExactAlarm({
    required RoutineModel routine,
    required DateTime targetTime,
  }) async {
    try {
      if (routine.id == null) return false;

      // Cancela eventual job legado no AndroidAlarmManager para impedir disparo duplo
      try {
        await AndroidAlarmManager.cancel(routine.id!);
      } catch (_) {}

      await NotificationService().scheduleRoutineNotification(routine);
      return true;
    } catch (e) {
      debugPrint('[AlarmManager] Falha ao agendar alarme: $e');
      return false;
    }
  }

  /// Cancela alarme agendado no sistema operacional
  Future<bool> cancelAlarm(int id) async {
    try {
      await NotificationService().cancelRoutine(id);
      try {
        await AndroidAlarmManager.cancel(id);
      } catch (_) {}
      return true;
    } catch (e) {
      debugPrint('[AlarmManager] Falha ao cancelar alarme $id: $e');
      return false;
    }
  }
}
