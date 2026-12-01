import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/playlist_repository.dart';
import 'playlist_detail_page.dart';
import 'playlist_dialogs.dart';

class PlaylistsPage extends ConsumerStatefulWidget {
  const PlaylistsPage({super.key});

  @override
  ConsumerState<PlaylistsPage> createState() => _PlaylistsPageState();
}

class _PlaylistsPageState extends ConsumerState<PlaylistsPage> {
  bool _newestFirst = true;

  Future<void> _createPlaylist() async {
    final result = await showPlaylistMetadataDialog(
      context,
      title: 'Nueva playlist de servicio',
      confirmLabel: 'Crear',
    );
    if (result == null || !mounted) return;
    final created = await ref
        .read(playlistRepositoryProvider)
        .create(
          ServicePlaylist(
            name: result.name,
            serviceDate: result.serviceDate,
            notes: result.notes,
          ),
        );
    if (!mounted || created.id == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlaylistDetailPage(
          playlistId: created.id!,
          initialPlaylist: created,
        ),
      ),
    );
  }

  Future<void> _duplicatePlaylist(ServicePlaylist playlist) async {
    final id = playlist.id;
    if (id == null) return;
    final result = await showPlaylistMetadataDialog(
      context,
      title: 'Duplicar playlist',
      confirmLabel: 'Duplicar',
      initialName: '${playlist.name} (copia)',
      initialDate: playlist.serviceDate.add(const Duration(days: 7)),
      initialNotes: playlist.notes,
    );
    if (result == null || !mounted) return;
    final copy = await ref
        .read(playlistRepositoryProvider)
        .duplicate(
          id,
          newName: result.name,
          newServiceDate: result.serviceDate,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Duplicada "${copy.name}" (${formatServiceDate(copy.serviceDate)})',
        ),
      ),
    );
  }

  Future<void> _deletePlaylist(ServicePlaylist playlist) async {
    final id = playlist.id;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar playlist'),
        content: Text('¿Seguro que quieres eliminar "${playlist.name}"?'),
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
    if (confirmed != true || !mounted) return;
    await ref.read(playlistRepositoryProvider).delete(id);
  }

  List<ServicePlaylist> _sorted(List<ServicePlaylist> playlists) {
    final list = [...playlists];
    list.sort((a, b) {
      final cmp = a.serviceDate.compareTo(b.serviceDate);
      if (cmp != 0) return _newestFirst ? -cmp : cmp;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final stream = ref.watch(playlistRepositoryProvider).watchAll();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Playlists por servicio'),
        actions: [
          IconButton(
            key: const Key('toggle-playlist-sort'),
            tooltip: _newestFirst
                ? 'Más recientes primero (toca para invertir)'
                : 'Más antiguas primero (toca para invertir)',
            icon: Icon(
              _newestFirst ? Icons.arrow_downward : Icons.arrow_upward,
            ),
            onPressed: () => setState(() => _newestFirst = !_newestFirst),
          ),
        ],
      ),
      body: StreamBuilder<List<ServicePlaylist>>(
        stream: stream,
        initialData: const [],
        builder: (context, snapshot) {
          final playlists = _sorted(snapshot.data ?? const []);
          if (playlists.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.queue_music, size: 56),
                    const SizedBox(height: 12),
                    const Text(
                      'No hay playlists guardadas todavía.\n'
                      'Crea la lista de canciones para el próximo domingo.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const Key('create-first-playlist'),
                      onPressed: _createPlaylist,
                      icon: const Icon(Icons.add),
                      label: const Text('Nueva playlist'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: playlists.length,
            itemBuilder: (context, index) {
              final playlist = playlists[index];
              final summary = playlist.items
                  .map((item) {
                    final title = item.song?.title ?? 'Canción #${item.songId}';
                    final key = item.effectiveKey;
                    return key != null ? '$title ($key)' : title;
                  })
                  .join(' · ');

              return Card(
                key: Key('playlist-card-${playlist.id ?? index}'),
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  leading: const CircleAvatar(
                    child: Icon(Icons.calendar_month),
                  ),
                  title: Text(
                    playlist.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${formatServiceDate(playlist.serviceDate)} · '
                        '${playlist.items.length} '
                        '${playlist.items.length == 1 ? 'canción' : 'canciones'}',
                      ),
                      if (summary.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: Key('duplicate-playlist-${playlist.id ?? index}'),
                        tooltip: 'Duplicar playlist',
                        icon: const Icon(Icons.copy),
                        onPressed: () => _duplicatePlaylist(playlist),
                      ),
                      IconButton(
                        key: Key('delete-playlist-${playlist.id ?? index}'),
                        tooltip: 'Eliminar playlist',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _deletePlaylist(playlist),
                      ),
                    ],
                  ),
                  onTap: playlist.id == null
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PlaylistDetailPage(
                              playlistId: playlist.id!,
                              initialPlaylist: playlist,
                            ),
                          ),
                        ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-playlist-button'),
        onPressed: _createPlaylist,
        icon: const Icon(Icons.add),
        label: const Text('Nueva playlist'),
      ),
    );
  }
}
