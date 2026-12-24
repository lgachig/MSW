import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/playlist_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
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
      title: 'Editar datos',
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
      confirmLabel: 'Crear copia',
      initialName: '${current.name} (copia)',
      initialDate: current.serviceDate.add(const Duration(days: 7)),
      initialNotes: current.notes,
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
    if (copy.id != null) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              PlaylistDetailPage(playlistId: copy.id!, initialPlaylist: copy),
        ),
      );
    }
  }

  Future<void> _addSong() async {
    final current = _playlist;
    if (current == null) return;
    final songs = await ref.read(songRepositoryProvider).readAll();
    if (!mounted) return;
    final selected =
        await showMswBottomSheet<({SongDocument song, String? key})>(
          context: context,
          title: 'Agregar al repertorio',
          subtitle: 'Elige una canción y su tono para este servicio.',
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

    final chosen = await showMswBottomSheet<({String? key, bool reset})>(
      context: context,
      title: 'Cambiar tono',
      subtitle: item.song?.title ?? 'Canción',
      builder: (sheetContext) {
        final tokens = AppTheme.tokensOf(sheetContext);
        final theme = Theme.of(sheetContext);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (originalKey != null && originalKey.trim().isNotEmpty) ...[
              MswActionTileCard(
                key: const Key('reset-original-key-option'),
                title: 'Usar tono original ($originalKey)',
                subtitle: item.assignedKey == null
                    ? 'Seleccionado actualmente'
                    : null,
                onTap: () => Navigator.of(
                  sheetContext,
                ).pop((key: originalKey, reset: true)),
              ),
              const SizedBox(height: MswSpacing.sm),
            ],
            Wrap(
              spacing: MswSpacing.xs,
              runSpacing: MswSpacing.xs,
              children: [
                for (final keyOption in playlistKeyOptions)
                  _KeyChoicePill(
                    key: Key('pick-key-$keyOption'),
                    label: keyOption,
                    selected: item.effectiveKey == keyOption,
                    accentForeground: tokens.accentSoftForeground,
                    accentBackground: tokens.accentSoftBackground,
                    surface: tokens.surface,
                    border: tokens.border,
                    textTheme: theme.textTheme,
                    onTap: () => Navigator.of(
                      sheetContext,
                    ).pop((key: keyOption, reset: false)),
                  ),
              ],
            ),
          ],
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

  Future<void> _openItemMenu(int index) async {
    final current = _playlist;
    if (current == null || index < 0 || index >= current.items.length) return;
    final action = await showMswBottomSheet<String>(
      context: context,
      title: 'Ítem del repertorio',
      subtitle: current.name,
      builder: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MswActionTileCard(
            title: 'Cambiar tono',
            onTap: () => Navigator.of(sheetCtx).pop('key'),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswActionTileCard(
            title: 'Quitar de la playlist',
            subtitle: 'Se mantiene en la Biblioteca.',
            destructive: true,
            onTap: () => Navigator.of(sheetCtx).pop('remove'),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswSecondaryButton(
            label: 'Cancelar',
            onPressed: () => Navigator.of(sheetCtx).pop(),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'key') {
      await _pickAssignedKey(index);
    } else if (action == 'remove') {
      await _removeItem(index);
    }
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

  void _openSetlist(PreparedServicePlaylist prepared) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlaylistSetlistPage(prepared: prepared),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playlist = _playlist;
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          playlist == null ? 'Playlist' : formatServiceDate(playlist.serviceDate),
          style: theme.textTheme.bodySmall,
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
              icon: const Icon(Icons.copy_outlined),
              onPressed: _duplicatePlaylist,
            ),
          ],
        ],
      ),
      body: _buildBody(context, playlist, theme, tokens),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ServicePlaylist? playlist,
    ThemeData theme,
    MswThemeTokens tokens,
  ) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (playlist == null) {
      return Center(child: Text(_error ?? 'Playlist no encontrada'));
    }

    final prepared =
        _prepared ?? PreparedServicePlaylist.fromPlaylist(playlist);

    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MswSpacing.md,
              MswSpacing.xs,
              MswSpacing.md,
              MswSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(playlist.name, style: theme.textTheme.displaySmall),
                const SizedBox(height: MswSpacing.xxs),
                Row(
                  children: [
                    MswMetaBadge(
                      label:
                          '${playlist.items.length} ${playlist.items.length == 1 ? 'canción' : 'canciones'}',
                    ),
                    const SizedBox(width: MswSpacing.xs),
                    Expanded(
                      child: Text(
                        prepared.transposedCount > 0
                            ? '${prepared.transposedCount} '
                                  '${prepared.transposedCount == 1 ? 'canción transpuesta' : 'canciones transpuestas'} '
                                  'al abrir'
                            : 'Todas las canciones en su tono original',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                if (playlist.notes != null &&
                    playlist.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: MswSpacing.xs),
                  Text(playlist.notes!, style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: MswSpacing.sm),
                Row(
                  children: [
                    if (playlist.items.isNotEmpty) ...[
                      Expanded(
                        child: MswActionTileCard(
                          title: 'Vista compacta de setlist',
                          onTap: () => _openSetlist(prepared),
                        ),
                      ),
                      const SizedBox(width: MswSpacing.xs),
                    ],
                    Expanded(
                      child: MswSecondaryButton(
                        key: const Key('add-song-to-playlist'),
                        icon: Icons.add,
                        label: 'Agregar canción',
                        onPressed: _addSong,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (playlist.items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MswSpacing.md,
                MswSpacing.xs,
                MswSpacing.md,
                MswSpacing.xs,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'ORDEN DEL SERVICIO',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          Expanded(
            child: playlist.items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(MswSpacing.lg),
                      child: MswSurfaceCard(
                        padding: const EdgeInsets.all(MswSpacing.lg),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.playlist_add,
                              size: 40,
                              color: tokens.accentSoftForeground,
                            ),
                            const SizedBox(height: MswSpacing.sm),
                            Text(
                              'No hay canciones en esta lista todavía.\n'
                              'Toca "Agregar canción" para armar el repertorio del servicio.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      MswSpacing.md,
                      0,
                      MswSpacing.md,
                      MswSpacing.md,
                    ),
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

                      return Padding(
                        key: ValueKey(item.id ?? 'pos_${index}_${item.songId}'),
                        padding: const EdgeInsets.only(bottom: MswSpacing.xs),
                        child: MswSurfaceCard(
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: MswSpacing.sm,
                            vertical: MswSpacing.sm,
                          ),
                          child: Row(
                            children: [
                              ReorderableDragStartListener(
                                index: index,
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    right: MswSpacing.xs,
                                  ),
                                  child: Icon(
                                    Icons.drag_handle,
                                    color: tokens.subtleText,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 26,
                                child: Text(
                                  (index + 1).toString().padLeft(2, '0'),
                                  style: AppTheme.monoStyle(
                                    context,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.accentSoftForeground,
                                  ),
                                ),
                              ),
                              const SizedBox(width: MswSpacing.xs),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      song?.title ?? 'Canción #${item.songId}',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    Text(
                                      entry.originalKey != null
                                          ? 'Original: ${entry.originalKey} · Iglesia: ${effectiveKey ?? '—'}'
                                          : (song?.author ?? 'Sin tono original'),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                    if (diffLabel != null)
                                      Text(
                                        diffLabel,
                                        key: Key('item-semitone-diff-$index'),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: hasCustomKey
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                              color: hasCustomKey
                                                  ? tokens.accentSoftForeground
                                                  : tokens.subtleText,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              ActionChip(
                                key: Key('item-key-button-$index'),
                                backgroundColor: hasCustomKey
                                    ? tokens.accentSoftBackground
                                    : tokens.surface,
                                side: BorderSide(
                                  color: hasCustomKey
                                      ? tokens.action
                                      : tokens.border,
                                ),
                                label: Text(
                                  effectiveKey != null
                                      ? 'Tono: $effectiveKey'
                                      : 'Tono',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: hasCustomKey
                                        ? tokens.accentSoftForeground
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                                onPressed: () => _pickAssignedKey(index),
                              ),
                              IconButton(
                                key: Key('remove-item-$index'),
                                tooltip: 'Quitar canción',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.close,
                                  size: 18,
                                  color: tokens.subtleText,
                                ),
                                onPressed: () => _removeItem(index),
                              ),
                              IconButton(
                                tooltip: 'Opciones de ítem',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.more_horiz,
                                  size: 18,
                                  color: tokens.subtleText,
                                ),
                                onPressed: () => _openItemMenu(index),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (playlist.items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MswSpacing.md,
                MswSpacing.xs,
                MswSpacing.md,
                MswSpacing.sm,
              ),
              child: MswPrimaryButton(
                key: const Key('open-transposed-setlist'),
                icon: Icons.play_arrow_rounded,
                label: 'Iniciar setlist',
                onPressed: () => _openSetlist(prepared),
              ),
            ),
        ],
      ),
    );
  }
}

class _KeyChoicePill extends StatelessWidget {
  const _KeyChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.accentForeground,
    required this.accentBackground,
    required this.surface,
    required this.border,
    required this.textTheme,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accentForeground;
  final Color accentBackground;
  final Color surface;
  final Color border;
  final TextTheme textTheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? accentBackground : surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.md,
            vertical: MswSpacing.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? accentForeground : border,
            ),
          ),
          child: Text(
            label,
            style: textTheme.labelLarge?.copyWith(
              color: selected ? accentForeground : null,
            ),
          ),
        ),
      ),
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
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final normalized = _query.trim().toLowerCase();
    final filtered = widget.songs.where((song) {
      if (normalized.isEmpty) return true;
      return song.title.toLowerCase().contains(normalized) ||
          (song.author?.toLowerCase().contains(normalized) ?? false);
    }).toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.58,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('playlist-song-search'),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar canción...',
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: MswSpacing.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: MswSpacing.xxs),
                  child: ChoiceChip(
                    label: const Text('Tono original'),
                    selected: _selectedKey == null,
                    onSelected: (_) => setState(() => _selectedKey = null),
                  ),
                ),
                for (final keyOption in playlistKeyOptions)
                  Padding(
                    padding: const EdgeInsets.only(right: MswSpacing.xxs),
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
          const SizedBox(height: MswSpacing.xs),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No hay canciones disponibles en la biblioteca.',
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: MswSpacing.xs),
                    itemBuilder: (context, index) {
                      final song = filtered[index];
                      final assigned = _selectedKey ?? song.originalKey;
                      return MswSurfaceCard(
                        onTap: () => Navigator.of(context).pop((
                          song: song,
                          key: _selectedKey ?? song.originalKey,
                        )),
                        padding: const EdgeInsets.symmetric(
                          horizontal: MswSpacing.sm,
                          vertical: MswSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: tokens.accentSoftBackground,
                                borderRadius: BorderRadius.circular(
                                  MswRadius.sm,
                                ),
                              ),
                              child: Icon(
                                Icons.music_note,
                                size: 18,
                                color: tokens.accentSoftForeground,
                              ),
                            ),
                            const SizedBox(width: MswSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    song.title,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Text(
                                    [
                                      if (song.author != null) song.author!,
                                      if (song.originalKey != null)
                                        'Original: ${song.originalKey}',
                                    ].join(' · '),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (assigned != null)
                              MswMetaBadge(
                                label: assigned,
                                isChordOrPulse: _selectedKey != null,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
