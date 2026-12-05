import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

class ThemeCard extends StatelessWidget {
  final AppPaletteData palette;
  final bool isSelected;
  final VoidCallback onSelect;

  const ThemeCard({
    super.key,
    required this.palette,
    required this.isSelected,
    required this.onSelect,
  });

  Color _hexToColor(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: isSelected,
      button: true,
      label: palette.name,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: palette.primary.withValues(alpha: 0.2),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  )
                ]
              : null,
        ),
        child: Material(
          color: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isSelected ? palette.primary : palette.border,
              width: isSelected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onSelect,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Topo do Card: Badge Conceito + Radio
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: palette.badgeBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: palette.border.withValues(alpha: 0.7),
                            ),
                          ),
                          child: Text(
                            palette.concept.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: palette.badgeText,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? palette.primary : Colors.transparent,
                          border: Border.all(
                            color: isSelected ? palette.primary : palette.border,
                            width: 2,
                          ),
                        ),
                        child: isSelected
                            ? Icon(
                                Icons.check,
                                size: 14,
                                color: palette.onPrimary,
                              )
                            : null,
                      ),
                    ],
                  ),
            const SizedBox(height: 8),

            // Título da Paleta
            Text(
              palette.name + (isSelected ? ' (Tema Atual)' : ''),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 12),

            // Linha com as 5 amostras de cores (Swatches) de cores.md
            Row(
              children: palette.swatchesHex.map((hex) {
                final col = _hexToColor(hex);
                return Expanded(
                  child: Column(
                    children: [
                      Container(
                        height: 26,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: col,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: palette.border, width: 0.8),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hex,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // Mini-preview interativo de como um alarme é renderizado nesta paleta
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border, width: 0.8),
              ),
              child: Row(
                children: [
                  Text(
                    '07:00',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tomar Creatina & Água',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    width: 38,
                    height: 20,
                    decoration: BoxDecoration(
                      color: palette.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: palette.onPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
