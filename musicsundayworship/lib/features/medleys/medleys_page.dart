import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/medley_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar medley'),
        content: Text('¿Seguro que deseas eliminar "${medley.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(medleyRepositoryProvider).delete(id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stream = ref.watch(medleyRepositoryProvider).watchAll();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Medleys'),
        actions: [
          IconButton(
            key: const Key('medley-from-photo-button'),
            tooltip: 'Medley desde fotos (IA)',
            icon: const Icon(Icons.document_scanner),
            onPressed: () => _openFromPhoto(context),
          ),
        ],
      ),
      body: StreamBuilder<List<MedleyPlan>>(
        stream: stream,
        initialData: const [],
        builder: (context, snapshot) {
          final medleys = snapshot.data ?? const [];
          if (medleys.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.library_music, size: 56),
                    const SizedBox(height: 12),
                    const Text(
                      'Aún no tienes medleys creados.\n'
                      'Une varias canciones con puentes musicales y cambios de tono.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const Key('create-first-medley'),
                      onPressed: () => _openEditor(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Nuevo medley'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const Key('create-medley-from-photo-empty'),
                      onPressed: () => _openFromPhoto(context),
                      icon: const Icon(Icons.document_scanner),
                      label: const Text('Crear desde fotos (IA)'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: medleys.length,
            itemBuilder: (context, index) {
              final medley = medleys[index];
              final keyFlow = medley.keyProgressionLabel;
              return Card(
                key: Key('medley-card-${medley.id ?? index}'),
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.library_music)),
                  title: Text(
                    medley.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [
                      '${medley.segments.length} '
                          '${medley.segments.length == 1 ? 'canción' : 'canciones'}',
                      '${medley.tempo} BPM · ${medley.timeSignature}',
                      if (keyFlow.isNotEmpty) keyFlow,
                    ].join(' · '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: Key('play-medley-${medley.id ?? index}'),
                        tooltip: 'Ensayar medley',
                        icon: const Icon(
                          Icons.play_circle_filled,
                          color: Colors.green,
                        ),
                        onPressed: () => _playMedley(context, ref, medley),
                      ),
                      IconButton(
                        key: Key('delete-medley-${medley.id ?? index}'),
                        tooltip: 'Eliminar medley',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _deleteMedley(context, ref, medley),
                      ),
                    ],
                  ),
                  onTap: () => _openEditor(context, medley: medley),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-medley-button'),
        onPressed: () => _openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo medley'),
      ),
    );
  }
}
