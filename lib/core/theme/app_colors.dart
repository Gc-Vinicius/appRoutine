import 'package:flutter/material.dart';

/// Enumeração das 10 Paletas de Cores definidas em cores.md
enum AppThemePalette {
  carmimPergaminho,
  taigaNordica,
  brisaCosteira,
  crepusculoRose,
  amoledMonocromatico,
  abismoBotanico,
  tundraArdosia,
  brasaEbano,
  lavaGrafite,
  nevoaGlacial,
}

/// Extensão de Cores Customizadas para o Design System
class AppPaletteData {
  final String id;
  final String name;
  final String concept;
  final bool isDark;

  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color border;
  final Color primary;
  final Color secondary;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color badgeBg;
  final Color badgeText;

  // Lista dos 5 Hexadecimais oficiais documentados em cores.md
  final List<String> swatchesHex;

  /// Cor de primeiro plano com contraste garantido sobre `primary` (ex: botões CTA, chips ativos, ícones de destaque)
  final Color? _onPrimary;

  Color get onPrimary {
    if (_onPrimary != null) return _onPrimary;
    if (id == 'amoled_monocromatico') return const Color(0xFF000000);
    if (id == 'carmim_pergaminho') return textPrimary;
    if (id == 'crepusculo_rose') return const Color(0xFF2F3559);
    if (id == 'tundra_ardosia') return const Color(0xFF12122B);
    return ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
        ? Colors.white
        : const Color(0xFF000000);
  }

  const AppPaletteData({
    required this.id,
    required this.name,
    required this.concept,
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.border,
    required this.primary,
    required this.secondary,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.badgeBg,
    required this.badgeText,
    required this.swatchesHex,
    Color? onPrimary,
  }) : _onPrimary = onPrimary;
}

class AppPalettes {
  /// Paleta 1: Carmim & Pergaminho (Tema Escuro / Sofisticado / Dark Academia)
  static const carmimPergaminho = AppPaletteData(
    id: 'carmim_pergaminho',
    name: 'Carmim & Pergaminho',
    concept: 'Tema Escuro / Dark Academia & Sofisticado',
    isDark: true,
    background: Color(0xFF1C1919),
    surface: Color(0xFF2B2525),
    surfaceVariant: Color(0xFF221D1D),
    border: Color(0xFF4D3D3D),
    primary: Color(0xFFC84B4B),
    secondary: Color(0xFF8F2B2B),
    textPrimary: Color(0xFFF2EAD3),
    textSecondary: Color(0xFFDDD2B6),
    textMuted: Color(0xFFB5A98D),
    badgeBg: Color(0xFF691919),
    badgeText: Color(0xFFF2EAD3),
    onPrimary: Color(0xFFFFFFFF),
    swatchesHex: ['#1C1919', '#2B2525', '#F2EAD3', '#C84B4B', '#691919'],
  );

  /// Paleta 2: Taiga Nórdica (Tema Escuro / Moderno & Tech)
  static const taigaNordica = AppPaletteData(
    id: 'taiga_nordica',
    name: 'Taiga Nórdica',
    concept: 'Tema Escuro / Moderno & Tech',
    isDark: true,
    background: Color(0xFF1B1E22),
    surface: Color(0xFF23303E),
    surfaceVariant: Color(0xFF18222D),
    border: Color(0xFF3B5450),
    primary: Color(0xFF6AA99E),
    secondary: Color(0xFF3B5450),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFC5DBD8),
    textMuted: Color(0xFF9AB8B4),
    badgeBg: Color(0xFF344F4B),
    badgeText: Color(0xFFFFFFFF),
    onPrimary: Color(0xFF0E1A18),
    swatchesHex: ['#1B1E22', '#23303E', '#3B5450', '#6AA99E', '#FFFFFF'],
  );

  /// Paleta 3: Brisa Costeira (Tema Claro / Minimalista & Clean)
  static const brisaCosteira = AppPaletteData(
    id: 'brisa_costeira',
    name: 'Brisa Costeira',
    concept: 'Tema Claro / Minimalista & Clean',
    isDark: false,
    background: Color(0xFFEFECE6),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFF5F2EC),
    border: Color(0xFFC4BFB4),
    primary: Color(0xFF2D5F8A),
    secondary: Color(0xFFC6D4E1),
    textPrimary: Color(0xFF1A2433),
    textSecondary: Color(0xFF3D4B5E),
    textMuted: Color(0xFF526072),
    badgeBg: Color(0xFFD4E1EC),
    badgeText: Color(0xFF1A3652),
    onPrimary: Colors.white,
    swatchesHex: ['#EFECE6', '#FFFFFF', '#2D5F8A', '#C6D4E1', '#C4BFB4'],
  );

  /// Paleta 4: Crepúsculo Rosé (Tema Escuro / Acolhedor & Bem-Estar)
  static const crepusculoRose = AppPaletteData(
    id: 'crepusculo_rose',
    name: 'Crepúsculo Rosé',
    concept: 'Tema Escuro / Acolhedor & Bem-Estar',
    isDark: true,
    background: Color(0xFF232744),
    surface: Color(0xFF352A47),
    surfaceVariant: Color(0xFF2A233D),
    border: Color(0xFF6E4968),
    primary: Color(0xFFE899AC),
    secondary: Color(0xFFC4748E),
    textPrimary: Color(0xFFF4E9DF),
    textSecondary: Color(0xFFDECAC0),
    textMuted: Color(0xFFC2A8B0),
    badgeBg: Color(0xFF5B3452),
    badgeText: Color(0xFFF4E9DF),
    onPrimary: Color(0xFF1F1B33),
    swatchesHex: ['#232744', '#352A47', '#E899AC', '#C4748E', '#F4E9DF'],
  );

  /// Paleta 5: AMOLED Monocromático (Tema Ultra Escuro / Foco & Minimalismo)
  static const amoledMonocromatico = AppPaletteData(
    id: 'amoled_monocromatico',
    name: 'AMOLED Monocromático',
    concept: 'Tema Ultra Escuro / True Black & Foco',
    isDark: true,
    background: Color(0xFF000000),
    surface: Color(0xFF161616),
    surfaceVariant: Color(0xFF0F0F0F),
    border: Color(0xFF333333),
    primary: Color(0xFFFFFFFF),
    secondary: Color(0xFF4F4E4E),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFD4D4D4),
    textMuted: Color(0xFF9E9E9E),
    badgeBg: Color(0xFF2E2E2E),
    badgeText: Color(0xFFFFFFFF),
    onPrimary: Color(0xFF000000),
    swatchesHex: ['#000000', '#161616', '#333333', '#9E9E9E', '#FFFFFF'],
  );

  /// Paleta 6: Abismo Botânico (Tema Escuro / Profundidade & Acento Cítrico)
  static const abismoBotanico = AppPaletteData(
    id: 'abismo_botanico',
    name: 'Abismo Botânico',
    concept: 'Tema Escuro / Profundidade & Acento Cítrico',
    isDark: true,
    background: Color(0xFF0F1A20),
    surface: Color(0xFF162B36),
    surfaceVariant: Color(0xFF112129),
    border: Color(0xFF2C4D5E),
    primary: Color(0xFF7CB8A8),
    secondary: Color(0xFF3A6B7C),
    textPrimary: Color(0xFFEDF3D2),
    textSecondary: Color(0xFFD0D9B2),
    textMuted: Color(0xFF9EB096),
    badgeBg: Color(0xFF264857),
    badgeText: Color(0xFFEDF3D2),
    onPrimary: Color(0xFF0C1A1E),
    swatchesHex: ['#0F1A20', '#162B36', '#2C4D5E', '#7CB8A8', '#EDF3D2'],
  );

  /// Paleta 7: Tundra & Ardósia (Tema Escuro Mineral / Técnico & Discreto)
  static const tundraArdosia = AppPaletteData(
    id: 'tundra_ardosia',
    name: 'Tundra & Ardósia',
    concept: 'Tema Escuro Mineral / Técnico & Discreto',
    isDark: true,
    background: Color(0xFF121226),
    surface: Color(0xFF25253A),
    surfaceVariant: Color(0xFF1B1B30),
    border: Color(0xFF494963),
    primary: Color(0xFFC4C4A8),
    secondary: Color(0xFF8A8A7E),
    textPrimary: Color(0xFFEAEAD8),
    textSecondary: Color(0xFFC7C7B8),
    textMuted: Color(0xFFA3A39E),
    badgeBg: Color(0xFF3A3A52),
    badgeText: Color(0xFFEAEAD8),
    onPrimary: Color(0xFF121226),
    swatchesHex: ['#121226', '#25253A', '#494963', '#8A8A7E', '#C4C4A8'],
  );

  /// Paleta 8: Brasa & Ébano (Tema Noturno / Alta Intensidade & Alerta)
  static const brasaEbano = AppPaletteData(
    id: 'brasa_ebano',
    name: 'Brasa & Ébano',
    concept: 'Tema Noturno / Alta Intensidade & Alerta',
    isDark: true,
    background: Color(0xFF14191A),
    surface: Color(0xFF251B1B),
    surfaceVariant: Color(0xFF1D1515),
    border: Color(0xFF4F2A2A),
    primary: Color(0xFFFF6B5B),
    secondary: Color(0xFF8C2626),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFE5CBCB),
    textMuted: Color(0xFFBDA0A0),
    badgeBg: Color(0xFF5C1F1F),
    badgeText: Color(0xFFFFFFFF),
    onPrimary: Color(0xFF1A0A0A),
    swatchesHex: ['#14191A', '#251B1B', '#5C1F1F', '#8C2626', '#FF6B5B'],
  );

  /// Paleta 9: Lava & Grafite (Tema Escuro Esportivo / Alta Performance & Energia)
  static const lavaGrafite = AppPaletteData(
    id: 'lava_grafite',
    name: 'Lava & Grafite',
    concept: 'Tema Escuro Esportivo / Alta Performance',
    isDark: true,
    background: Color(0xFF1C181B),
    surface: Color(0xFF2E292A),
    surfaceVariant: Color(0xFF242022),
    border: Color(0xFF4E4647),
    primary: Color(0xFFFF8533),
    secondary: Color(0xFFD94E1F),
    textPrimary: Color(0xFFEDE7E1),
    textSecondary: Color(0xFFCBC2B9),
    textMuted: Color(0xFFA59B92),
    badgeBg: Color(0xFF6B2812),
    badgeText: Color(0xFFFFFFFF),
    onPrimary: Color(0xFF1A1008),
    swatchesHex: ['#1C181B', '#2E292A', '#CBC2B9', '#FF8533', '#D94E1F'],
  );

  /// Paleta 10: Névoa Glacial (Tema Claro Zen / Minimalista & Foco Calmo)
  static const nevoaGlacial = AppPaletteData(
    id: 'nevoa_glacial',
    name: 'Névoa Glacial',
    concept: 'Tema Claro Zen / Minimalista & Foco Calmo',
    isDark: false,
    background: Color(0xFFE8EBE6),
    surface: Color(0xFFF7F8F5),
    surfaceVariant: Color(0xFFDCE0D8),
    border: Color(0xFFB8C0B6),
    primary: Color(0xFF455A64),
    secondary: Color(0xFF6C7D82),
    textPrimary: Color(0xFF1F272B),
    textSecondary: Color(0xFF3F4A50),
    textMuted: Color(0xFF525E65),
    badgeBg: Color(0xFFCFD6CC),
    badgeText: Color(0xFF1F272B),
    onPrimary: Colors.white,
    swatchesHex: ['#E8EBE6', '#F7F8F5', '#B8C0B6', '#6C7D82', '#455A64'],
  );

  static AppPaletteData getPalette(AppThemePalette palette) {
    switch (palette) {
      case AppThemePalette.carmimPergaminho:
        return carmimPergaminho;
      case AppThemePalette.taigaNordica:
        return taigaNordica;
      case AppThemePalette.brisaCosteira:
        return brisaCosteira;
      case AppThemePalette.crepusculoRose:
        return crepusculoRose;
      case AppThemePalette.amoledMonocromatico:
        return amoledMonocromatico;
      case AppThemePalette.abismoBotanico:
        return abismoBotanico;
      case AppThemePalette.tundraArdosia:
        return tundraArdosia;
      case AppThemePalette.brasaEbano:
        return brasaEbano;
      case AppThemePalette.lavaGrafite:
        return lavaGrafite;
      case AppThemePalette.nevoaGlacial:
        return nevoaGlacial;
    }
  }

  static const List<AppPaletteData> allPalettes = [
    carmimPergaminho,
    taigaNordica,
    brisaCosteira,
    crepusculoRose,
    amoledMonocromatico,
    abismoBotanico,
    tundraArdosia,
    brasaEbano,
    lavaGrafite,
    nevoaGlacial,
  ];
}
