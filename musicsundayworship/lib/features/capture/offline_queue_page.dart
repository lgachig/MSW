import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../songs/song_review_correction_page.dart';
import 'offline_photo_queue.dart';
import 'privacy_consent_dialog.dart';

/// Pantalla dedicada para gestionar capturas guardadas en la cola offline.
class OfflineQueuePage extends ConsumerWidget {
  const OfflineQueuePage({super.key});

  Color _statusColor(QueueStatus status, Brightness brightness) =>
      switch (status) {
        QueueStatus.pending =>
          brightness == Brightness.dark
              ? Colors.amber.shade300
              : Colors.amber.shade800,
        QueueStatus.processing =>
          brightness == Brightness.dark
              ? Colors.blue.shade300
              : Colors.blue.shade700,
        QueueStatus.ready =>
          brightness == Brightness.dark
              ? Colors.green.shade300
              : Colors.green.shade700,
        QueueStatus.error =>
          brightness == Brightness.dark
              ? Colors.red.shade300
              : Colors.red.shade700,
      };

  Future<void> _syncQueue(BuildContext context, WidgetRef ref) async {
    final outcome = await ensureCloudAiConsent(context, ref);
    if (outcome == CloudAiConsentOutcome.accepted) {
      final processed = await ref
          .read(photoQueueProcessorProvider)
          .processPendingQueue();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            processed > 0
                ? 'Se procesaron $processed ${processed == 1 ? 'foto' : 'fotos'} de la cola.'
                : 'No hay capturas listas para sincronizar o sin conexión.',
          ),
        ),
      );
    } else if (context.mounted && outcome == CloudAiConsentOutcome.deviceOnly) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Modo "Solo en el dispositivo" activo. La cola no se subirá a la nube.',
          ),
        ),
      );
    }
  }

  Future<void> _confirmDeleteItem(
    BuildContext context,
    WidgetRef ref,
    PhotoQueueItem item,
  ) async {
    final confirmed = await showMswConfirmSheet(
      context: context,
      title: '¿Eliminar esta captura?',
      message: 'La captura pendiente se quitará de la cola offline.',
      confirmLabel: 'Eliminar captura',
    );
    if (confirmed) {
      await ref.read(photoQueueRepositoryProvider).delete(item.id);
    }
  }

  Future<void> _openReadyItem(BuildContext context, PhotoQueueItem item) async {
    final digitized = item.digitizedSong;
    if (digitized == null) return;
    await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => SongReviewCorrectionPage(
          imagePath: item.filePath,
          digitizedSong: digitized,
          initialSongTitle: item.songTitle,
          queueItemId: item.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueAsync = ref.watch(photoQueueStreamProvider);
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final brightness = theme.brightness;

    return Scaffold(
      appBar: AppBar(title: const Text('Cola offline')),
      body: queueAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) =>
            Center(child: Text('Error al cargar la cola: $err')),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(MswSpacing.lg),
                child: MswSurfaceCard(
                  padding: const EdgeInsets.all(MswSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: tokens.accentSoftBackground,
                          borderRadius: BorderRadius.circular(MswRadius.md),
                        ),
                        child: Icon(
                          Icons.cloud_done_outlined,
                          size: 28,
                          color: tokens.accentSoftForeground,
                        ),
                      ),
                      const SizedBox(height: MswSpacing.sm),
                      Text(
                        'Sin fotos pendientes',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: MswSpacing.xs),
                      Text(
                        'Las fotos que guardes sin internet aparecerán aquí para digitalizarlas cuando vuelvas a conectarte.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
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
                  'Digitalizaciones pendientes en el dispositivo',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.subtleText,
                  ),
                ),
                const SizedBox(height: MswSpacing.sm),
                MswSurfaceCard(
                  backgroundColor: tokens.accentSoftBackground,
                  borderColor: tokens.action.withValues(alpha: 0.28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${items.length} ${items.length == 1 ? 'foto pendiente' : 'fotos pendientes'}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: tokens.accentSoftForeground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'La foto se conserva hasta que puedas reintentar o revisarla.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: MswSpacing.sm),
                MswPrimaryButton(
                  key: const Key('offline-page-sync-button'),
                  icon: Icons.sync,
                  label: 'Sincronizar cola',
                  onPressed: () => _syncQueue(context, ref),
                ),
                const SizedBox(height: MswSpacing.md),
                for (final item in items) ...[
                  _buildQueueCard(
                    context,
                    ref,
                    item,
                    theme,
                    tokens,
                    brightness,
                  ),
                  const SizedBox(height: MswSpacing.sm),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildQueueCard(
    BuildContext context,
    WidgetRef ref,
    PhotoQueueItem item,
    ThemeData theme,
    MswThemeTokens tokens,
    Brightness brightness,
  ) {
    final statusColor = _statusColor(item.status, brightness);
    final title = item.songTitle?.isNotEmpty == true
        ? item.songTitle!
        : 'Foto #${item.id}';
    final hasFile = () {
      try {
        return File(item.filePath).existsSync();
      } catch (_) {
        return false;
      }
    }();

    return MswSurfaceCard(
      key: Key('offline-page-item-${item.id}'),
      padding: const EdgeInsets.all(MswSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(MswRadius.sm),
                child: hasFile
                    ? Image.file(
                        File(item.filePath),
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.image_outlined,
                          color: tokens.accentSoftForeground,
                        ),
                      )
                    : Container(
                        width: 44,
                        height: 44,
                        color: tokens.accentSoftBackground,
                        child: Icon(
                          Icons.photo_outlined,
                          color: tokens.accentSoftForeground,
                        ),
                      ),
              ),
              const SizedBox(width: MswSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    Text(
                      item.status == QueueStatus.error &&
                              item.errorMessage != null
                          ? 'Error: ${item.errorMessage}'
                          : 'Estado: ${item.status.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: MswSpacing.sm),
          Row(
            children: [
              if (item.status == QueueStatus.ready)
                Expanded(
                  child: MswSecondaryButton(
                    label: 'Revisar canción',
                    onPressed: () => _openReadyItem(context, item),
                  ),
                )
              else
                Expanded(
                  child: MswSecondaryButton(
                    icon: Icons.replay,
                    label: 'Reintentar digitalización',
                    onPressed: () async {
                      final outcome = await ensureCloudAiConsent(context, ref);
                      if (outcome == CloudAiConsentOutcome.accepted) {
                        await ref
                            .read(photoQueueProcessorProvider)
                            .retryItem(item);
                      }
                    },
                  ),
                ),
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                child: MswDestructiveButton(
                  label: 'Eliminar captura',
                  onPressed: () => _confirmDeleteItem(context, ref, item),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
