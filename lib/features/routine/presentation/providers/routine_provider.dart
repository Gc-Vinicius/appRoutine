import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/routine_repository.dart';
import '../../domain/alarm_settings_model.dart';
import '../../domain/calendar_schedule_calculator.dart';
import '../../domain/category_item.dart';
import '../../domain/habit_checkin_model.dart';
import '../../domain/routine_model.dart';
import '../../../../core/services/local_storage_service.dart';
import '../../../../core/services/permission_service.dart';
import '../../../social/data/social_service.dart';

final routineRepositoryProvider = Provider<RoutineRepository>((ref) {
  return LocalRoutineRepository();
});

class RoutineListNotifier extends StateNotifier<List<RoutineModel>> {
  final RoutineRepository _repository;

  RoutineListNotifier(this._repository) : super([]) {
    loadRoutines();
  }

  Future<void> loadRoutines() async {
    final routines = await _repository.getRoutines();
    if (!mounted) return;
    state = routines;
  }

  Future<void> addOrUpdateRoutine(RoutineModel routine) async {
    await _repository.saveRoutine(routine);
    if (!mounted) return;
    await loadRoutines();
  }

  Future<void> deleteRoutine(int id) async {
    await _repository.deleteRoutine(id);
    if (!mounted) return;
    await loadRoutines();
  }

  Future<void> toggleActive(int id, bool isActive) async {
    await _repository.toggleRoutineActive(id, isActive);
    if (!mounted) return;
    await loadRoutines();
  }

  Future<void> toggleSkipNext(int id) async {
    await _repository.toggleSkipNext(id);
    if (!mounted) return;
    await loadRoutines();
  }

  Future<List<RoutineModel>> cleanExpiredOneShotRoutines() async {
    final deleted = await _repository.cleanExpiredOneShotRoutines();
    if (!mounted) return deleted;
    if (deleted.isNotEmpty) {
      await loadRoutines();
    }
    return deleted;
  }

  Future<void> reloadFromStorage() async {
    await _repository.reloadFromStorage();
    if (!mounted) return;
    await loadRoutines();
  }
}

final routineListProvider = StateNotifierProvider<RoutineListNotifier, List<RoutineModel>>((ref) {
  final repo = ref.watch(routineRepositoryProvider);
  return RoutineListNotifier(repo);
});

// Provedor de Check-ins e Histórico de Hábitos
class HabitCheckinNotifier extends StateNotifier<List<HabitCheckinModel>> {
  HabitCheckinNotifier() : super([]) {
    loadCheckins();
  }

  Future<void> loadCheckins() async {
    final list = await LocalStorageService.loadCheckins();
    if (!mounted) return;
    state = list;
  }

  Future<bool> toggleCheckinForDate(int routineId, DateTime date) async {
    final today = CalendarScheduleCalculator.normalizeDate(DateTime.now());
    final normalizedDate = CalendarScheduleCalculator.normalizeDate(date);
    if (normalizedDate.isAfter(today)) {
      return false;
    }
    final isDone = await LocalStorageService.toggleCheckinForDate(
      routineId,
      normalizedDate,
    );
    if (!mounted) return isDone;
    await loadCheckins();
    SocialService().syncMyStreaks(
      currentStreak: getOverallCurrentStreak(),
      bestStreak: getOverallRecordStreak(),
    );
    return isDone;
  }

  Future<bool> toggleCheckinToday(int routineId) =>
      toggleCheckinForDate(routineId, DateTime.now());

  Future<bool> markCheckinCompletedToday(int routineId) async {
    final isDone = await LocalStorageService.markCheckinCompletedToday(routineId);
    if (!mounted) return isDone;
    await loadCheckins();
    SocialService().syncMyStreaks(
      currentStreak: getOverallCurrentStreak(),
      bestStreak: getOverallRecordStreak(),
    );
    return isDone;
  }

  bool isCompletedOnDate(int routineId, DateTime date) {
    final targetKey = CalendarScheduleCalculator.dateKey(date);
    return state.any(
      (c) => c.routineId == routineId && c.dateKey == targetKey && c.isCompleted,
    );
  }

  bool isCompletedToday(int routineId) =>
      isCompletedOnDate(routineId, DateTime.now());

  HabitComplianceSummary getSummary(int routineId) {
    return HabitComplianceSummary.fromCheckins(
      routineId: routineId,
      checkins: state,
    );
  }

  /// Retorna a sequência (streak) atual de dias consecutivos com hábitos concluídos
  int getOverallCurrentStreak() {
    if (state.isEmpty) return 0;

    final completedDates = state
        .where((c) => c.isCompleted)
        .map((c) => DateTime(c.date.year, c.date.month, c.date.day))
        .toSet()
        .toList();

    if (completedDates.isEmpty) return 0;
    completedDates.sort();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);

    final dateSet = completedDates.toSet();

    DateTime checkDate;
    if (dateSet.contains(today)) {
      checkDate = today;
    } else if (dateSet.contains(yesterday)) {
      checkDate = yesterday;
    } else {
      return 0;
    }

    int streak = 0;
    while (dateSet.contains(checkDate)) {
      streak++;
      checkDate = DateTime(checkDate.year, checkDate.month, checkDate.day - 1);
    }

    return streak;
  }

  /// Retorna o maior recorde histórico de dias consecutivos com hábitos concluídos
  int getOverallRecordStreak() {
    if (state.isEmpty) return 0;

    final completedDates = state
        .where((c) => c.isCompleted)
        .map((c) => DateTime(c.date.year, c.date.month, c.date.day))
        .toSet()
        .toList();

    if (completedDates.isEmpty) return 0;
    completedDates.sort();

    int maxStreak = 1;
    int currentStreak = 1;

    for (int i = 1; i < completedDates.length; i++) {
      final prev = completedDates[i - 1];
      final curr = completedDates[i];
      final dayDiff = DateTime.utc(curr.year, curr.month, curr.day)
          .difference(DateTime.utc(prev.year, prev.month, prev.day))
          .inDays;
      if (dayDiff == 1) {
        currentStreak++;
        if (currentStreak > maxStreak) {
          maxStreak = currentStreak;
        }
      } else if (dayDiff > 1) {
        currentStreak = 1;
      }
    }

    final current = getOverallCurrentStreak();
    return maxStreak > current ? maxStreak : current;
  }
}

final habitCheckinProvider = StateNotifierProvider<HabitCheckinNotifier, List<HabitCheckinModel>>((ref) {
  return HabitCheckinNotifier();
});

// Provedor de Histórico Diário de Tempo Foco ('YYYY-MM-DD' -> segundos)
class FocusTimeHistoryNotifier extends StateNotifier<Map<String, int>> {
  FocusTimeHistoryNotifier() : super(const {}) {
    loadHistory();
  }

  Future<void> loadHistory() async {
    final history = await LocalStorageService.loadAllFocusSeconds();
    if (!mounted) return;
    state = history;
  }

  void setSecondsForDate(DateTime date, int seconds) {
    final key = CalendarScheduleCalculator.dateKey(date);
    state = {
      ...state,
      key: seconds,
    };
  }

  int getSecondsForDate(DateTime date) {
    final key = CalendarScheduleCalculator.dateKey(date);
    return state[key] ?? 0;
  }
}

final focusTimeHistoryProvider =
    StateNotifierProvider<FocusTimeHistoryNotifier, Map<String, int>>((ref) {
  return FocusTimeHistoryNotifier();
});

// Provedor de Tempo Foco Diário
class FocusTimeNotifier extends StateNotifier<int> {
  final Ref? _ref;

  FocusTimeNotifier([this._ref]) : super(0) {
    loadTodayFocus();
  }

  Future<void> loadTodayFocus() async {
    final seconds = await LocalStorageService.loadTodayFocusSeconds();
    if (!mounted) return;
    state = seconds;
  }

  Future<void> addSeconds(int seconds) async {
    final updated = await LocalStorageService.addFocusSecondsToday(seconds);
    if (!mounted) return;
    state = updated;
    _ref?.read(focusTimeHistoryProvider.notifier).setSecondsForDate(
          DateTime.now(),
          updated,
        );
  }
}

final focusTimeTodayProvider = StateNotifierProvider<FocusTimeNotifier, int>((ref) {
  return FocusTimeNotifier(ref);
});

// Provedor de Categorias Customizadas com Emojis
class CategoryListNotifier extends StateNotifier<List<CategoryItem>> {
  CategoryListNotifier() : super(CategoryItem.defaultCategories) {
    loadCategories();
  }

  Future<void> loadCategories() async {
    final list = await LocalStorageService.loadCategories();
    if (!mounted) return;
    state = list;
  }

  Future<void> addCategory(String name, String emoji) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    final lowerName = cleanName.toLowerCase();
    if (state.any((c) => c.name.trim().toLowerCase() == lowerName)) {
      return;
    }
    final newCat = CategoryItem(
      id: 'cat_${DateTime.now().millisecondsSinceEpoch}',
      name: cleanName,
      emoji: emoji.trim().isEmpty ? '🏷️' : emoji.trim(),
      isDefault: false,
    );
    final updated = [...state, newCat];
    state = updated;
    await LocalStorageService.saveCategories(updated);
  }

  Future<void> addCustomCategory(String name, String emoji) => addCategory(name, emoji);

  Future<void> deleteCategory(String id) async {
    final updated = state.where((c) => c.id != id || c.isDefault).toList();
    state = updated;
    await LocalStorageService.saveCategories(updated);
  }
}

final categoryListProvider = StateNotifierProvider<CategoryListNotifier, List<CategoryItem>>((ref) {
  return CategoryListNotifier();
});

// Provedor de Configurações de Despertar e Soneca
class AlarmSettingsNotifier extends StateNotifier<AlarmSettingsModel> {
  AlarmSettingsNotifier() : super(const AlarmSettingsModel()) {
    loadSettings();
  }

  Future<void> loadSettings() async {
    final settings = await LocalStorageService.loadAlarmSettings();
    if (!mounted) return;
    state = settings;
  }

  Future<void> updateSnoozeDuration(int minutes) async {
    final updated = state.copyWith(snoozeDurationMinutes: minutes);
    state = updated;
    await LocalStorageService.saveAlarmSettings(updated);
    await LocalRoutineRepository().rescheduleAllActiveRoutines();
  }

  Future<void> updateMaxSnoozeCount(int count) async {
    final updated = state.copyWith(maxSnoozeCount: count);
    state = updated;
    await LocalStorageService.saveAlarmSettings(updated);
  }

  Future<void> toggleCrescendoVolume(bool enabled) async {
    final updated = state.copyWith(crescendoVolume: enabled);
    state = updated;
    await LocalStorageService.saveAlarmSettings(updated);
  }

  Future<void> updateSettings(AlarmSettingsModel settings) async {
    state = settings;
    await LocalStorageService.saveAlarmSettings(settings);
  }
}

final alarmSettingsProvider = StateNotifierProvider<AlarmSettingsNotifier, AlarmSettingsModel>((ref) {
  return AlarmSettingsNotifier();
});

// Filtro de Tabs na Home
final routineFilterProvider = StateProvider<String>((ref) => 'all');

final filteredRoutinesProvider = Provider<List<RoutineModel>>((ref) {
  final filter = ref.watch(routineFilterProvider);
  final routines = ref.watch(routineListProvider);

  switch (filter) {
    case 'recurring':
      return routines.where((r) => r.type == RoutineType.recurring).toList();
    case 'periodic':
      return routines.where((r) => r.type == RoutineType.periodic).toList();
    case 'punctual':
      return routines.where((r) => r.type == RoutineType.punctual).toList();
    default:
      return routines;
  }
});

// Provedor de Permissões
final permissionsProvider = FutureProvider<SystemPermissionStatus>((ref) async {
  return await PermissionService().checkAllPermissions();
});
