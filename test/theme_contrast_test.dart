import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_routine/core/theme/app_colors.dart';
import 'package:app_routine/core/theme/app_theme.dart';
import 'package:app_routine/core/services/supabase_service.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final lighter = max(l1, l2);
  final darker = min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('WCAG Contrast & AppTheme Tests (Onda 4)', () {
    test('All 10 palettes meet WCAG AA contrast ratios on core pairs', () {
      for (final palette in AppPalettes.allPalettes) {
        final textOnBg = _contrastRatio(palette.textPrimary, palette.background);
        final textOnSurface = _contrastRatio(palette.textPrimary, palette.surface);
        final secondaryOnSurface =
            _contrastRatio(palette.textSecondary, palette.surface);
        final mutedOnSurface = _contrastRatio(palette.textMuted, palette.surface);
        final onPrimaryRatio = _contrastRatio(palette.onPrimary, palette.primary);
        final primaryOnSurface = _contrastRatio(palette.primary, palette.surface);
        final badgeRatio = _contrastRatio(palette.badgeText, palette.badgeBg);

        expect(
          textOnBg,
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name}: textPrimary on background ($textOnBg)',
        );
        expect(
          textOnSurface,
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name}: textPrimary on surface ($textOnSurface)',
        );
        expect(
          secondaryOnSurface,
          greaterThanOrEqualTo(4.5),
          reason:
              '${palette.name}: textSecondary on surface ($secondaryOnSurface)',
        );
        expect(
          mutedOnSurface,
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name}: textMuted on surface ($mutedOnSurface)',
        );
        expect(
          onPrimaryRatio,
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name}: onPrimary on primary ($onPrimaryRatio)',
        );
        expect(
          primaryOnSurface,
          greaterThanOrEqualTo(3.0),
          reason: '${palette.name}: primary on surface ($primaryOnSurface)',
        );
        expect(
          badgeRatio,
          greaterThanOrEqualTo(4.5),
          reason: '${palette.name}: badgeText on badgeBg ($badgeRatio)',
        );
        expect(
          palette.badgeBg,
          isNot(equals(palette.surface)),
          reason: '${palette.name}: badgeBg should be visually distinct from surface',
        );
      }
    });

    test('AppTheme TimePicker resolves distinct selected contrast in AMOLED', () {
      final theme = AppTheme.buildTheme(AppThemePalette.amoledMonocromatico);
      final selectedColor = WidgetStateProperty.resolveAs<Color?>(
        theme.timePickerTheme.dialTextColor,
        {WidgetState.selected},
      );
      final dialHand = theme.timePickerTheme.dialHandColor!;
      expect(selectedColor, isNotNull);
      expect(_contrastRatio(selectedColor!, dialHand), greaterThanOrEqualTo(4.5));
    });

    test('SupabaseService translates common auth errors to Portuguese', () {
      expect(
        SupabaseService.translateAuthError('Invalid login credentials'),
        contains('E-mail ou senha incorretos'),
      );
      expect(
        SupabaseService.translateAuthError('Email not confirmed'),
        contains('Confirme seu e-mail'),
      );
      expect(
        SupabaseService.translateAuthError('SocketException: offline'),
        contains('Sem conexão'),
      );
    });
  });
}
