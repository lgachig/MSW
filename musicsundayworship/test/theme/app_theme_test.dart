import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/theme/app_theme.dart';
import 'package:musicsundayworship/theme/msw_components.dart';

void main() {
  group('MSW Design System - Bloque 1', () {
    test('defines exact dark and light color tokens', () {
      final light = AppTheme.light();
      final lightTokens = light.extension<MswThemeTokens>()!;
      expect(lightTokens.background, const Color(0xFFF8F9FA));
      expect(lightTokens.surface, const Color(0xFFFFFFFF));
      expect(lightTokens.border, const Color(0xFFDCE2EB));
      expect(lightTokens.action, const Color(0xFF4F7DF3));
      expect(lightTokens.chord, const Color(0xFF875000));
      expect(light.scaffoldBackgroundColor, const Color(0xFFF8F9FA));

      final dark = AppTheme.dark();
      final darkTokens = dark.extension<MswThemeTokens>()!;
      expect(darkTokens.background, const Color(0xFF0D0F12));
      expect(darkTokens.surface, const Color(0xFF161A22));
      expect(darkTokens.border, const Color(0xFF262C36));
      expect(darkTokens.action, const Color(0xFF4F7DF3));
      expect(darkTokens.chord, const Color(0xFFF59E0B));
      expect(dark.scaffoldBackgroundColor, const Color(0xFF0D0F12));
    });

    testWidgets('uses Inter for text and monospace for chords/tempo', (
      tester,
    ) async {
      late TextStyle? bodyStyle;
      late TextStyle chordStyle;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              bodyStyle = Theme.of(context).textTheme.bodyMedium;
              chordStyle = AppTheme.chordStyle(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(bodyStyle?.fontFamily, 'Inter');
      expect(chordStyle.fontFamily, 'monospace');
      expect(chordStyle.color, const Color(0xFF875000));
    });

    testWidgets('renders base components with >= 48x48 touch targets', (
      tester,
    ) async {
      var confirmResult = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Padding(
                padding: MswSpacing.pagePadding,
                child: Column(
                  children: [
                    MswPrimaryButton(label: 'Iniciar ensayo', onPressed: () {}),
                    const SizedBox(height: MswSpacing.xs),
                    MswSecondaryButton(label: 'Cancelar', onPressed: () {}),
                    const SizedBox(height: MswSpacing.xs),
                    MswDestructiveButton(label: 'Eliminar', onPressed: () {}),
                    const SizedBox(height: MswSpacing.xs),
                    MswActionTileCard(
                      title: 'Abrir hoja',
                      onTap: () async {
                        confirmResult = await showMswConfirmSheet(
                          context: context,
                          title: '¿Eliminar?',
                          message: 'Confirmación de prueba',
                          confirmLabel: 'Sí, eliminar',
                        );
                      },
                    ),
                    const SizedBox(height: MswSpacing.xs),
                    const MswMetaBadge(label: 'G', isChordOrPulse: true),
                    const SizedBox(height: MswSpacing.xs),
                    const MswTextField(label: 'Título'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final primarySize = tester.getSize(
        find.widgetWithText(FilledButton, 'Iniciar ensayo'),
      );
      expect(primarySize.height, greaterThanOrEqualTo(48));

      final tileSize = tester.getSize(find.byType(MswActionTileCard));
      expect(tileSize.height, greaterThanOrEqualTo(48));

      await tester.tap(find.text('Abrir hoja'));
      await tester.pumpAndSettle();

      expect(find.text('¿Eliminar?'), findsOneWidget);
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();
      expect(confirmResult, isTrue);
    });
  });
}
