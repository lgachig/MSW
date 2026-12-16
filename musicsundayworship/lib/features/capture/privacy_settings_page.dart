import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/privacy_consent_repository.dart';
import '../../data/theme_repository.dart';
import '../../theme/app_theme.dart';
import 'ai_activity_page.dart';

class PrivacySettingsPage extends ConsumerWidget {
  const PrivacySettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final statusAsync = ref.watch(cloudAiConsentProvider);
    final themeMode = ref.watch(appThemeModeProvider).value ?? ThemeMode.system;

    return Scaffold(
      appBar: AppBar(title: const Text('Apariencia y privacidad')),
      body: statusAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text('Error al cargar preferencia de privacidad: $err'),
        ),
        data: (current) {
          final isAllowed = current == CloudAiConsentStatus.accepted;
          final isDeviceOnly = current == CloudAiConsentStatus.deviceOnly;
          final statusPalette = AppTheme.statusTones(
            brightness,
            isAllowed
                ? Colors.green
                : isDeviceOnly
                ? Colors.blue
                : Colors.amber,
          );

          Future<void> selectStatus(CloudAiConsentStatus next) async {
            await ref.read(privacyConsentRepositoryProvider).saveStatus(next);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Preferencia actualizada: ${next.label}')),
            );
          }

          Future<void> selectThemeMode(ThemeMode mode) async {
            await ref.read(themeRepositoryProvider).saveThemeMode(mode);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Tema actualizado: ${mode.spanishLabel}')),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                key: const Key('appearance-theme-card'),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            brightness == Brightness.dark
                                ? Icons.dark_mode
                                : Icons.brightness_6_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Apariencia y modo oscuro (poca luz)',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Activa el tema oscuro para escenarios o iglesias con poca luz. También se adapta automáticamente al tamaño de texto del sistema.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        label: 'Selector de tema de apariencia',
                        child: SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<ThemeMode>(
                            key: const Key('theme-mode-selector'),
                            segments: const [
                              ButtonSegment<ThemeMode>(
                                value: ThemeMode.system,
                                icon: Icon(Icons.brightness_auto, size: 16),
                                label: Text('Sistema'),
                              ),
                              ButtonSegment<ThemeMode>(
                                value: ThemeMode.light,
                                icon: Icon(Icons.light_mode, size: 16),
                                label: Text('Claro'),
                              ),
                              ButtonSegment<ThemeMode>(
                                value: ThemeMode.dark,
                                icon: Icon(Icons.dark_mode, size: 16),
                                label: Text('Oscuro'),
                              ),
                            ],
                            selected: {themeMode},
                            onSelectionChanged: (selection) =>
                                selectThemeMode(selection.first),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                key: const Key('ai-privacy-status-card'),
                color: statusPalette.background,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(
                            isAllowed
                                ? Icons.cloud_done_outlined
                                : isDeviceOnly
                                ? Icons.phonelink_lock_outlined
                                : Icons.privacy_tip_outlined,
                            color: statusPalette.foreground,
                          ),
                          Text(
                            'Estado actual de envío de fotos',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: statusPalette.foreground,
                            ),
                          ),
                          Chip(
                            key: const Key('ai-privacy-status-chip'),
                            label: Text(
                              current.label,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        current.description,
                        style: TextStyle(color: statusPalette.foreground),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Elige cómo procesar las fotos de canciones y medleys:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 8),
              _ConsentOptionTile(
                tileKey: const Key('consent-option-device-only'),
                title: 'Solo en el dispositivo (OCR local)',
                subtitle:
                    'Nunca envía fotos al servidor ni a la IA en la nube. Toda la captura y detección ocurre localmente.',
                icon: Icons.phonelink_lock,
                selected: current == CloudAiConsentStatus.deviceOnly,
                onTap: () => selectStatus(CloudAiConsentStatus.deviceOnly),
              ),
              const SizedBox(height: 8),
              _ConsentOptionTile(
                tileKey: const Key('consent-option-accepted'),
                title: 'Permitir IA en la nube',
                subtitle:
                    'Envía únicamente las fotos recortadas al backend configurado cuando solicites análisis con IA.',
                icon: Icons.cloud_upload_outlined,
                selected: current == CloudAiConsentStatus.accepted,
                onTap: () => selectStatus(CloudAiConsentStatus.accepted),
              ),
              const SizedBox(height: 8),
              _ConsentOptionTile(
                tileKey: const Key('consent-option-undecided'),
                title: 'Preguntar en el próximo uso',
                subtitle:
                    'Restablece tu elección para volver a mostrar el aviso de privacidad antes de subir una foto.',
                icon: Icons.help_outline,
                selected: current == CloudAiConsentStatus.undecided,
                onTap: () => selectStatus(CloudAiConsentStatus.undecided),
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Resumen de privacidad',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '• Sin tu consentimiento explícito no se sube ninguna imagen ni se procesa la cola automática en la nube.\n'
                        '• El OCR en dispositivo, el editor manual, los medleys locales, el tempo y la estructura funcionan sin enviar datos fuera del teléfono.',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: const Key('privacy-open-ai-activity-button'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AiActivityPage(),
                          ),
                        ),
                        icon: const Icon(Icons.analytics_outlined),
                        label: const Text('Ver registro y límites de IA'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ConsentOptionTile extends StatelessWidget {
  const _ConsentOptionTile({
    required this.tileKey,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final Key tileKey;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: tileKey,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? theme.colorScheme.primary : Colors.grey.shade300,
          width: selected ? 2 : 1,
        ),
      ),
      child: ListTile(
        leading: Icon(
          icon,
          color: selected
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle),
        trailing: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          color: selected
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
        ),
        onTap: onTap,
      ),
    );
  }
}
