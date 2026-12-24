import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/privacy_consent_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';

enum CloudAiConsentOutcome { accepted, deviceOnly, cancelled }

Future<CloudAiConsentStatus> _safeReadConsent(
  PrivacyConsentRepository repo,
) async {
  try {
    return await repo.readStatus();
  } on MissingPluginException {
    return CloudAiConsentStatus.undecided;
  }
}

Future<void> _safeSaveConsent(
  PrivacyConsentRepository repo,
  CloudAiConsentStatus status,
) async {
  try {
    await repo.saveStatus(status);
  } on MissingPluginException {
    // Allow legacy widget tests without SQLite platform channels to proceed.
  }
}

/// Checks whether the user consented to upload cropped photos to the cloud AI
/// backend. On first use (`undecided`) or when `deviceOnly` was previously
/// chosen, displays the privacy notice sheet and persists the chosen option.
Future<CloudAiConsentOutcome> ensureCloudAiConsent(
  BuildContext context,
  WidgetRef ref,
) async {
  final repo = ref.read(privacyConsentRepositoryProvider);
  final currentStatus = await _safeReadConsent(repo);
  if (currentStatus == CloudAiConsentStatus.accepted) {
    return CloudAiConsentOutcome.accepted;
  }
  if (!context.mounted) return CloudAiConsentOutcome.cancelled;

  final outcome = await showCloudAiConsentDialog(
    context,
    currentStatus: currentStatus,
  );
  if (outcome == CloudAiConsentOutcome.accepted) {
    await _safeSaveConsent(repo, CloudAiConsentStatus.accepted);
  } else if (outcome == CloudAiConsentOutcome.deviceOnly) {
    await _safeSaveConsent(repo, CloudAiConsentStatus.deviceOnly);
  }
  return outcome;
}

/// Presents the first-use / re-confirmation privacy notice before any photo
/// leaves the device.
Future<CloudAiConsentOutcome> showCloudAiConsentDialog(
  BuildContext context, {
  CloudAiConsentStatus currentStatus = CloudAiConsentStatus.undecided,
}) async {
  final result = await showMswBottomSheet<CloudAiConsentOutcome>(
    context: context,
    title: 'Procesamiento en la nube',
    subtitle: 'Aviso de privacidad e IA en la nube.',
    closeButtonKey: const Key('consent-cancel-button'),
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final tokens = AppTheme.tokensOf(sheetCtx);
      final warnTones = AppTheme.statusTones(theme.brightness, Colors.amber);

      return Column(
        key: const Key('cloud-ai-consent-dialog'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (currentStatus == CloudAiConsentStatus.deviceOnly) ...[
            MswSurfaceCard(
              backgroundColor: warnTones.background,
              borderColor: warnTones.border,
              padding: const EdgeInsets.all(MswSpacing.sm),
              child: Text(
                'Actualmente tienes activo el modo "Solo en el dispositivo". No se envían fotos a la nube.',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: warnTones.foreground,
                ),
              ),
            ),
            const SizedBox(height: MswSpacing.sm),
          ],
          MswSurfaceCard(
            padding: const EdgeInsets.all(MswSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Antes de subir tu foto a la nube:',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: MswSpacing.xs),
                Text(
                  '• Si aceptas, se enviará únicamente la imagen recortada de la canción o medley al servidor seguro y al proveedor de IA configurado para extraer letra, acordes y estructura.\n'
                  '• No se comparten tus demás canciones, playlists ni información personal.\n'
                  '• Si prefieres no subir imágenes, elige "Solo en el dispositivo" para usar OCR local sin conexión.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.xs),
          Text(
            'Puedes cambiar esta decisión en cualquier momento desde Apariencia y privacidad.',
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.subtleText),
          ),
          const SizedBox(height: MswSpacing.md),
          MswSecondaryButton(
            key: const Key('consent-device-only-button'),
            label: 'Solo en el dispositivo',
            onPressed: () => Navigator.of(
              sheetCtx,
            ).pop(CloudAiConsentOutcome.deviceOnly),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswPrimaryButton(
            key: const Key('consent-accept-cloud-button'),
            label: 'Aceptar y subir con IA',
            onPressed: () => Navigator.of(
              sheetCtx,
            ).pop(CloudAiConsentOutcome.accepted),
          ),
        ],
      );
    },
  );
  return result ?? CloudAiConsentOutcome.cancelled;
}
