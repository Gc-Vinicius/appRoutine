import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/timer_preset_item.dart';
import '../../../../core/services/local_storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../providers/timer_provider.dart';

class TimerStopwatchScreen extends ConsumerStatefulWidget {
  const TimerStopwatchScreen({super.key});

  @override
  ConsumerState<TimerStopwatchScreen> createState() =>
      _TimerStopwatchScreenState();
}

class _TimerStopwatchScreenState extends ConsumerState<TimerStopwatchScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;
  List<TimerPresetItem> _presets = TimerPresetItem.defaultPresets;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 2, vsync: this);
    _loadCustomPresets();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(timerStopwatchProvider.notifier).syncFromClock();
    });
  }

  Future<void> _loadCustomPresets() async {
    final list = await LocalStorageService.loadTimerPresets();
    if (mounted) {
      setState(() => _presets = list);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(timerStopwatchProvider.notifier).syncFromClock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _showCustomDurationDialog(AppPaletteData palette) async {
    final timerState = ref.read(timerStopwatchProvider);
    if (timerState.isTimerRunning) return;

    final result = await showDialog<int>(
      context: context,
      builder: (_) => _CustomDurationDialog(
        initialSeconds: timerState.totalSeconds,
        palette: palette,
      ),
    );

    if (result != null && result > 0 && mounted) {
      ref
          .read(timerStopwatchProvider.notifier)
          .setDuration(result, presetId: null);
    }
  }

  Future<void> _showAddPresetDialog(AppPaletteData palette) async {
    final newPreset = await showDialog<TimerPresetItem>(
      context: context,
      builder: (_) => _AddPresetDialog(palette: palette),
    );

    if (newPreset != null && mounted) {
      final updated = [..._presets, newPreset];
      await LocalStorageService.saveTimerPresets(updated);
      if (mounted) {
        setState(() => _presets = updated);
        ref
            .read(timerStopwatchProvider.notifier)
            .setDuration(newPreset.totalSeconds, presetId: newPreset.id);
      }
    }
  }

  Future<void> _confirmDeletePreset(
    TimerPresetItem preset,
    AppPaletteData palette,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir Preset?'),
        content: Text('Deseja remover o preset "${preset.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar', style: TextStyle(color: palette.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Excluir',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final updated = _presets.where((p) => p.id != preset.id).toList();
      await LocalStorageService.saveTimerPresets(updated);
      if (mounted) {
        setState(() => _presets = updated);
      }
    }
  }

  String _formatMilliseconds(int milliseconds) {
    final int hundreds = (milliseconds / 10).truncate() % 100;
    final int seconds = (milliseconds / 1000).truncate() % 60;
    final int minutes = (milliseconds / 60000).truncate();
    final minStr = minutes.toString().padLeft(2, '0');
    final secStr = seconds.toString().padLeft(2, '0');
    final hunStr = hundreds.toString().padLeft(2, '0');
    return '$minStr:$secStr.$hunStr';
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final timerState = ref.watch(timerStopwatchProvider);

    ref.listen<int>(
      timerStopwatchProvider.select((s) => s.completionEventCounter),
      (prev, next) {
        if (prev != null && next > prev && mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Temporizador Finalizado!'),
              content: const Text('O tempo configurado acabou com sucesso.'),
              actions: [
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Timer & Cronômetro'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: palette.primary,
          labelColor: palette.primary,
          unselectedLabelColor: palette.textMuted,
          tabs: const [
            Tab(icon: Icon(Icons.timer_outlined), text: 'Temporizador'),
            Tab(icon: Icon(Icons.av_timer), text: 'Cronômetro'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildTimerView(palette, timerState),
          _buildStopwatchView(palette, timerState),
        ],
      ),
    );
  }

  Widget _buildTimerView(
    AppPaletteData palette,
    TimerStopwatchState timerState,
  ) {
    final notifier = ref.read(timerStopwatchProvider.notifier);
    final double progress = timerState.totalSeconds > 0
        ? (timerState.remainingSeconds / timerState.totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    final minutes = (timerState.remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (timerState.remainingSeconds % 60).toString().padLeft(2, '0');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Cabeçalho de Presets + Botão + Novo Preset
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Presets Rápidos',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: palette.textSecondary,
                ),
              ),
              TextButton.icon(
                onPressed: timerState.isTimerRunning
                    ? null
                    : () => _showAddPresetDialog(palette),
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Novo Preset', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final preset in _presets)
                _buildPresetChip(preset, palette, timerState),
            ],
          ),
          const SizedBox(height: 28),

          // Mostrador Circular com FittedBox para nunca cortar 360:00
          InkWell(
            onTap: timerState.isTimerRunning
                ? null
                : () => _showCustomDurationDialog(palette),
            borderRadius: BorderRadius.circular(110),
            child: Tooltip(
              message: timerState.isTimerRunning
                  ? 'Pause para alterar o tempo'
                  : 'Toque para escolher o tempo',
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    height: 220,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 8,
                      backgroundColor: palette.surfaceVariant,
                      valueColor: AlwaysStoppedAnimation<Color>(palette.primary),
                    ),
                  ),
                  SizedBox(
                    width: 184,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$minutes:$seconds',
                                style: TextStyle(
                                  fontSize: 46,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 2,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (!timerState.isTimerRunning) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.edit,
                                  size: 16,
                                  color: palette.textMuted,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          timerState.isTimerRunning
                              ? 'EM CONTAGEM (ATIVO EM 2º PLANO)'
                              : 'TOQUE PARA DEFINIR TEMPO',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: timerState.isTimerRunning
                                ? palette.primary
                                : palette.textMuted,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Opção de contabilizar no Tempo de Foco
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, size: 18, color: palette.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Contabilizar no Tempo de Foco',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                Switch.adaptive(
                  value: timerState.countsAsFocus,
                  onChanged: (val) => notifier.setCountsAsFocus(val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          // Botões de Ação
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: 32,
                icon: const Icon(Icons.refresh),
                tooltip: 'Reiniciar',
                onPressed: () => notifier.resetTimer(),
                color: palette.textSecondary,
              ),
              const SizedBox(width: 24),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                onPressed: () => notifier.toggleTimer(),
                icon: Icon(
                  timerState.isTimerRunning ? Icons.pause : Icons.play_arrow,
                  size: 26,
                ),
                label: Text(
                  timerState.isTimerRunning ? 'PAUSAR' : 'INICIAR',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChip(
    TimerPresetItem preset,
    AppPaletteData palette,
    TimerStopwatchState timerState,
  ) {
    final isSelected = timerState.selectedPresetId != null
        ? timerState.selectedPresetId == preset.id
        : timerState.totalSeconds == preset.totalSeconds;

    if (preset.isDefault) {
      return ChoiceChip(
        label: Text(preset.name),
        selected: isSelected,
        onSelected: timerState.isTimerRunning
            ? null
            : (_) => ref
                .read(timerStopwatchProvider.notifier)
                .setDuration(preset.totalSeconds, presetId: preset.id),
        selectedColor: palette.primary,
        backgroundColor: palette.surface,
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? palette.onPrimary : palette.textPrimary,
        ),
      );
    }

    return InputChip(
      label: Text(preset.name),
      selected: isSelected,
      onSelected: timerState.isTimerRunning
          ? null
          : (_) => ref
              .read(timerStopwatchProvider.notifier)
              .setDuration(preset.totalSeconds, presetId: preset.id),
      onDeleted: timerState.isTimerRunning
          ? null
          : () => _confirmDeletePreset(preset, palette),
      deleteIconColor: isSelected ? palette.onPrimary : palette.textMuted,
      selectedColor: palette.primary,
      backgroundColor: palette.surface,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? palette.onPrimary : palette.textPrimary,
      ),
    );
  }

  // --- VIEW CRONÔMETRO ---

  Widget _buildStopwatchView(
    AppPaletteData palette,
    TimerStopwatchState timerState,
  ) {
    final notifier = ref.read(timerStopwatchProvider.notifier);
    final laps = timerState.lapsMilliseconds;
    final hasElapsed =
        timerState.isStopwatchRunning || timerState.stopwatchBaseMs > 0;

    int? bestLapIndex;
    int? worstLapIndex;

    if (laps.length >= 2) {
      final lapDiffs = <int>[];
      for (int i = 0; i < laps.length; i++) {
        final current = laps[i];
        final next = (i == laps.length - 1) ? 0 : laps[i + 1];
        lapDiffs.add(current - next);
      }

      int minDiff = lapDiffs.first;
      int maxDiff = lapDiffs.first;
      bestLapIndex = 0;
      worstLapIndex = 0;

      for (int i = 0; i < lapDiffs.length; i++) {
        if (lapDiffs[i] < minDiff) {
          minDiff = lapDiffs[i];
          bestLapIndex = i;
        }
        if (lapDiffs[i] > maxDiff) {
          maxDiff = lapDiffs[i];
          worstLapIndex = i;
        }
      }
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const SizedBox(height: 16),
          // Display isolado para evitar rebuild da tela inteira durante a contagem
          _StopwatchClockCard(
            palette: palette,
            isRunning: timerState.isStopwatchRunning,
            baseMs: timerState.stopwatchBaseMs,
            startedAt: timerState.stopwatchStartedAt,
            formatter: _formatMilliseconds,
          ),
          const SizedBox(height: 24),

          // Botões de Controle
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                // Só permite marcar volta enquanto estiver rodando (impede splits 00:00.00 falsos)
                onPressed:
                    timerState.isStopwatchRunning ? notifier.recordLap : null,
                icon: const Icon(Icons.flag_outlined, size: 20),
                label: const Text('Volta'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
                onPressed: notifier.toggleStopwatch,
                icon: Icon(
                  timerState.isStopwatchRunning ? Icons.pause : Icons.play_arrow,
                  size: 22,
                ),
                label: Text(
                  timerState.isStopwatchRunning ? 'Pausar' : 'Iniciar',
                ),
              ),
              OutlinedButton.icon(
                onPressed: hasElapsed ? notifier.resetStopwatch : null,
                icon: const Icon(Icons.refresh, size: 20),
                label: const Text('Zerar'),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Lista de Voltas
          Expanded(
            child: laps.isEmpty
                ? Center(
                    child: Text(
                      'Pressione "Volta" durante a contagem para marcar parciais.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: palette.textMuted),
                    ),
                  )
                : ListView.builder(
                    itemCount: laps.length,
                    itemBuilder: (context, index) {
                      final lapNum = laps.length - index;
                      final totalMs = laps[index];
                      final prevMs =
                          (index == laps.length - 1) ? 0 : laps[index + 1];
                      final splitMs = totalMs - prevMs;

                      Color? highlightColor;
                      String? badgeText;

                      if (bestLapIndex == index) {
                        highlightColor = Colors.green;
                        badgeText = 'MELHOR';
                      } else if (worstLapIndex == index) {
                        highlightColor = Colors.redAccent;
                        badgeText = 'MAIS LENTA';
                      }

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: highlightColor ?? palette.border,
                            width: highlightColor != null ? 1.2 : 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              'Volta $lapNum',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: palette.textPrimary,
                              ),
                            ),
                            if (badgeText != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: highlightColor!.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  badgeText,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: highlightColor,
                                  ),
                                ),
                              ),
                            ],
                            const Spacer(),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '+${_formatMilliseconds(splitMs)}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'monospace',
                                    color: highlightColor ?? palette.primary,
                                  ),
                                ),
                                Text(
                                  _formatMilliseconds(totalMs),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontFamily: 'monospace',
                                    color: palette.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Widget isolado para atualizar o visor do cronômetro sem reconstruir a tela toda.
class _StopwatchClockCard extends StatefulWidget {
  final AppPaletteData palette;
  final bool isRunning;
  final int baseMs;
  final DateTime? startedAt;
  final String Function(int ms) formatter;

  const _StopwatchClockCard({
    required this.palette,
    required this.isRunning,
    required this.baseMs,
    required this.startedAt,
    required this.formatter,
  });

  @override
  State<_StopwatchClockCard> createState() => _StopwatchClockCardState();
}

class _StopwatchClockCardState extends State<_StopwatchClockCard> {
  Timer? _displayTimer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _StopwatchClockCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isRunning != widget.isRunning) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    _displayTimer?.cancel();
    if (widget.isRunning) {
      _displayTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _displayTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    int elapsedMs = widget.baseMs;
    if (widget.isRunning && widget.startedAt != null) {
      final delta = DateTime.now().difference(widget.startedAt!).inMilliseconds;
      if (delta > 0) elapsedMs += delta;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        color: widget.palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: widget.palette.border),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          widget.formatter(elapsedMs),
          style: TextStyle(
            fontSize: 44,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
            letterSpacing: 2,
            color: widget.palette.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _CustomDurationDialog extends StatefulWidget {
  final int initialSeconds;
  final AppPaletteData palette;

  const _CustomDurationDialog({
    required this.initialSeconds,
    required this.palette,
  });

  @override
  State<_CustomDurationDialog> createState() => _CustomDurationDialogState();
}

class _CustomDurationDialogState extends State<_CustomDurationDialog> {
  late int _selectedMin;
  late int _selectedSec;
  late TextEditingController _minController;
  late TextEditingController _secController;

  @override
  void initState() {
    super.initState();
    _selectedMin = widget.initialSeconds ~/ 60;
    _selectedSec = widget.initialSeconds % 60;
    _minController = TextEditingController(text: _selectedMin.toString());
    _secController =
        TextEditingController(text: _selectedSec.toString().padLeft(2, '0'));
  }

  @override
  void dispose() {
    _minController.dispose();
    _secController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return AlertDialog(
      backgroundColor: palette.surface,
      title: Text(
        'Definir Tempo',
        style: TextStyle(
          color: palette.textPrimary,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Escolha a duração exata do temporizador:',
            style: TextStyle(fontSize: 12, color: palette.textMuted),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Column(
                children: [
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: () {
                      setState(() {
                        _selectedMin = (_selectedMin + 1).clamp(0, 360);
                        _minController.text = _selectedMin.toString();
                      });
                    },
                  ),
                  SizedBox(
                    width: 64,
                    child: TextField(
                      controller: _minController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                      onChanged: (val) {
                        _selectedMin = (int.tryParse(val) ?? 0).clamp(0, 360);
                      },
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: () {
                      setState(() {
                        _selectedMin = (_selectedMin - 1).clamp(0, 360);
                        _minController.text = _selectedMin.toString();
                      });
                    },
                  ),
                  Text('min', style: TextStyle(fontSize: 11, color: palette.textMuted)),
                ],
              ),
              Text(
                ' : ',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: palette.primary,
                ),
              ),
              Column(
                children: [
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: () {
                      setState(() {
                        _selectedSec = (_selectedSec + 5) % 60;
                        _secController.text = _selectedSec.toString().padLeft(2, '0');
                      });
                    },
                  ),
                  SizedBox(
                    width: 64,
                    child: TextField(
                      controller: _secController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                      onChanged: (val) {
                        _selectedSec = (int.tryParse(val) ?? 0).clamp(0, 59);
                      },
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: () {
                      setState(() {
                        _selectedSec = (_selectedSec - 5 + 60) % 60;
                        _secController.text = _selectedSec.toString().padLeft(2, '0');
                      });
                    },
                  ),
                  Text('seg', style: TextStyle(fontSize: 11, color: palette.textMuted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                label: const Text('+1m'),
                onPressed: () {
                  setState(() {
                    _selectedMin = (_selectedMin + 1).clamp(0, 360);
                    _minController.text = _selectedMin.toString();
                  });
                },
              ),
              ActionChip(
                label: const Text('+5m'),
                onPressed: () {
                  setState(() {
                    _selectedMin = (_selectedMin + 5).clamp(0, 360);
                    _minController.text = _selectedMin.toString();
                  });
                },
              ),
              ActionChip(
                label: const Text('+15m'),
                onPressed: () {
                  setState(() {
                    _selectedMin = (_selectedMin + 15).clamp(0, 360);
                    _minController.text = _selectedMin.toString();
                  });
                },
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancelar', style: TextStyle(color: palette.textMuted)),
        ),
        ElevatedButton(
          onPressed: () {
            final total = (_selectedMin * 60) + _selectedSec;
            if (total > 0) Navigator.pop(context, total);
          },
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}

class _AddPresetDialog extends StatefulWidget {
  final AppPaletteData palette;

  const _AddPresetDialog({required this.palette});

  @override
  State<_AddPresetDialog> createState() => _AddPresetDialogState();
}

class _AddPresetDialogState extends State<_AddPresetDialog> {
  final _nameController = TextEditingController();
  final _minController = TextEditingController(text: '15');

  @override
  void dispose() {
    _nameController.dispose();
    _minController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return AlertDialog(
      backgroundColor: palette.surface,
      title: Text(
        'Novo Preset',
        style: TextStyle(
          color: palette.textPrimary,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nome do Preset',
              hintText: 'Ex: Leitura, Alongamento...',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _minController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Duração (minutos)',
              hintText: '15',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancelar', style: TextStyle(color: palette.textMuted)),
        ),
        ElevatedButton(
          onPressed: () {
            final name = _nameController.text.trim();
            final mins = (int.tryParse(_minController.text.trim()) ?? 0)
                .clamp(1, 360);
            if (name.isEmpty) return;
            Navigator.pop(
              context,
              TimerPresetItem(
                id: 'p_custom_${DateTime.now().millisecondsSinceEpoch}',
                name: name,
                totalSeconds: mins * 60,
                isDefault: false,
              ),
            );
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
