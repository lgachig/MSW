import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/medley_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../rehearsal/rehearsal_page.dart';
import 'medley_editor_page.dart';
import 'medley_from_photo_page.dart';

class MedleysPage extends ConsumerWidget {
  const MedleysPage({super.key});

  Future<void> _openEditor(
    BuildContext context, {
    MedleyPlan? medley,
  }) async {
    await Navigator.of(context).push<MedleyPlan>(
      MaterialPageRoute<MedleyPlan>(
        builder: (_) => MedleyEditorPage(initialMedley: medley),
      ),
    );
  }

  Future<void> _openFromPhoto(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const MedleyFromPhotoPage(),
      ),
    );
  }

  Future<void> _playMedley(
    BuildContext context,
    WidgetRef ref,
    MedleyPlan medley,
  ) async {
    final songs = await ref.read(songRepositoryProvider).readAll();
    if (!context.mounted) return;
    final byId = {
      for (final s in songs)
        if (s.id != null) s.id!: s,
    };
    final plan = compileMedleyToRehearsalPlan(medley, byId);
    final synthetic = medleyToRehearsalDocument(medley, plan);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RehearsalPage(
          song: synthetic,
          plan: plan,
        ),
      ),
    );
  }

  Future<void> _deleteMedley(
    BuildContext context,
    WidgetRef ref,
    MedleyPlan medley,
  ) async {
    final id = medley.id;
    if (id == null) return;
    final confirmed = await showMswConfirmSheet(
      context: context,
      title: '¿Eliminar medley?',
      message:
          'Se eliminará "${medley.name}". Las canciones seguirán en la Biblioteca.',
      confirmLabel: 'Eliminar medley',
    );
    if (confirmed) {
      await ref.read(medleyRepositoryProvider).delete(id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stream = ref.watch(medleyRepositoryProvider).watchAll();
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MswSpacing.md,
                MswSpacing.sm,
                MswSpacing.sm,
                MswSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: tokens.accentSoftBackground,
                          borderRadius: BorderRadius.circular(MswRadius.sm),
                        ),
                        child: Icon(
                          Icons.graphic_eq,
                          size: 16,
                          color: tokens.accentSoftForeground,
                        ),
                      ),
                      const SizedBox(width: MswSpacing.xs),
                      Text(
                        'MUSICSUNDAYWORSHIP',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: tokens.accentSoftForeground,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        key: const Key('medley-from-photo-button'),
                        tooltip: 'Medley desde fotos (IA)',
                        icon: Icon(
                          Icons.document_scanner_outlined,
                          color: tokens.accentSoftForeground,
                        ),
                        onPressed: () => _openFromPhoto(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: MswSpacing.xs),
                  Text('Medleys', style: theme.textTheme.displaySmall),
                  const SizedBox(height: 2),
                  Text(
                    'Encadena canciones sin perder el pulso.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: tokens.subtleText,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<MedleyPlan>>(
                stream: stream,
                initialData: const [],
                builder: (context, snapshot) {
                  final medleys = snapshot.data ?? const [];
                  if (medleys.isEmpty) {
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
                                  borderRadius: BorderRadius.circular(
                                    MswRadius.md,
                                  ),
                                ),
                                child: Icon(
                                  Icons.link,
                                  size: 26,
                                  color: tokens.accentSoftForeground,
                                ),
                              ),
                              const SizedBox(height: MswSpacing.sm),
                              Text(
                                'Sin medleys aún',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: MswSpacing.xs),
                              Text(
                                'Aún no tienes medleys creados.\n'
                                'Une varias canciones con puentes musicales y cambios de tono.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: MswSpacing.md),
                              MswPrimaryButton(
                                key: const Key('create-first-medley'),
                                icon: Icons.add,
                                label: 'Nuevo medley',
                                onPressed: () => _openEditor(context),
                              ),
                              const SizedBox(height: MswSpacing.xs),
                              MswSecondaryButton(
                                key: const Key('create-medley-from-photo-empty'),
                                icon: Icons.document_scanner_outlined,
                                label: 'Crear desde fotos (IA)',
                                onPressed: () => _openFromPhoto(context),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  final hero = medleys.first;
                  final remaining = medleys.skip(1).toList();

                  return Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(
                            MswSpacing.md,
                            MswSpacing.xs,
                            MswSpacing.md,
                            MswSpacing.md,
                          ),
                          children: [
                            _FeaturedMedleyCard(
                              medley: hero,
                              cardKey: Key('medley-card-${hero.id ?? 0}'),
                              playKey: Key('play-medley-${hero.id ?? 0}'),
                              deleteKey: Key('delete-medley-${hero.id ?? 0}'),
                              onTap: () => _openEditor(context, medley: hero),
                              onPlay: () => _playMedley(context, ref, hero),
                              onDelete: () =>
                                  _deleteMedley(context, ref, hero),
                            ),
                            const SizedBox(height: MswSpacing.md),
                            Row(
                              children: [
                                Text(
                                  'POPURRÍS GUARDADOS',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: tokens.accentSoftForeground,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${medleys.length} ${medleys.length == 1 ? 'medley' : 'medleys'}',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: MswSpacing.xs),
                            for (var i = 0; i < remaining.length; i++) ...[
                              _MedleyListRow(
                                medley: remaining[i],
                                cardKey: Key(
                                  'medley-card-${remaining[i].id ?? (i + 1)}',
                                ),
                                playKey: Key(
                                  'play-medley-${remaining[i].id ?? (i + 1)}',
                                ),
                                deleteKey: Key(
                                  'delete-medley-${remaining[i].id ?? (i + 1)}',
                                ),
                                onTap: () =>
                                    _openEditor(context, medley: remaining[i]),
                                onPlay: () =>
                                    _playMedley(context, ref, remaining[i]),
                                onDelete: () =>
                                    _deleteMedley(context, ref, remaining[i]),
                              ),
                              const SizedBox(height: MswSpacing.xs),
                            ],
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          MswSpacing.md,
                          MswSpacing.xs,
                          MswSpacing.md,
                          MswSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: MswPrimaryButton(
                                key: const Key('add-medley-button'),
                                icon: Icons.add,
                                label: 'Nuevo medley',
                                onPressed: () => _openEditor(context),
                              ),
                            ),
                            const SizedBox(width: MswSpacing.xs),
                            MswSurfaceCard(
                              padding: EdgeInsets.zero,
                              child: IconButton(
                                tooltip: 'Importar desde fotos (IA)',
                                icon: Icon(
                                  Icons.document_scanner_outlined,
                                  color: tokens.accentSoftForeground,
                                ),
                                onPressed: () => _openFromPhoto(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturedMedleyCard extends StatelessWidget {
  const _FeaturedMedleyCard({
    required this.medley,
    required this.cardKey,
    required this.playKey,
    required this.deleteKey,
    required this.onTap,
    required this.onPlay,
    required this.onDelete,
  });

  final MedleyPlan medley;
  final Key cardKey;
  final Key playKey;
  final Key deleteKey;
  final VoidCallback onTap;
  final VoidCallback onPlay;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final keyFlow = medley.keyProgressionLabel;

    return MswSurfaceCard(
      key: cardKey,
      backgroundColor: tokens.accentSoftBackground,
      borderColor: tokens.action.withValues(alpha: 0.28),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'EN SECUENCIA',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              IconButton(
                key: playKey,
                tooltip: 'Ensayar medley',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.play_circle_filled,
                  color: tokens.accentSoftForeground,
                ),
                onPressed: onPlay,
              ),
              IconButton(
                key: deleteKey,
                tooltip: 'Eliminar medley',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: tokens.destructive,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: MswSpacing.xxs),
          Text(medley.name, style: theme.textTheme.headlineMedium),
          const SizedBox(height: MswSpacing.xxs),
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    '${medley.segments.length} '
                        '${medley.segments.length == 1 ? 'canción' : 'canciones'}',
                    '${medley.tempo} BPM · ${medley.timeSignature}',
                    if (keyFlow.isNotEmpty) keyFlow,
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.accentSoftForeground,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, color: tokens.accentSoftForeground),
            ],
          ),
        ],
      ),
    );
  }
}

class _MedleyListRow extends StatelessWidget {
  const _MedleyListRow({
    required this.medley,
    required this.cardKey,
    required this.playKey,
    required this.deleteKey,
    required this.onTap,
    required this.onPlay,
    required this.onDelete,
  });

  final MedleyPlan medley;
  final Key cardKey;
  final Key playKey;
  final Key deleteKey;
  final VoidCallback onTap;
  final VoidCallback onPlay;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final keyFlow = medley.keyProgressionLabel;

    return MswSurfaceCard(
      key: cardKey,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: MswSpacing.sm,
        vertical: MswSpacing.sm,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tokens.accentSoftBackground,
              borderRadius: BorderRadius.circular(MswRadius.sm),
            ),
            child: Icon(
              Icons.music_note,
              size: 20,
              color: tokens.accentSoftForeground,
            ),
          ),
          const SizedBox(width: MswSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  medley.name,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  [
                    '${medley.segments.length} '
                        '${medley.segments.length == 1 ? 'canción' : 'canciones'}',
                    '${medley.tempo} BPM · ${medley.timeSignature}',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (keyFlow.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: MswSpacing.xs),
              child: Text(
                keyFlow,
                style: AppTheme.monoStyle(
                  context,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: tokens.chord,
                ),
              ),
            ),
          IconButton(
            key: playKey,
            tooltip: 'Ensayar medley',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.play_circle_filled,
              color: tokens.accentSoftForeground,
            ),
            onPressed: onPlay,
          ),
          IconButton(
            key: deleteKey,
            tooltip: 'Eliminar medley',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.delete_outline,
              size: 18,
              color: tokens.destructive,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
