import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/notification_service.dart';
import 'routine_provider.dart';

class TimerStopwatchState {
  final int totalSeconds;
  final int remainingSeconds;
  final bool isTimerRunning;
  final DateTime? targetEndTime;
  final String? selectedPresetId;
  final bool countsAsFocus;
  final int recordedFocusSeconds;
  final int completionEventCounter;

  final bool isStopwatchRunning;
  final int stopwatchBaseMs;
  final DateTime? stopwatchStartedAt;
  final List<int> lapsMilliseconds;

  const TimerStopwatchState({
    this.totalSeconds = 300,
    this.remainingSeconds = 300,
    this.isTimerRunning = false,
    this.targetEndTime,
    this.selectedPresetId = 'p_300',
    this.countsAsFocus = true,
    this.recordedFocusSeconds = 0,
    this.completionEventCounter = 0,
    this.isStopwatchRunning = false,
    this.stopwatchBaseMs = 0,
    this.stopwatchStartedAt,
    this.lapsMilliseconds = const [],
  });

  int get currentStopwatchMs {
    if (!isStopwatchRunning || stopwatchStartedAt == null) {
      return stopwatchBaseMs;
    }
    final delta = DateTime.now().difference(stopwatchStartedAt!).inMilliseconds;
    return stopwatchBaseMs + (delta > 0 ? delta : 0);
  }

  TimerStopwatchState copyWith({
    int? totalSeconds,
    int? remainingSeconds,
    bool? isTimerRunning,
    DateTime? targetEndTime,
    bool clearTargetEndTime = false,
    String? selectedPresetId,
    bool clearSelectedPresetId = false,
    bool? countsAsFocus,
    int? recordedFocusSeconds,
    int? completionEventCounter,
    bool? isStopwatchRunning,
    int? stopwatchBaseMs,
    DateTime? stopwatchStartedAt,
    bool clearStopwatchStartedAt = false,
    List<int>? lapsMilliseconds,
  }) {
    return TimerStopwatchState(
      totalSeconds: totalSeconds ?? this.totalSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isTimerRunning: isTimerRunning ?? this.isTimerRunning,
      targetEndTime:
          clearTargetEndTime ? null : (targetEndTime ?? this.targetEndTime),
      selectedPresetId: clearSelectedPresetId
          ? null
          : (selectedPresetId ?? this.selectedPresetId),
      countsAsFocus: countsAsFocus ?? this.countsAsFocus,
      recordedFocusSeconds: recordedFocusSeconds ?? this.recordedFocusSeconds,
      completionEventCounter:
          completionEventCounter ?? this.completionEventCounter,
      isStopwatchRunning: isStopwatchRunning ?? this.isStopwatchRunning,
      stopwatchBaseMs: stopwatchBaseMs ?? this.stopwatchBaseMs,
      stopwatchStartedAt: clearStopwatchStartedAt
          ? null
          : (stopwatchStartedAt ?? this.stopwatchStartedAt),
      lapsMilliseconds: lapsMilliseconds ?? this.lapsMilliseconds,
    );
  }
}

class TimerStopwatchNotifier extends StateNotifier<TimerStopwatchState> {
  final Ref _ref;
  Timer? _countdownTicker;

  TimerStopwatchNotifier(this._ref) : super(const TimerStopwatchState());

  void setDuration(int seconds, {String? presetId}) {
    if (state.isTimerRunning) return;
    final clamped = seconds.clamp(1, 21600);
    state = state.copyWith(
      totalSeconds: clamped,
      remainingSeconds: clamped,
      selectedPresetId: presetId,
      clearSelectedPresetId: presetId == null,
      clearTargetEndTime: true,
      recordedFocusSeconds: 0,
    );
  }

  void setCountsAsFocus(bool enabled) {
    state = state.copyWith(countsAsFocus: enabled);
  }

  Future<void> toggleTimer() async {
    if (state.isTimerRunning) {
      await pauseTimer();
    } else {
      await startTimer();
    }
  }

  Future<void> startTimer() async {
    final initialRemaining =
        state.remainingSeconds <= 0 ? state.totalSeconds : state.remainingSeconds;
    final target = DateTime.now().add(Duration(seconds: initialRemaining));

    state = state.copyWith(
      remainingSeconds: initialRemaining,
      isTimerRunning: true,
      targetEndTime: target,
      recordedFocusSeconds:
          state.remainingSeconds <= 0 ? 0 : state.recordedFocusSeconds,
    );

    try {
      await NotificationService().scheduleTimerNotification(target);
    } catch (e) {
      debugPrint('[TimerProvider] Erro ao agendar notificação de timer: $e');
    }

    _startCountdownTicker();
  }

  Future<void> pauseTimer() async {
    _countdownTicker?.cancel();
    _countdownTicker = null;
    syncFromClock();

    if (state.isTimerRunning) {
      state = state.copyWith(
        isTimerRunning: false,
        clearTargetEndTime: true,
      );
      await NotificationService().cancelTimerNotification();
      await _creditPartialFocusIfNeeded();
    }
  }

  Future<void> resetTimer() async {
    _countdownTicker?.cancel();
    _countdownTicker = null;
    await NotificationService().cancelTimerNotification();
    await _creditPartialFocusIfNeeded();

    state = state.copyWith(
      isTimerRunning: false,
      remainingSeconds: state.totalSeconds,
      clearTargetEndTime: true,
      recordedFocusSeconds: 0,
    );
  }

  void _startCountdownTicker() {
    _countdownTicker?.cancel();
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      syncFromClock();
    });
  }

  /// Sincroniza o temporizador com o relógio real (resiliente a background / tela bloqueada)
  void syncFromClock() {
    if (!state.isTimerRunning || state.targetEndTime == null) return;

    final remainingMs =
        state.targetEndTime!.difference(DateTime.now()).inMilliseconds;
    if (remainingMs <= 0) {
      _countdownTicker?.cancel();
      _countdownTicker = null;
      _completeTimer();
    } else {
      final remainingSec = (remainingMs / 1000).ceil();
      if (remainingSec != state.remainingSeconds) {
        state = state.copyWith(remainingSeconds: remainingSec);
      }
    }
  }

  Future<void> _creditPartialFocusIfNeeded() async {
    if (!state.countsAsFocus) return;
    final elapsed = (state.totalSeconds - state.remainingSeconds)
        .clamp(0, state.totalSeconds);
    final delta = elapsed - state.recordedFocusSeconds;
    if (delta >= 60) {
      state = state.copyWith(recordedFocusSeconds: elapsed);
      await _ref.read(focusTimeTodayProvider.notifier).addSeconds(delta);
    }
  }

  Future<void> _completeTimer() async {
    final remainingFocusToCredit =
        (state.totalSeconds - state.recordedFocusSeconds)
            .clamp(0, state.totalSeconds);

    state = state.copyWith(
      remainingSeconds: 0,
      isTimerRunning: false,
      clearTargetEndTime: true,
      recordedFocusSeconds: state.totalSeconds,
      completionEventCounter: state.completionEventCounter + 1,
    );

    if (state.countsAsFocus && remainingFocusToCredit > 0) {
      await _ref
          .read(focusTimeTodayProvider.notifier)
          .addSeconds(remainingFocusToCredit);
    }

    await NotificationService().cancelTimerNotification();
    await NotificationService().showNotification(
      id: 777777,
      title: 'Tempo Esgotado!',
      body: 'Seu temporizador no appRoutine foi concluido.',
      isAlarm: false,
    );
  }

  // --- CRONÔMETRO ---

  void toggleStopwatch() {
    if (state.isStopwatchRunning) {
      final elapsed = state.currentStopwatchMs;
      state = state.copyWith(
        isStopwatchRunning: false,
        stopwatchBaseMs: elapsed,
        clearStopwatchStartedAt: true,
      );
    } else {
      state = state.copyWith(
        isStopwatchRunning: true,
        stopwatchStartedAt: DateTime.now(),
      );
    }
  }

  void recordLap() {
    if (!state.isStopwatchRunning) return;
    final elapsed = state.currentStopwatchMs;
    if (elapsed <= 0) return;
    if (state.lapsMilliseconds.isNotEmpty &&
        elapsed <= state.lapsMilliseconds.first) {
      return;
    }
    state = state.copyWith(
      lapsMilliseconds: [elapsed, ...state.lapsMilliseconds],
    );
  }

  void resetStopwatch() {
    state = state.copyWith(
      isStopwatchRunning: false,
      stopwatchBaseMs: 0,
      clearStopwatchStartedAt: true,
      lapsMilliseconds: const [],
    );
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    super.dispose();
  }
}

final timerStopwatchProvider =
    StateNotifierProvider<TimerStopwatchNotifier, TimerStopwatchState>((ref) {
  return TimerStopwatchNotifier(ref);
});
