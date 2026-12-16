import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/privacy_consent_repository.dart';
import '../../theme/app_theme.dart';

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
/// chosen, displays the privacy notice dialog and persists the chosen option.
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
  final theme = Theme.of(context);
  final warnTones = AppTheme.statusTones(theme.brightness, Colors.amber);
  final result = await showDialog<CloudAiConsentOutcome>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => AlertDialog(
      key: const Key('cloud-ai-consent-dialog'),
      title: Row(
        children: [
          Icon(Icons.privacy_tip_outlined, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text('Aviso de privacidad e IA en la nube'),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (currentStatus == CloudAiConsentStatus.deviceOnly) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: warnTones.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: warnTones.border),
                ),
                child: Text(
                  'Actualmente tienes activo el modo "Solo en el dispositivo". No se envían fotos a la nube.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: warnTones.foreground,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            const Text(
              'Antes de subir tu foto a la nube:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              '• Si aceptas, se enviará únicamente la imagen recortada de la canción o medley al servidor seguro y al proveedor de IA configurado para extraer letra, acordes y estructura.',
            ),
            const SizedBox(height: 6),
            const Text(
              '• No se comparten tus demás canciones, playlists ni información personal.',
            ),
            const SizedBox(height: 6),
            const Text(
              '• Si prefieres no subir imágenes, elige "Solo en el dispositivo" para usar OCR local sin conexión.',
            ),
            const SizedBox(height: 10),
            Text(
              'Puedes cambiar esta decisión en cualquier momento desde Apariencia y privacidad.',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('consent-cancel-button'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(CloudAiConsentOutcome.cancelled),
          child: const Text('Cancelar'),
        ),
        OutlinedButton(
          key: const Key('consent-device-only-button'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(CloudAiConsentOutcome.deviceOnly),
          child: const Text('Solo en el dispositivo'),
        ),
        FilledButton(
          key: const Key('consent-accept-cloud-button'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(CloudAiConsentOutcome.accepted),
          child: const Text('Aceptar y subir con IA'),
        ),
      ],
    ),
  );
  return result ?? CloudAiConsentOutcome.cancelled;
}
