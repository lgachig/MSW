import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai_server_repository.dart';
import '../../data/privacy_consent_repository.dart';
import '../../data/theme_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import 'ai_activity_page.dart';
import 'offline_photo_queue.dart';
import 'offline_queue_page.dart';
import 'remote_digitize_service.dart';

/// Versión pública y build sincronizados con `pubspec.yaml`.
class AppVersionInfo {
  const AppVersionInfo._();

  static const String version = '1.1.1';
  static const String buildNumber = '3';
  static const String fullVersion = '$version+$buildNumber';
  static const String displayLabel = 'v$version (build $buildNumber)';
}

class PrivacySettingsPage extends ConsumerWidget {
  const PrivacySettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final brightness = theme.brightness;
    final statusAsync = ref.watch(cloudAiConsentProvider);
    final themeMode = ref.watch(appThemeModeProvider).value ?? ThemeMode.system;
    final queueItems =
        ref.watch(photoQueueStreamProvider).value ?? const <PhotoQueueItem>[];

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

          return SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                MswSpacing.md,
                MswSpacing.xs,
                MswSpacing.md,
                MswSpacing.lg,
              ),
              children: [
                Text(
                  'Personaliza MSW y controla tus datos.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.subtleText,
                  ),
                ),
                const SizedBox(height: MswSpacing.md),
                Text(
                  'APARIENCIA',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                MswSurfaceCard(
                  key: const Key('appearance-theme-card'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            brightness == Brightness.dark
                                ? Icons.dark_mode
                                : Icons.brightness_6_outlined,
                            color: tokens.accentSoftForeground,
                          ),
                          const SizedBox(width: MswSpacing.xs),
                          Expanded(
                            child: Text(
                              'Apariencia y modo oscuro (poca luz)',
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: MswSpacing.xxs),
                      Text(
                        'Activa el tema oscuro para escenarios o iglesias con poca luz. También se adapta automáticamente al tamaño de texto del sistema.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: MswSpacing.sm),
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
                const SizedBox(height: MswSpacing.md),
                Text(
                  'PROCESAMIENTO',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                MswSurfaceCard(
                  key: const Key('ai-privacy-status-card'),
                  backgroundColor: statusPalette.background,
                  borderColor: statusPalette.border,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: MswSpacing.xs,
                        runSpacing: MswSpacing.xxs,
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
                              color: statusPalette.foreground,
                              fontWeight: FontWeight.w700,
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
                      const SizedBox(height: MswSpacing.xs),
                      Text(
                        current.description,
                        style: TextStyle(color: statusPalette.foreground),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: MswSpacing.sm),
                Text(
                  'Elige cómo procesar las fotos de canciones y medleys:',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: MswSpacing.xs),
                _ConsentOptionTile(
                  tileKey: const Key('consent-option-device-only'),
                  title: 'Solo en el dispositivo (OCR local)',
                  subtitle:
                      'Nunca envía fotos al servidor ni a la IA en la nube. Toda la captura y detección ocurre localmente.',
                  icon: Icons.phonelink_lock,
                  selected: current == CloudAiConsentStatus.deviceOnly,
                  onTap: () => selectStatus(CloudAiConsentStatus.deviceOnly),
                ),
                const SizedBox(height: MswSpacing.xs),
                _ConsentOptionTile(
                  tileKey: const Key('consent-option-accepted'),
                  title: 'Permitir IA en la nube',
                  subtitle:
                      'Envía únicamente las fotos recortadas al backend configurado cuando solicites análisis con IA.',
                  icon: Icons.cloud_upload_outlined,
                  selected: current == CloudAiConsentStatus.accepted,
                  onTap: () => selectStatus(CloudAiConsentStatus.accepted),
                ),
                const SizedBox(height: MswSpacing.xs),
                _ConsentOptionTile(
                  tileKey: const Key('consent-option-undecided'),
                  title: 'Preguntar en el próximo uso',
                  subtitle:
                      'Restablece tu elección para volver a mostrar el aviso de privacidad antes de subir una foto.',
                  icon: Icons.help_outline,
                  selected: current == CloudAiConsentStatus.undecided,
                  onTap: () => selectStatus(CloudAiConsentStatus.undecided),
                ),
                const SizedBox(height: MswSpacing.md),
                MswActionTileCard(
                  key: const Key('privacy-open-ai-activity-button'),
                  title: 'Actividad IA',
                  subtitle: 'Ver registro y límites de IA',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AiActivityPage(),
                    ),
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                MswActionTileCard(
                  key: const Key('privacy-open-offline-queue-button'),
                  title: 'Gestionar cola offline',
                  subtitle: queueItems.isEmpty
                      ? 'Sin fotos pendientes de digitalizar.'
                      : '${queueItems.length} ${queueItems.length == 1 ? 'foto pendiente' : 'fotos pendientes'} de digitalizar.',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const OfflineQueuePage(),
                    ),
                  ),
                ),
                const SizedBox(height: MswSpacing.md),
                Text(
                  'SERVIDOR IA (ENLACE REMOTO)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                const _AiServerConfigCard(),
                const SizedBox(height: MswSpacing.md),
                Text(
                  'ACERCA DE LA APP',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                MswActionTileCard(
                  key: const Key('app-version-card'),
                  title: 'Versión de Music Sunday Worship',
                  subtitle: AppVersionInfo.displayLabel,
                  onTap: () => _openChangelogSheet(context),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openChangelogSheet(BuildContext context) async {
    await showMswBottomSheet<void>(
      context: context,
      title: 'Notas de versión',
      subtitle: 'Music Sunday Worship · ${AppVersionInfo.displayLabel}',
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MswSurfaceCard(
              padding: const EdgeInsets.all(MswSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('v1.1.1 (build 3)', style: theme.textTheme.titleSmall),
                  const SizedBox(height: MswSpacing.xxs),
                  Text(
                    '• URL del servidor de IA editable y verificable desde Ajustes y privacidad sin recompilar.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: MswSpacing.xs),
            MswSurfaceCard(
              padding: const EdgeInsets.all(MswSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('v1.1.0 (build 2)', style: theme.textTheme.titleSmall),
                  const SizedBox(height: MswSpacing.xxs),
                  Text(
                    '• Rediseño completo en modo Claro y Oscuro con fuente Inter sin conexión.\n'
                    '• Navegación inferior (Biblioteca, Playlists, Medleys) y Modo Escenario.\n'
                    '• Cola offline dedicada, hojas modales y detección automática de secciones.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: MswSpacing.xs),
            MswSurfaceCard(
              padding: const EdgeInsets.all(MswSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('v1.0.0 (build 1)', style: theme.textTheme.titleSmall),
                  const SizedBox(height: MswSpacing.xxs),
                  Text(
                    '• Biblioteca local, transposición, arreglos, estructura, metrónomo, setlists, medleys y digitalización OCR/IA.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: MswSpacing.md),
            MswPrimaryButton(
              label: 'Cerrar',
              onPressed: () => Navigator.of(sheetCtx).pop(),
            ),
          ],
        );
      },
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
    final tokens = AppTheme.tokensOf(context);

    return MswSurfaceCard(
      key: tileKey,
      backgroundColor:
          selected ? tokens.accentSoftBackground : tokens.surface,
      borderColor: selected ? tokens.action : tokens.border,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: MswSpacing.sm,
        vertical: MswSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              icon,
              color: selected ? tokens.accentSoftForeground : tokens.subtleText,
            ),
          ),
          const SizedBox(width: MswSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: selected ? tokens.accentSoftForeground : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: MswSpacing.xs),
          Icon(
            selected
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: selected ? tokens.accentSoftForeground : tokens.subtleText,
          ),
        ],
      ),
    );
  }
}

class _AiServerConfigCard extends ConsumerStatefulWidget {
  const _AiServerConfigCard();

  @override
  ConsumerState<_AiServerConfigCard> createState() =>
      _AiServerConfigCardState();
}

class _AiServerConfigCardState extends ConsumerState<_AiServerConfigCard> {
  final _urlController = TextEditingController();
  bool _dirty = false;
  bool _testing = false;
  bool? _lastCheckOk;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _urlController.text = normalizeAiServerUrl(
      AiServerRepository.compileTimeDefaultUrl,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _saveUrl() async {
    final normalized = normalizeAiServerUrl(_urlController.text);
    if (normalized.isNotEmpty) {
      final uri = Uri.tryParse(normalized);
      if (uri == null ||
          !uri.hasAuthority ||
          (uri.scheme != 'https' && uri.scheme != 'http')) {
        setState(() {
          _lastCheckOk = false;
          _statusMessage =
              'Ingresa una URL válida (por ejemplo https://...devtunnels.ms).';
        });
        return;
      }
    }
    await ref.read(aiServerRepositoryProvider).saveBaseUrl(normalized);
    if (!mounted) return;
    setState(() {
      _dirty = false;
      _urlController.text = normalized.isNotEmpty
          ? normalized
          : normalizeAiServerUrl(AiServerRepository.compileTimeDefaultUrl);
      _lastCheckOk = true;
      _statusMessage = normalized.isEmpty
          ? 'URL restablecida al valor predeterminado.'
          : 'URL guardada en el teléfono.';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_statusMessage!)),
    );
  }

  Future<void> _testConnection() async {
    final candidate = normalizeAiServerUrl(_urlController.text);
    setState(() {
      _testing = true;
      _statusMessage = null;
      _lastCheckOk = null;
    });
    try {
      final service = ref.read(remoteDigitizeServiceProvider);
      if (service is HttpRemoteDigitizeService) {
        await service.checkHealth(overrideUrl: candidate);
      } else {
        await HttpRemoteDigitizeService(
          baseUrl: candidate,
        ).checkHealth(overrideUrl: candidate);
      }
      if (!mounted) return;
      setState(() {
        _testing = false;
        _lastCheckOk = true;
        _statusMessage = 'Servidor IA conectado correctamente (/health ok).';
      });
    } on DigitizeException catch (error) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _lastCheckOk = false;
        _statusMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _lastCheckOk = false;
        _statusMessage = 'No se pudo probar la conexión: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final savedUrlAsync = ref.watch(aiServerUrlProvider);
    final savedUrl = savedUrlAsync.value;
    if (!_dirty && savedUrl != null && _urlController.text != savedUrl) {
      _urlController.text = savedUrl;
    }

    return MswSurfaceCard(
      key: const Key('ai-server-config-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Si cambia el enlace público de tu servidor en la computadora, pégalo aquí sin volver a instalar la app.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: MswSpacing.sm),
          TextField(
            key: const Key('ai-server-url-input'),
            controller: _urlController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            style: AppTheme.monoStyle(context, fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'URL del servidor IA',
              hintText: 'https://tu-tunel.devtunnels.ms',
            ),
            onChanged: (_) => _dirty = true,
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: MswSpacing.xs),
            Text(
              _statusMessage!,
              key: const Key('ai-server-status-text'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: _lastCheckOk == true
                    ? (theme.brightness == Brightness.dark
                          ? Colors.green.shade300
                          : Colors.green.shade700)
                    : tokens.destructive,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: MswSpacing.sm),
          Row(
            children: [
              Expanded(
                child: MswSecondaryButton(
                  key: const Key('test-ai-server-url-button'),
                  icon: _testing ? null : Icons.wifi_tethering,
                  label: _testing ? 'Probando…' : 'Probar',
                  onPressed: _testing ? null : _testConnection,
                ),
              ),
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                child: MswPrimaryButton(
                  key: const Key('save-ai-server-url-button'),
                  icon: Icons.save_outlined,
                  label: 'Guardar URL',
                  onPressed: _saveUrl,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
