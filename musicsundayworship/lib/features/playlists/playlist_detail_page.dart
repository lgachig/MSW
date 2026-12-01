import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/playlist_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../songs/song_detail_page.dart';
import 'playlist_dialogs.dart';
import 'playlist_setlist_page.dart';

class PlaylistDetailPage extends ConsumerStatefulWidget {
  const PlaylistDetailPage({
    super.key,
    required this.playlistId,
    this.initialPlaylist,
  });

  final int playlistId;
  final ServicePlaylist? initialPlaylist;

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  ServicePlaylist? _playlist;
  PreparedServicePlaylist? _prepared;
  bool _loading = true;
  String? _error;

  void _setPlaylistState(ServicePlaylist? playlist) {
    _playlist = playlist;
    _prepared = playlist == null
        ? null
        : PreparedServicePlaylist.fromPlaylist(playlist);
  }

  @override
  void initState() {
    super.initState();
    _setPlaylistState(widget.initialPlaylist);
    _loading = widget.initialPlaylist == null;
    _reload();
  }

  Future<void> _reload() async {
    try {
      final loaded = await ref
          .read(playlistRepositoryProvider)
          .read(widget.playlistId);
      if (!mounted) return;
      setState(() {
        _setPlaylistState(loaded);
        _loading = false;
        _error = loaded == null ? 'Playlist no encontrada' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _persistPlaylist(ServicePlaylist updated) async {
    final normalizedItems = [
      for (var i = 0; i < updated.items.length; i++)
        updated.items[i].copyWith(position: i),
    ];
    final toSave = updated.copyWith(items: normalizedItems);
    setState(() => _setPlaylistState(toSave));
    final saved = await ref.read(playlistRepositoryProvider).update(toSave);
    if (!mounted) return;
    setState(() => _setPlaylistState(saved));
  }

  Future<void> _editMetadata() async {
    final current = _playlist;
    if (current == null) return;
    final result = await showPlaylistMetadataDialog(
      context,
      title: 'Editar playlist',
      confirmLabel: 'Guardar',
      initialName: current.name,
      initialDate: current.serviceDate,
      initialNotes: current.notes,
    );
    if (result == null || !mounted) return;
    await _persistPlaylist(
      current.copyWith(
        name: result.name,
        serviceDate: result.serviceDate,
        notes: result.notes,
        clearNotes: result.notes == null,
      ),
    );
  }

  Future<void> _duplicatePlaylist() async {
    final current = _playlist;
    final id = current?.id;
    if (current == null || id == null) return;
    final result = await showPlaylistMetadataDialog(
      context,
      title: 'Duplicar playlist',
      confirmLabel: 'Duplicar',
      initialName: '${current.name} (copia)',
      initialDate: current.serviceDate.add(const Duration(days: 7)),
      initialNotes: current.notes,
    );
    if (result == null || !mounted) return;
    final copy = await ref.read(playlistRepositoryProvider).duplicate(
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
    if (copy.id != null) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => PlaylistDetailPage(
            playlistId: copy.id!,
            initialPlaylist: copy,
          ),
        ),
      );
    }
  }

  Future<void> _addSong() async {
    final current = _playlist;
    if (current == null) return;
    final songs = await ref.read(songRepositoryProvider).readAll();
    if (!mounted) return;
    final selected = await showModalBottomSheet<({SongDocument song, String? key})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SongPickerSheet(songs: songs),
    );
    if (selected == null || selected.song.id == null || !mounted) return;

    final newItem = PlaylistSongItem(
      songId: selected.song.id!,
      position: current.items.length,
      assignedKey: selected.key,
      song: selected.song,
    );
    await _persistPlaylist(
      current.copyWith(items: [...current.items, newItem]),
    );
  }

  Future<void> _pickAssignedKey(int index) async {
    final current = _playlist;
    if (current == null || index < 0 || index >= current.items.length) return;
    final item = current.items[index];
    final originalKey = item.song?.originalKey;

    final chosen = await showModalBottomSheet<({String? key, bool reset})>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tono para ${item.song?.title ?? 'la canción'}',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (originalKey != null && originalKey.trim().isNotEmpty)
                  ListTile(
                    key: const Key('reset-original-key-option'),
                    leading: const Icon(Icons.restore),
                    title: Text('Usar tono original ($originalKey)'),
                    selected: item.assignedKey == null,
                    onTap: () => Navigator.of(
                      sheetContext,
                    ).pop((key: originalKey, reset: true)),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final keyOption in playlistKeyOptions)
                      ChoiceChip(
                        key: Key('pick-key-$keyOption'),
                        label: Text(keyOption),
                        selected: item.effectiveKey == keyOption,
                        onSelected: (_) => Navigator.of(
                          sheetContext,
                        ).pop((key: keyOption, reset: false)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (chosen == null || !mounted) return;
    final updatedItems = [...current.items];
    updatedItems[index] = chosen.reset
        ? item.copyWith(clearAssignedKey: true)
        : item.copyWith(assignedKey: chosen.key);
    await _persistPlaylist(current.copyWith(items: updatedItems));
  }

  Future<void> _onReorderItem(int oldIndex, int newIndex) async {
    final current = _playlist;
    if (current == null) return;
    final updatedItems = [...current.items];
    final moved = updatedItems.removeAt(oldIndex);
    updatedItems.insert(newIndex, moved);
    await _persistPlaylist(current.copyWith(items: updatedItems));
  }

  Future<void> _removeItem(int index) async {
    final current = _playlist;
    if (current == null || index < 0 || index >= current.items.length) return;
    final updatedItems = [...current.items]..removeAt(index);
    await _persistPlaylist(current.copyWith(items: updatedItems));
  }

  @override
  Widget build(BuildContext context) {
    final playlist = _playlist;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(playlist?.name ?? 'Playlist'),
            if (playlist != null)
              Text(
                formatServiceDate(playlist.serviceDate),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          if (playlist != null) ...[
            IconButton(
              key: const Key('edit-playlist-info'),
              tooltip: 'Editar fecha y nombre',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _editMetadata,
            ),
            IconButton(
              key: const Key('detail-duplicate-playlist'),
              tooltip: 'Duplicar playlist',
              icon: const Icon(Icons.copy),
              onPressed: _duplicatePlaylist,
            ),
          ],
        ],
      ),
      body: _buildBody(context, playlist),
      floatingActionButton: playlist == null
          ? null
          : FloatingActionButton.extended(
              key: const Key('add-song-to-playlist'),
              onPressed: _addSong,
              icon: const Icon(Icons.add),
              label: const Text('Agregar canción'),
            ),
    );
  }

  Widget _buildBody(BuildContext context, ServicePlaylist? playlist) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (playlist == null) {
      return Center(child: Text(_error ?? 'Playlist no encontrada'));
    }

    final prepared =
        _prepared ?? PreparedServicePlaylist.fromPlaylist(playlist);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.event, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Servicio: ${formatServiceDate(playlist.serviceDate)}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            if (playlist.notes != null &&
                                playlist.notes!.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  playlist.notes!,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Chip(
                        label: Text(
                          '${playlist.items.length} '
                          '${playlist.items.length == 1 ? 'canción' : 'canciones'}',
                        ),
                      ),
                    ],
                  ),
                  if (playlist.items.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            prepared.transposedCount > 0
                                ? '${prepared.transposedCount} '
                                      '${prepared.transposedCount == 1 ? 'canción transpuesta' : 'canciones transpuestas'} '
                                      'al abrir'
                                : 'Todas las canciones en su tono original',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        FilledButton.tonalIcon(
                          key: const Key('open-transposed-setlist'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  PlaylistSetlistPage(prepared: prepared),
                            ),
                          ),
                          icon: const Icon(Icons.play_lesson, size: 18),
                          label: const Text('Ver repertorio transpuesto'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: playlist.items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No hay canciones en esta lista todavía.\n'
                      'Toca "Agregar canción" para armar el repertorio del servicio.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                  buildDefaultDragHandles: false,
                  itemCount: prepared.entries.length,
                  onReorderItem: _onReorderItem,
                  itemBuilder: (context, index) {
                    final entry = prepared.entries[index];
                    final item = entry.item;
                    final song = item.song;
                    final effectiveKey = entry.churchKey;
                    final diff = entry.semitoneDifference;
                    final hasCustomKey = (diff ?? 0) != 0;
                    final diffLabel = diff == null
                        ? null
                        : Transposer.formatSemitoneDifference(diff);

                    return Card(
                      key: ValueKey(item.id ?? 'pos_${index}_${item.songId}'),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              child: const Padding(
                                padding: EdgeInsets.only(right: 8),
                                child: Icon(Icons.drag_handle),
                              ),
                            ),
                            CircleAvatar(
                              radius: 14,
                              child: Text(
                                '${index + 1}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        title: Text(
                          song?.title ?? 'Canción #${item.songId}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.originalKey != null
                                  ? 'Original: ${entry.originalKey} · Iglesia: ${effectiveKey ?? '—'}'
                                  : (song?.author ?? 'Sin tono original'),
                            ),
                            if (diffLabel != null)
                              Text(
                                diffLabel,
                                key: Key('item-semitone-diff-$index'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: hasCustomKey
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                  color: hasCustomKey
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context).hintColor,
                                ),
                              ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ActionChip(
                              key: Key('item-key-button-$index'),
                              backgroundColor: hasCustomKey
                                  ? Theme.of(context).colorScheme.primaryContainer
                                  : null,
                              label: Text(
                                effectiveKey != null
                                    ? 'Tono: $effectiveKey'
                                    : 'Tono',
                              ),
                              onPressed: () => _pickAssignedKey(index),
                            ),
                            IconButton(
                              key: Key('remove-item-$index'),
                              tooltip: 'Quitar canción',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => _removeItem(index),
                            ),
                          ],
                        ),
                        onTap: song == null
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => SongDetailPage(
                                    song: song,
                                    initialTargetKey: effectiveKey,
                                  ),
                                ),
                              ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SongPickerSheet extends StatefulWidget {
  const _SongPickerSheet({required this.songs});

  final List<SongDocument> songs;

  @override
  State<_SongPickerSheet> createState() => _SongPickerSheetState();
}

class _SongPickerSheetState extends State<_SongPickerSheet> {
  String _query = '';
  String? _selectedKey;

  @override
  Widget build(BuildContext context) {
    final normalized = _query.trim().toLowerCase();
    final filtered = widget.songs.where((song) {
      if (normalized.isEmpty) return true;
      return song.title.toLowerCase().contains(normalized) ||
          (song.author?.toLowerCase().contains(normalized) ?? false);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Agregar canción al servicio',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('playlist-song-search'),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Buscar canción...',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('Tono original'),
                        selected: _selectedKey == null,
                        onSelected: (_) => setState(() => _selectedKey = null),
                      ),
                    ),
                    for (final keyOption in playlistKeyOptions)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(keyOption),
                          selected: _selectedKey == keyOption,
                          onSelected: (_) => setState(
                            () => _selectedKey =
                                _selectedKey == keyOption ? null : keyOption,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text('No hay canciones disponibles en la biblioteca.'),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final song = filtered[index];
                          final assigned = _selectedKey ?? song.originalKey;
                          return ListTile(
                            title: Text(song.title),
                            subtitle: Text(
                              [
                                if (song.author != null) song.author!,
                                if (song.originalKey != null)
                                  'Original: ${song.originalKey}',
                              ].join(' · '),
                            ),
                            trailing: assigned != null
                                ? Chip(label: Text(assigned))
                                : null,
                            onTap: () => Navigator.of(context).pop((
                              song: song,
                              key: _selectedKey ?? song.originalKey,
                            )),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
