import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/theme_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';

class ThemeSelectorScreen extends ConsumerWidget {
  final bool isEmbedded;

  const ThemeSelectorScreen({super.key, this.isEmbedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Escuta reativamente a paleta atual
    final activePalette = ref.watch(currentPaletteProvider);
    const allThemes = AppPalettes.allPalettes;
    final appBarActionColor = activePalette.isDark &&
            activePalette.primary.computeLuminance() < 0.22
        ? activePalette.textPrimary
        : activePalette.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Temas & Aparência'),
        automaticallyImplyLeading: !isEmbedded,
        actions: [
          if (!isEmbedded && Navigator.canPop(context))
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Concluir',
                style: TextStyle(
                  color: appBarActionColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Escolha a identidade visual do aplicativo. São 10 paletas oficiais com contraste calibrado.',
              style: TextStyle(fontSize: 11.5, color: activePalette.textMuted),
            ),
            const SizedBox(height: 16),

            // Lista dos 10 Temas
            for (final pal in allThemes)
              ThemeCard(
                palette: pal,
                isSelected: pal.id == activePalette.id,
                onSelect: () {
                  ref.read(themeProvider.notifier).setPaletteById(pal.id);
                  ScaffoldMessenger.of(context).clearSnackBars();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      duration: const Duration(milliseconds: 1200),
                      content: Text('Tema "${pal.name}" aplicado!'),
                    ),
                  );
                },
              ),

            const SizedBox(height: 12),
            if (!isEmbedded && Navigator.canPop(context)) ...[
              SafeArea(
                top: false,
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Confirmar e Concluir'),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Center(
              child: Text(
                'A preferência de tema é salva automaticamente neste dispositivo.',
                style: TextStyle(fontSize: 10, color: activePalette.textMuted),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
