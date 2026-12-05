import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

class FloatingNavDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;
  final VoidCallback onAddPressed;
  final AppPaletteData palette;

  const FloatingNavDock({
    super.key,
    required this.currentIndex,
    required this.onIndexChanged,
    required this.onAddPressed,
    required this.palette,
  });

  Color get _activeAccent =>
      (palette.isDark && palette.primary.computeLuminance() < 0.22)
          ? palette.textPrimary
          : palette.primary;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(
          height: 74,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              // Barra de navegação alinhada em bottom: 0 (64px)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 64,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Material(
                    color: palette.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(32),
                      side: BorderSide(color: palette.border.withValues(alpha: 0.8)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Row(
                      children: [
                        // Lado Esquerdo (2 itens)
                        // Tab 0: Home
                        Expanded(
                          child: _buildNavItem(
                            index: 0,
                            label: 'Home',
                            icon: Icons.home_rounded,
                          ),
                        ),
                        // Tab 1: Rotinas
                        Expanded(
                          child: _buildNavItem(
                            index: 1,
                            label: 'Rotinas',
                            icon: Icons.alarm_rounded,
                          ),
                        ),

                        // Espaço central reservado para o FAB elevado
                        const SizedBox(width: 56),

                        // Lado Direito (2 itens)
                        // Tab 2: Calendário
                        Expanded(
                          child: _buildNavItem(
                            index: 2,
                            label: 'Calendário',
                            icon: Icons.calendar_month_rounded,
                          ),
                        ),
                        // Tab 3: Ajustes / Configurações
                        Expanded(
                          child: _buildNavItem(
                            index: 3,
                            label: 'Ajustes',
                            icon: Icons.settings_rounded,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Botão Central Flutuante (+) totalmente dentro da área de hit-test (52x52 em top: 0)
              Positioned(
                top: 0,
                child: Semantics(
                  button: true,
                  label: 'Nova rotina',
                  child: Tooltip(
                    message: 'Nova rotina',
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: palette.primary.withValues(alpha: 0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Material(
                        color: palette.primary,
                        shape: CircleBorder(
                          side: BorderSide(color: palette.surface, width: 3),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onAddPressed,
                          child: SizedBox(
                            width: 52,
                            height: 52,
                            child: Icon(
                              Icons.add_rounded,
                              color: palette.onPrimary,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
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

  Widget _buildNavItem({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final isSelected = currentIndex == index;
    final color = isSelected ? _activeAccent : palette.textMuted;

    return InkWell(
      onTap: () => onIndexChanged(index),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 21, color: color),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: color,
              ),
              maxLines: 1,
            ),
          ),
          if (isSelected)
            Container(
              margin: const EdgeInsets.only(top: 2),
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: _activeAccent,
                shape: BoxShape.circle,
              ),
            )
          else
            const SizedBox(height: 6),
        ],
      ),
    );
  }
}
