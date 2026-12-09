import 'package:flutter/foundation.dart';
import '../domain/routine_model.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/alarm_scheduler_service.dart';
import '../../../core/services/local_storage_service.dart';

abstract class RoutineRepository {
  Future<List<RoutineModel>> getRoutines();
  Future<RoutineModel> saveRoutine(RoutineModel routine);
  Future<void> deleteRoutine(int id);
  Future<void> toggleRoutineActive(int id, bool isActive);
  Future<void> toggleSkipNext(int id);
  Future<void> reloadFromStorage();
  Future<List<RoutineModel>> cleanExpiredOneShotRoutines();
}

class LocalRoutineRepository implements RoutineRepository {
  static final LocalRoutineRepository _instance = LocalRoutineRepository._internal();
  factory LocalRoutineRepository() => _instance;
  LocalRoutineRepository._internal();

  static const Set<int> _reservedIds = {9999, 99999, 777777, 888888};
  static const int _maxSafeId = 499999;

  final AlarmSchedulerService _alarmScheduler = AlarmSchedulerService();

  List<RoutineModel> _cachedRoutines = [];
  bool _isInitialized = false;
  Future<void>? _initFuture;

  Future<void> _ensureInitialized() {
    if (_isInitialized) return Future<void>.value();
    _initFuture ??= _initialize().whenComplete(() {
      _initFuture = null;
    });
    return _initFuture!;
  }

  Future<void> _initialize() async {
    final persisted = await LocalStorageService.loadRoutines();
    if (persisted != null) {
      _cachedRoutines = List.from(persisted);
      // Remove resquícios dos lembretes padrão antigos
      final beforeCount = _cachedRoutines.length;
      _cachedRoutines.removeWhere((r) =>
          (r.id == 1 && r.title == 'Tomar Creatina & Água') ||
          (r.id == 2 && r.title == 'Beber Água (Meta 2.5L)') ||
          (r.id == 3 && r.title == 'Consulta Odontológica'));
      if (_cachedRoutines.length != beforeCount &&
          !LocalStorageService.lastRoutinesLoadCorrupted) {
        await LocalStorageService.saveRoutines(_cachedRoutines);
      }
    } else {
      _cachedRoutines = [];
      if (!LocalStorageService.lastRoutinesLoadCorrupted) {
        await LocalStorageService.saveRoutines(_cachedRoutines);
      }
    }

    final expiredOnes = _cachedRoutines.where((r) => r.isOneShot && r.hasPassed).toList();
    for (final r in expiredOnes) {
      if (r.id != null) {
        _cachedRoutines.removeWhere((item) => item.id == r.id);
        await _alarmScheduler.cancelAlarm(r.id!);
        try {
          final supabase = SupabaseService();
          if (supabase.isAuthenticated && supabase.client != null) {
            await supabase.client!.from('rotinas').delete().eq('id', r.id!);
          }
        } catch (e) {
          debugPrint('[RoutineRepository] Erro ao deletar rotina expirada na nuvem: $e');
        }
      }
    }
    if (expiredOnes.isNotEmpty && !LocalStorageService.lastRoutinesLoadCorrupted) {
      await LocalStorageService.saveRoutines(_cachedRoutines);
    }
    _isInitialized = true;

    // Garante que todas as rotinas ativas estejam agendadas no sistema operacional
    for (final routine in _cachedRoutines) {
      if (routine.isActive && !routine.isCurrentlySkipped) {
        await _scheduleRoutineAlarm(routine);
      }
    }
  }

  /// Gera ID monotônico sem colisões com rotinas existentes nem IDs reservados de teste,
  /// mantendo-se dentro de `< 499999` para segurança 32-bit no AlarmManager.
  int _generateNextId() {
    final existingIds = _cachedRoutines
        .map((r) => r.id)
        .whereType<int>()
        .toSet();

    int maxId = 99;
    for (final id in existingIds) {
      if (id < _maxSafeId && id > maxId) {
        maxId = id;
      }
    }

    int candidate = maxId + 1;
    while (candidate < _maxSafeId &&
        (existingIds.contains(candidate) || _reservedIds.contains(candidate))) {
      candidate++;
    }

    if (candidate >= _maxSafeId) {
      candidate = 100;
      while (candidate < _maxSafeId &&
          (existingIds.contains(candidate) || _reservedIds.contains(candidate))) {
        candidate++;
      }
    }

    return candidate;
  }

  @override
  Future<List<RoutineModel>> getRoutines() async {
    await _ensureInitialized();
    return List.unmodifiable(_cachedRoutines);
  }

  @override
  Future<RoutineModel> saveRoutine(RoutineModel routine) async {
    await _ensureInitialized();

    final RoutineModel savedRoutine;
    if (routine.id != null) {
      savedRoutine = routine;
      final index = _cachedRoutines.indexWhere((r) => r.id == routine.id);
      if (index >= 0) {
        _cachedRoutines[index] = savedRoutine;
      } else {
        _cachedRoutines.add(savedRoutine);
      }
    } else {
      final nextId = _generateNextId();
      savedRoutine = routine.copyWith(id: nextId);
      _cachedRoutines.add(savedRoutine);
    }

    // Persistência em disco imediata ANTES de agendar no sistema operacional
    await LocalStorageService.saveRoutines(_cachedRoutines);

    // Se estiver ativa, agenda no AlarmManager com exactAllowWhileIdle
    if (savedRoutine.isActive && !savedRoutine.isCurrentlySkipped) {
      await _scheduleRoutineAlarm(savedRoutine);
    } else if (savedRoutine.id != null) {
      await _alarmScheduler.cancelAlarm(savedRoutine.id!);
    }

    return savedRoutine;
  }

  @override
  Future<void> deleteRoutine(int id) async {
    await _ensureInitialized();
    _cachedRoutines.removeWhere((r) => r.id == id);
    try {
      final supabase = SupabaseService();
      if (supabase.isAuthenticated && supabase.client != null) {
        await supabase.client!.from('rotinas').delete().eq('id', id);
      }
    } catch (e) {
      debugPrint('[RoutineRepository] Erro ao deletar rotina na nuvem: $e');
    }
    await _alarmScheduler.cancelAlarm(id);
    await LocalStorageService.saveRoutines(_cachedRoutines);
  }

  @override
  Future<void> toggleRoutineActive(int id, bool isActive) async {
    await _ensureInitialized();
    final index = _cachedRoutines.indexWhere((r) => r.id == id);
    if (index >= 0) {
      final updated = _cachedRoutines[index].copyWith(isActive: isActive);
      _cachedRoutines[index] = updated;

      if (isActive) {
        await _scheduleRoutineAlarm(updated);
      } else {
        await _alarmScheduler.cancelAlarm(id);
      }

      await LocalStorageService.saveRoutines(_cachedRoutines);
    }
  }

  @override
  Future<void> toggleSkipNext(int id) async {
    await _ensureInitialized();
    final index = _cachedRoutines.indexWhere((r) => r.id == id);
    if (index >= 0) {
      final routine = _cachedRoutines[index];
      final DateTime? newSkippedUntil;
      if (routine.isCurrentlySkipped) {
        newSkippedUntil = null; // Reativa o alarme normal
      } else {
        final next = routine.nextOccurrence;
        if (next != null) {
          // Pausa até 1 minuto após a ocorrência que seria disparada
          newSkippedUntil = next.add(const Duration(minutes: 1));
        } else {
          newSkippedUntil = DateTime.now().add(const Duration(days: 1));
        }
      }

      final updated = routine.copyWith(
        skippedUntil: newSkippedUntil,
        clearSkippedUntil: newSkippedUntil == null,
      );
      _cachedRoutines[index] = updated;

      if (updated.isActive) {
        if (!updated.isCurrentlySkipped) {
          await _scheduleRoutineAlarm(updated);
        } else {
          final nextAfterSkip = updated.nextOccurrence;
          if (nextAfterSkip != null) {
            await _alarmScheduler.scheduleExactAlarm(
              routine: updated,
              targetTime: nextAfterSkip,
            );
          } else if (updated.id != null) {
            await _alarmScheduler.cancelAlarm(updated.id!);
          }
        }
      }

      await LocalStorageService.saveRoutines(_cachedRoutines);
    }
  }

  @override
  Future<void> reloadFromStorage() async {
    final persisted = await LocalStorageService.loadRoutines();
    if (persisted != null) {
      _cachedRoutines = List.from(persisted);
      _cachedRoutines.removeWhere((r) =>
          (r.id == 1 && r.title == 'Tomar Creatina & Água') ||
          (r.id == 2 && r.title == 'Beber Água (Meta 2.5L)') ||
          (r.id == 3 && r.title == 'Consulta Odontológica'));
      _isInitialized = true;
      await rescheduleAllActiveRoutines();
    }
  }

  /// Reagenda todas as rotinas ativas no sistema operacional (ex.: após alterar duração de soneca)
  Future<void> rescheduleAllActiveRoutines() async {
    await _ensureInitialized();
    for (final routine in _cachedRoutines) {
      if (routine.isActive && !routine.isCurrentlySkipped) {
        await _scheduleRoutineAlarm(routine);
      } else if (routine.id != null) {
        await _alarmScheduler.cancelAlarm(routine.id!);
      }
    }
  }

  @override
  Future<List<RoutineModel>> cleanExpiredOneShotRoutines() async {
    await _ensureInitialized();
    final expired = _cachedRoutines.where((r) => r.isOneShot && r.hasPassed).toList();
    if (expired.isEmpty) return [];

    for (final r in expired) {
      if (r.id != null) {
        await deleteRoutine(r.id!);
      }
    }
    return expired;
  }

  Future<void> _scheduleRoutineAlarm(RoutineModel routine) async {
    if (routine.id == null) return;

    DateTime? targetTime = routine.nextOccurrence;
    if (targetTime == null) {
      if (routine.type == RoutineType.punctual) {
        await _alarmScheduler.cancelAlarm(routine.id!);
        return;
      }
      final now = DateTime.now();
      targetTime = DateTime(now.year, now.month, now.day, routine.hour, routine.minute);
      if (targetTime.isBefore(now)) {
        targetTime = DateTime(now.year, now.month, now.day + 1, routine.hour, routine.minute);
      }
    }

    await _alarmScheduler.scheduleExactAlarm(
      routine: routine,
      targetTime: targetTime,
    );
  }
}
