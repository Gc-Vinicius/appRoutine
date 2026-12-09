import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/routine_provider.dart';
import '../../domain/routine_model.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';

/// Tela Cheia Imersiva do Relógio com suporte a Paisagem, Wakelock e Anti Burn-in AMOLED.
class DedicatedClockScreen extends ConsumerStatefulWidget {
  const DedicatedClockScreen({super.key});

  @override
  ConsumerState<DedicatedClockScreen> createState() =>
      _DedicatedClockScreenState();
}

class _DedicatedClockScreenState extends ConsumerState<DedicatedClockScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _windowChannel =
      MethodChannel('com.example.app_routine/alarm_window');

  late DateTime _currentTime;
  Timer? _timer;
  bool _showChrome = true;
  bool _keepScreenOn = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentTime = DateTime.now();
    _enterImmersiveMode();
    _setNativeKeepScreenOn(true);
    _startTicker();
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _currentTime = DateTime.now();
        });
      }
    });
  }

  Future<void> _enterImmersiveMode() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {}
  }

  Future<void> _exitImmersiveMode() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {}
  }

  Future<void> _setNativeKeepScreenOn(bool enabled) async {
    try {
      await _windowChannel.invokeMethod<void>(
        'setKeepScreenOn',
        <String, dynamic>{'enabled': enabled},
      );
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _currentTime = DateTime.now();
      _enterImmersiveMode();
      if (_keepScreenOn) _setNativeKeepScreenOn(true);
      _startTicker();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _setNativeKeepScreenOn(false);
    _exitImmersiveMode();
    super.dispose();
  }

  String _formatFullDate(DateTime dt) {
    const weekDays = [
      'Segunda-feira',
      'Terça-feira',
      'Quarta-feira',
      'Quinta-feira',
      'Sexta-feira',
      'Sábado',
      'Domingo',
    ];
    const months = [
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro',
    ];
    return '${weekDays[dt.weekday - 1]}, ${dt.day} de ${months[dt.month - 1]} de ${dt.year}';
  }

  String _formatUtcOffset(Duration offset) {
    final sign = offset.isNegative ? '-' : '+';
    final absOffset = offset.abs();
    final hours = absOffset.inHours.toString().padLeft(2, '0');
    final mins = (absOffset.inMinutes % 60).toString().padLeft(2, '0');
    return mins == '00' ? 'UTC$sign$hours' : 'UTC$sign$hours:$mins';
  }

  RoutineModel? _getNextActiveRoutine(List<RoutineModel> routines) {
    RoutineModel? closest;
    DateTime? closestTime;

    for (final r in routines) {
      if (!r.isActive || r.isCurrentlySkipped) continue;
      final next = r.nextOccurrence;
      if (next != null) {
        if (closestTime == null || next.isBefore(closestTime)) {
          closestTime = next;
          closest = r;
        }
      }
    }
    return closest;
  }

  Offset _amoledBurnInOffset(AppPaletteData palette) {
    if (palette.id != 'amoled_monocromatico') return Offset.zero;
    const shifts = <Offset>[
      Offset(0, 0),
      Offset(3, -2),
      Offset(-3, 2),
      Offset(2, 3),
      Offset(-2, -3),
      Offset(4, 0),
      Offset(-4, 0),
    ];
    return shifts[_currentTime.minute % shifts.length];
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(currentPaletteProvider);
    final routines = ref.watch(routineListProvider);
    final nextRoutine = _getNextActiveRoutine(routines);

    final hours = _currentTime.hour.toString().padLeft(2, '0');
    final minutes = _currentTime.minute.toString().padLeft(2, '0');
    final seconds = _currentTime.second.toString().padLeft(2, '0');
    final fullDate = _formatFullDate(_currentTime);
    final tzLabel =
        '${_currentTime.timeZoneName} (${_formatUtcOffset(_currentTime.timeZoneOffset)})';
    final burnInOffset = _amoledBurnInOffset(palette);

    return Scaffold(
      backgroundColor: palette.background,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showChrome = !_showChrome),
        child: SafeArea(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final isLandscape = constraints.maxWidth > constraints.maxHeight;
                  final minSide = min(constraints.maxWidth, constraints.maxHeight);
                  final clockSize = isLandscape
                      ? (minSide * 0.72).clamp(160.0, 260.0)
                      : (minSide * 0.62).clamp(170.0, 280.0);

                  final analogClock = RepaintBoundary(
                    child: Container(
                      width: clockSize,
                      height: clockSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: palette.surface,
                        border: Border.all(color: palette.border, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: palette.isDark ? 0.4 : 0.08,
                            ),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: CustomPaint(
                        painter: _BigAnalogClockPainter(
                          time: _currentTime,
                          dialColor: palette.surface,
                          borderColor: palette.border,
                          hourHandColor: palette.textPrimary,
                          minuteHandColor: palette.textSecondary,
                          secondHandColor: palette.primary,
                          centerDotColor: palette.primary,
                          textColor: palette.textSecondary,
                        ),
                      ),
                    ),
                  );

                  final infoColumn = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: isLandscape
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: palette.border, width: 1.2),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$hours:$minutes',
                                style: TextStyle(
                                  fontSize: isLandscape ? 46 : 52,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -1.5,
                                  color: palette.textPrimary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                seconds,
                                style: TextStyle(
                                  fontSize: isLandscape ? 24 : 28,
                                  fontWeight: FontWeight.bold,
                                  color: palette.primary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        fullDate,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                        ),
                        textAlign:
                            isLandscape ? TextAlign.left : TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.public_rounded,
                            size: 14,
                            color: palette.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Fuso Local: $tzLabel',
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                      ),
                      if (nextRoutine != null) ...[
                        const SizedBox(height: 20),
                        _buildNextRoutineCard(palette, nextRoutine),
                      ],
                    ],
                  );

                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 56,
                      ),
                      child: Transform.translate(
                        offset: burnInOffset,
                        child: isLandscape
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  analogClock,
                                  const SizedBox(width: 32),
                                  Flexible(child: infoColumn),
                                ],
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  analogClock,
                                  const SizedBox(height: 28),
                                  infoColumn,
                                ],
                              ),
                      ),
                    ),
                  );
                },
              ),

              // HUD superior ocultável ao tocar na tela
              AnimatedOpacity(
                opacity: _showChrome ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 220),
                child: IgnorePointer(
                  ignoring: !_showChrome,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: palette.textPrimary,
                            size: 20,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          tooltip: 'Voltar',
                        ),
                        Text(
                          'Modo Relógio',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            _keepScreenOn
                                ? Icons.light_mode_rounded
                                : Icons.bedtime_outlined,
                            color: _keepScreenOn
                                ? palette.primary
                                : palette.textMuted,
                            size: 20,
                          ),
                          tooltip: _keepScreenOn
                              ? 'Tela sempre ligada ativa'
                              : 'Tela sempre ligada desativada',
                          onPressed: () {
                            setState(() => _keepScreenOn = !_keepScreenOn);
                            _setNativeKeepScreenOn(_keepScreenOn);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNextRoutineCard(
    AppPaletteData palette,
    RoutineModel nextRoutine,
  ) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: palette.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.surface,
              shape: BoxShape.circle,
            ),
            child: Text(
              nextRoutine.displayCategoryEmoji,
              style: const TextStyle(fontSize: 18),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PRÓXIMO ALARME',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                    color: palette.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  nextRoutine.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: palette.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                nextRoutine.formattedTime,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: palette.primary,
                ),
              ),
              Text(
                nextRoutine.timeUntilNextFormatted,
                style: TextStyle(
                  fontSize: 10.5,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BigAnalogClockPainter extends CustomPainter {
  final DateTime time;
  final Color dialColor;
  final Color borderColor;
  final Color hourHandColor;
  final Color minuteHandColor;
  final Color secondHandColor;
  final Color centerDotColor;
  final Color textColor;

  _BigAnalogClockPainter({
    required this.time,
    required this.dialColor,
    required this.borderColor,
    required this.hourHandColor,
    required this.minuteHandColor,
    required this.secondHandColor,
    required this.centerDotColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final markPaint = Paint()..strokeCap = StrokeCap.round;

    const hourMarks = [12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
    for (int i = 0; i < 12; i++) {
      final isMajor = i % 3 == 0;
      markPaint.strokeWidth = isMajor ? 3.0 : 1.5;
      markPaint.color = isMajor ? textColor : textColor.withValues(alpha: 0.35);

      final angle = (i * 30.0 - 90.0) * (pi / 180.0);
      final markLength = isMajor ? 12.0 : 6.0;
      final start = Offset(
        center.dx + (radius - markLength - 6) * cos(angle),
        center.dy + (radius - markLength - 6) * sin(angle),
      );
      final end = Offset(
        center.dx + (radius - 6) * cos(angle),
        center.dy + (radius - 6) * sin(angle),
      );
      canvas.drawLine(start, end, markPaint);

      if (isMajor) {
        final textSpan = TextSpan(
          text: '${hourMarks[i]}',
          style: TextStyle(
            color: textColor,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        );
        final tp = TextPainter(
          text: textSpan,
          textDirection: TextDirection.ltr,
        )..layout();

        final numRadius = radius - 26;
        final tx = center.dx + numRadius * cos(angle) - tp.width / 2;
        final ty = center.dy + numRadius * sin(angle) - tp.height / 2;
        tp.paint(canvas, Offset(tx, ty));
      }
    }

    // Ponteiro de Horas
    final hourAngle =
        ((time.hour % 12 + time.minute / 60.0) * 30.0 - 90.0) * (pi / 180.0);
    final hourPaint = Paint()
      ..color = hourHandColor
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      center,
      Offset(
        center.dx + (radius * 0.48) * cos(hourAngle),
        center.dy + (radius * 0.48) * sin(hourAngle),
      ),
      hourPaint,
    );

    // Ponteiro de Minutos
    final minuteAngle =
        ((time.minute + time.second / 60.0) * 6.0 - 90.0) * (pi / 180.0);
    final minutePaint = Paint()
      ..color = minuteHandColor
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      center,
      Offset(
        center.dx + (radius * 0.70) * cos(minuteAngle),
        center.dy + (radius * 0.70) * sin(minuteAngle),
      ),
      minutePaint,
    );

    // Ponteiro de Segundos
    final secondAngle = (time.second * 6.0 - 90.0) * (pi / 180.0);
    final secondPaint = Paint()
      ..color = secondHandColor
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(
        center.dx - (radius * 0.15) * cos(secondAngle),
        center.dy - (radius * 0.15) * sin(secondAngle),
      ),
      Offset(
        center.dx + (radius * 0.82) * cos(secondAngle),
        center.dy + (radius * 0.82) * sin(secondAngle),
      ),
      secondPaint,
    );

    // Ponto Central
    canvas.drawCircle(center, 5.0, Paint()..color = centerDotColor);
    canvas.drawCircle(center, 2.0, Paint()..color = dialColor);
  }

  @override
  bool shouldRepaint(covariant _BigAnalogClockPainter oldDelegate) {
    return oldDelegate.time.second != time.second ||
        oldDelegate.time.minute != time.minute ||
        oldDelegate.dialColor != dialColor ||
        oldDelegate.hourHandColor != hourHandColor ||
        oldDelegate.secondHandColor != secondHandColor ||
        oldDelegate.textColor != textColor;
  }
}
