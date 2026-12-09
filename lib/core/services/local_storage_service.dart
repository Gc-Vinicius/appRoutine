import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../theme/app_colors.dart';
import '../../features/routine/domain/alarm_settings_model.dart';
import '../../features/routine/domain/category_item.dart';
import '../../features/routine/domain/habit_checkin_model.dart';
import '../../features/routine/domain/routine_model.dart';
import '../../features/routine/domain/timer_preset_item.dart';

/// Serviço 100% offline para persistência atômica de dados locais
class LocalStorageService {
  static const String _routinesFileName = 'routines.json';
  static const String _themeFileName = 'theme_preference.json';
  static const String _categoriesFileName = 'custom_categories.json';
  static const String _timerPresetsFileName = 'timer_presets.json';
  static const String _alarmSettingsFileName = 'alarm_settings.json';
  static const String _habitCheckinsFileName = 'habit_checkins.json';
  static const String _focusTimeFileName = 'daily_focus_time.json';

  /// Indica se a última tentativa de carregar `routines.json` falhou por corrupção
  /// sem backup válido. Quando `true`, o repositório NÃO deve sobrescrever o arquivo.
  static bool lastRoutinesLoadCorrupted = false;

  /// Locks assíncronos por arquivo para serializar operações concorrentes e evitar lost updates.
  static final Map<String, Future<void>> _fileLocks = {};

  static Future<T> _synchronized<T>(
    String fileName,
    Future<T> Function() action,
  ) {
    final previous = _fileLocks[fileName] ?? Future<void>.value();
    final completer = Completer<void>();
    _fileLocks[fileName] = completer.future;

    return previous
        .catchError((_) {})
        .then((_) => action())
        .whenComplete(() {
      if (!completer.isCompleted) {
        completer.complete();
      }
      if (identical(_fileLocks[fileName], completer.future)) {
        _fileLocks.remove(fileName);
      }
    });
  }

  static Future<File> _getFile(String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$fileName');
  }

  /// Escrita verdadeiramente atômica: grava em `.tmp` com flush, mantém backup `.bak`
  /// do arquivo anterior (se válido/não vazio) e substitui via rename (com fallback seguro).
  static Future<void> _writeJsonAtomic(String fileName, Object payload) async {
    final targetFile = await _getFile(fileName);
    final tmpFile = File('${targetFile.path}.tmp');
    final bakFile = File('${targetFile.path}.bak');

    final encoded = jsonEncode(payload);
    await tmpFile.writeAsString(encoded, flush: true);

    if (await targetFile.exists()) {
      try {
        if (await targetFile.length() > 0) {
          await targetFile.copy(bakFile.path);
        }
      } catch (e) {
        debugPrint('[LocalStorageService] Aviso ao criar backup de $fileName: $e');
      }
    }

    try {
      await tmpFile.rename(targetFile.path);
    } on FileSystemException {
      // Fallback seguro para plataformas onde rename não sobrescreve arquivo existente
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      try {
        await tmpFile.rename(targetFile.path);
      } on FileSystemException {
        await tmpFile.copy(targetFile.path);
        if (await tmpFile.exists()) {
          await tmpFile.delete();
        }
      }
    }
  }

  /// Lê um arquivo JSON do tipo lista com recuperação automática via `.bak`.
  /// Retorna `null` apenas se o arquivo não existir (nem backup válido).
  /// Lança [FormatException] se o arquivo existir mas estiver corrompido sem backup válido.
  static Future<List<dynamic>?> _readJsonList(String fileName) async {
    final file = await _getFile(fileName);
    final bakFile = File('${file.path}.bak');

    final exists = await file.exists();
    if (!exists) {
      if (await bakFile.exists()) {
        final recovered = await _tryDecodeListFile(bakFile);
        if (recovered != null) {
          debugPrint('[LocalStorageService] $fileName ausente; recuperado de .bak');
          return recovered;
        }
      }
      return null;
    }

    final primary = await _tryDecodeListFile(file);
    if (primary != null) {
      return primary;
    }

    if (await bakFile.exists()) {
      final recovered = await _tryDecodeListFile(bakFile);
      if (recovered != null) {
        debugPrint('[LocalStorageService] $fileName corrompido; recuperado automaticamente de .bak');
        return recovered;
      }
    }

    throw FormatException('Arquivo $fileName corrompido e sem backup válido');
  }

  /// Lê um arquivo JSON do tipo mapa com recuperação automática via `.bak`.
  /// Retorna `null` apenas se o arquivo não existir (nem backup válido).
  /// Lança [FormatException] se o arquivo existir mas estiver corrompido sem backup válido.
  static Future<Map<String, dynamic>?> _readJsonMap(String fileName) async {
    final file = await _getFile(fileName);
    final bakFile = File('${file.path}.bak');

    final exists = await file.exists();
    if (!exists) {
      if (await bakFile.exists()) {
        final recovered = await _tryDecodeMapFile(bakFile);
        if (recovered != null) {
          debugPrint('[LocalStorageService] $fileName ausente; recuperado de .bak');
          return recovered;
        }
      }
      return null;
    }

    final primary = await _tryDecodeMapFile(file);
    if (primary != null) {
      return primary;
    }

    if (await bakFile.exists()) {
      final recovered = await _tryDecodeMapFile(bakFile);
      if (recovered != null) {
        debugPrint('[LocalStorageService] $fileName corrompido; recuperado automaticamente de .bak');
        return recovered;
      }
    }

    throw FormatException('Arquivo $fileName corrompido e sem backup válido');
  }

  static Future<List<dynamic>?> _tryDecodeListFile(File file) async {
    try {
      final content = await file.readAsString();
      if (content.trim().isEmpty) return null;
      final decoded = jsonDecode(content);
      if (decoded is List<dynamic>) {
        return decoded;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> _tryDecodeMapFile(File file) async {
    try {
      final content = await file.readAsString();
      if (content.trim().isEmpty) return null;
      final decoded = jsonDecode(content);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Carrega as rotinas gravadas em disco (retorna null se for a primeira inicialização).
  /// Em caso de corrupção sem backup válido, marca `lastRoutinesLoadCorrupted = true`
  /// e retorna `[]` em memória sem sobrescrever o arquivo em disco.
  static Future<List<RoutineModel>?> loadRoutines() {
    return _synchronized(_routinesFileName, () async {
      lastRoutinesLoadCorrupted = false;
      try {
        final jsonList = await _readJsonList(_routinesFileName);
        if (jsonList == null) {
          return null;
        }
        final List<RoutineModel> loaded = [];
        for (final item in jsonList) {
          try {
            if (item is Map<String, dynamic>) {
              loaded.add(RoutineModel.fromJson(item));
            }
          } catch (e) {
            debugPrint('[LocalStorageService] Ignorando rotina malformada: $e');
          }
        }
        return loaded;
      } catch (e) {
        lastRoutinesLoadCorrupted = true;
        debugPrint('[LocalStorageService] Erro ao ler rotinas (arquivo corrompido preservado): $e');
        return <RoutineModel>[];
      }
    });
  }

  /// Salva todas as rotinas em disco de forma atômica
  static Future<void> saveRoutines(List<RoutineModel> routines) {
    return _synchronized(_routinesFileName, () async {
      try {
        final jsonList = routines.map((r) => r.toJson()).toList();
        await _writeJsonAtomic(_routinesFileName, jsonList);
        lastRoutinesLoadCorrupted = false;
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao persistir rotinas: $e');
      }
    });
  }

  /// Carrega as categorias (padrões + customizadas pelo usuário)
  static Future<List<CategoryItem>> loadCategories() {
    return _synchronized(_categoriesFileName, () async {
      try {
        final jsonList = await _readJsonList(_categoriesFileName);
        if (jsonList == null) {
          return CategoryItem.defaultCategories;
        }
        final List<CategoryItem> loaded = [];
        for (final item in jsonList) {
          try {
            if (item is Map<String, dynamic>) {
              loaded.add(CategoryItem.fromJson(item));
            }
          } catch (e) {
            debugPrint('[LocalStorageService] Ignorando categoria malformada: $e');
          }
        }
        if (loaded.isEmpty) {
          return CategoryItem.defaultCategories;
        }
        return loaded;
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao ler categorias: $e');
        return CategoryItem.defaultCategories;
      }
    });
  }

  /// Salva as categorias no disco
  static Future<void> saveCategories(List<CategoryItem> categories) {
    return _synchronized(_categoriesFileName, () async {
      try {
        final jsonList = categories.map((c) => c.toJson()).toList();
        await _writeJsonAtomic(_categoriesFileName, jsonList);
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao salvar categorias: $e');
      }
    });
  }

  /// Carrega os presets de temporizador configurados
  static Future<List<TimerPresetItem>> loadTimerPresets() {
    return _synchronized(_timerPresetsFileName, () async {
      try {
        final jsonList = await _readJsonList(_timerPresetsFileName);
        if (jsonList == null) {
          return TimerPresetItem.defaultPresets;
        }
        final List<TimerPresetItem> loaded = [];
        for (final item in jsonList) {
          try {
            if (item is Map<String, dynamic>) {
              loaded.add(TimerPresetItem.fromJson(item));
            }
          } catch (e) {
            debugPrint('[LocalStorageService] Ignorando preset de timer malformado: $e');
          }
        }
        if (loaded.isEmpty) {
          return TimerPresetItem.defaultPresets;
        }
        return loaded;
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao ler presets de timer: $e');
        return TimerPresetItem.defaultPresets;
      }
    });
  }

  /// Salva os presets de temporizador
  static Future<void> saveTimerPresets(List<TimerPresetItem> presets) {
    return _synchronized(_timerPresetsFileName, () async {
      try {
        final jsonList = presets.map((p) => p.toJson()).toList();
        await _writeJsonAtomic(_timerPresetsFileName, jsonList);
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao salvar presets de timer: $e');
      }
    });
  }

  /// Carrega as configurações de alarme (soneca, volume crescente, repetições)
  static Future<AlarmSettingsModel> loadAlarmSettings() {
    return _synchronized(_alarmSettingsFileName, () async {
      try {
        final data = await _readJsonMap(_alarmSettingsFileName);
        if (data == null) {
          return const AlarmSettingsModel();
        }
        return AlarmSettingsModel.fromJson(data);
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao ler configurações de alarme: $e');
        return const AlarmSettingsModel();
      }
    });
  }

  /// Salva as configurações de alarme
  static Future<void> saveAlarmSettings(AlarmSettingsModel settings) {
    return _synchronized(_alarmSettingsFileName, () async {
      try {
        await _writeJsonAtomic(_alarmSettingsFileName, settings.toJson());
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao salvar configurações de alarme: $e');
      }
    });
  }

  /// Carrega o tema selecionado pelo usuário
  static Future<AppThemePalette> loadSavedTheme() {
    return _synchronized(_themeFileName, () async {
      try {
        final data = await _readJsonMap(_themeFileName);
        if (data == null) {
          return AppThemePalette.amoledMonocromatico;
        }
        final themeId = data['themeId'] as String?;

        switch (themeId) {
          case 'carmim_pergaminho':
            return AppThemePalette.carmimPergaminho;
          case 'taiga_nordica':
            return AppThemePalette.taigaNordica;
          case 'brisa_costeira':
            return AppThemePalette.brisaCosteira;
          case 'crepusculo_rose':
            return AppThemePalette.crepusculoRose;
          case 'amoled_monocromatico':
            return AppThemePalette.amoledMonocromatico;
          case 'abismo_botanico':
            return AppThemePalette.abismoBotanico;
          case 'tundra_ardosia':
            return AppThemePalette.tundraArdosia;
          case 'brasa_ebano':
            return AppThemePalette.brasaEbano;
          case 'lava_grafite':
            return AppThemePalette.lavaGrafite;
          case 'nevoa_glacial':
            return AppThemePalette.nevoaGlacial;
          default:
            return AppThemePalette.amoledMonocromatico;
        }
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao carregar tema: $e');
        return AppThemePalette.amoledMonocromatico;
      }
    });
  }

  /// Persiste a escolha do tema do usuário
  static Future<void> saveTheme(AppThemePalette palette) {
    return _synchronized(_themeFileName, () async {
      try {
        final themeId = AppPalettes.getPalette(palette).id;
        await _writeJsonAtomic(_themeFileName, {'themeId': themeId});
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao salvar tema: $e');
      }
    });
  }

  // ==========================================
  // HISTÓRICO DE HÁBITOS & CHECK-INS (OFFLINE)
  // ==========================================

  static Future<List<HabitCheckinModel>> _loadCheckinsUnlocked() async {
    try {
      final jsonList = await _readJsonList(_habitCheckinsFileName);
      if (jsonList == null) {
        return [];
      }
      final List<HabitCheckinModel> loaded = [];
      for (final item in jsonList) {
        try {
          if (item is Map<String, dynamic>) {
            loaded.add(HabitCheckinModel.fromJson(item));
          }
        } catch (e) {
          debugPrint('[LocalStorageService] Ignorando check-in malformado: $e');
        }
      }
      return loaded;
    } catch (e) {
      debugPrint('[LocalStorageService] Erro ao ler check-ins: $e');
      return [];
    }
  }

  /// Carrega todos os registros de check-in salvos
  static Future<List<HabitCheckinModel>> loadCheckins() {
    return _synchronized(_habitCheckinsFileName, _loadCheckinsUnlocked);
  }

  /// Salva a lista de check-ins
  static Future<void> saveCheckins(List<HabitCheckinModel> checkins) {
    return _synchronized(_habitCheckinsFileName, () async {
      try {
        final jsonList = checkins.map((c) => c.toJson()).toList();
        await _writeJsonAtomic(_habitCheckinsFileName, jsonList);
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao salvar check-ins: $e');
      }
    });
  }

  /// Retorna os check-ins de uma rotina específica ordenados do mais recente para o mais antigo
  static Future<List<HabitCheckinModel>> getCheckinsForRoutine(int routineId) async {
    final all = await loadCheckins();
    final filtered = all.where((c) => c.routineId == routineId).toList();
    filtered.sort((a, b) => b.completedAt.compareTo(a.completedAt));
    return filtered;
  }

  /// Formata uma data no padrão `YYYY-MM-DD`.
  static String _formatDateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  /// Alterna o estado de conclusão do hábito em uma data específica (hoje ou passado).
  /// Bloqueia datas futuras retornando `false` sem gravar em disco.
  /// Retorna `true` se foi marcado como concluído, ou `false` se foi desmarcado/bloqueado.
  static Future<bool> toggleCheckinForDate(int routineId, DateTime date) {
    return _synchronized(_habitCheckinsFileName, () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final normalizedDate = DateTime(date.year, date.month, date.day);

      if (normalizedDate.isAfter(today)) {
        return false;
      }

      final all = await _loadCheckinsUnlocked();
      final targetKey = _formatDateKey(normalizedDate);

      final existingIndex = all.indexWhere(
        (c) => c.routineId == routineId && c.dateKey == targetKey,
      );

      bool isNowCompleted = true;
      if (existingIndex >= 0) {
        final current = all[existingIndex];
        if (current.isCompleted) {
          // Desmarca
          all[existingIndex] = current.copyWith(
            isCompleted: false,
            completedAt: now,
          );
          isNowCompleted = false;
        } else {
          // Marca novamente
          all[existingIndex] = current.copyWith(
            isCompleted: true,
            completedAt: now,
          );
          isNowCompleted = true;
        }
      } else {
        // Cria novo registro concluído
        all.add(HabitCheckinModel(
          routineId: routineId,
          date: normalizedDate,
          completedAt: now,
          isCompleted: true,
        ));
        isNowCompleted = true;
      }

      try {
        final jsonList = all.map((c) => c.toJson()).toList();
        await _writeJsonAtomic(_habitCheckinsFileName, jsonList);
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao salvar check-ins: $e');
      }
      return isNowCompleted;
    });
  }

  /// Alterna o estado de conclusão do hábito hoje para a rotina informada.
  /// Retorna `true` se foi marcado como concluído, ou `false` se foi desmarcado.
  static Future<bool> toggleCheckinToday(int routineId) =>
      toggleCheckinForDate(routineId, DateTime.now());

  /// Marca o hábito como concluído hoje de forma idempotente (nunca desmarca se já estiver concluído).
  static Future<bool> markCheckinCompletedToday(int routineId) {
    return _synchronized(_habitCheckinsFileName, () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final targetKey = _formatDateKey(today);

      final all = await _loadCheckinsUnlocked();
      final existingIndex = all.indexWhere(
        (c) => c.routineId == routineId && c.dateKey == targetKey,
      );

      if (existingIndex >= 0) {
        if (all[existingIndex].isCompleted) {
          return true;
        }
        all[existingIndex] = all[existingIndex].copyWith(
          isCompleted: true,
          completedAt: now,
        );
      } else {
        all.add(HabitCheckinModel(
          routineId: routineId,
          date: today,
          completedAt: now,
          isCompleted: true,
        ));
      }

      try {
        final jsonList = all.map((c) => c.toJson()).toList();
        await _writeJsonAtomic(_habitCheckinsFileName, jsonList);
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao marcar check-in concluído: $e');
      }
      return true;
    });
  }

  /// Obtém o sumário estatístico dos últimos 7 dias para a rotina
  static Future<HabitComplianceSummary> getComplianceSummary(int routineId) async {
    final checkins = await getCheckinsForRoutine(routineId);
    return HabitComplianceSummary.fromCheckins(
      routineId: routineId,
      checkins: checkins,
    );
  }

  // ==========================================
  // TEMPO DE FOCO DIÁRIO (OFFLINE)
  // ==========================================

  /// Carrega o histórico completo de tempo de foco por data (`YYYY-MM-DD` -> segundos)
  static Future<Map<String, int>> loadAllFocusSeconds() {
    return _synchronized(_focusTimeFileName, () async {
      try {
        final decoded = await _readJsonMap(_focusTimeFileName);
        if (decoded == null) {
          return {};
        }
        final Map<String, int> result = {};
        for (final entry in decoded.entries) {
          final value = entry.value;
          if (value is num) {
            result[entry.key] = value.toInt();
          }
        }
        return result;
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao ler histórico de foco: $e');
        return {};
      }
    });
  }

  /// Carrega os segundos de foco acumulados na data de hoje
  static Future<int> loadTodayFocusSeconds() {
    return _synchronized(_focusTimeFileName, () async {
      try {
        final data = await _readJsonMap(_focusTimeFileName);
        if (data == null) {
          return 0;
        }
        final todayKey = _formatDateKey(DateTime.now());
        return (data[todayKey] as num?)?.toInt() ?? 0;
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao ler tempo de foco: $e');
        return 0;
      }
    });
  }

  /// Adiciona segundos de foco realizados hoje
  static Future<int> addFocusSecondsToday(int seconds) {
    return _synchronized(_focusTimeFileName, () async {
      try {
        final existing = await _readJsonMap(_focusTimeFileName);
        final Map<String, dynamic> data =
            existing != null ? Map<String, dynamic>.from(existing) : {};
        final todayKey = _formatDateKey(DateTime.now());
        final current = (data[todayKey] as num?)?.toInt() ?? 0;
        final updated = current + seconds;
        data[todayKey] = updated;
        await _writeJsonAtomic(_focusTimeFileName, data);
        return updated;
      } catch (e) {
        debugPrint('[LocalStorageService] Erro ao salvar tempo de foco: $e');
        return 0;
      }
    });
  }
}
