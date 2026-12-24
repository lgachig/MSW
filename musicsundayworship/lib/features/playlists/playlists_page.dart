import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/playlist_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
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
    final confirmed = await showMswConfirmSheet(
      context: context,
      title: '¿Eliminar playlist?',
      message:
          'Se eliminará "${playlist.name}". Las canciones seguirán disponibles en la Biblioteca.',
      confirmLabel: 'Confirmar eliminación',
    );
    if (!confirmed || !mounted) return;
    await ref.read(playlistRepositoryProvider).delete(id);
  }

  Future<void> _openManageSheet(ServicePlaylist playlist) async {
    final action = await showMswBottomSheet<String>(
      context: context,
      title: 'Gestionar playlist',
      subtitle: playlist.name,
      builder: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MswActionTileCard(
            title: 'Abrir repertorio',
            onTap: () => Navigator.of(sheetCtx).pop('open'),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswActionTileCard(
            title: 'Duplicar',
            onTap: () => Navigator.of(sheetCtx).pop('duplicate'),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswActionTileCard(
            title: 'Eliminar playlist',
            destructive: true,
            onTap: () => Navigator.of(sheetCtx).pop('delete'),
          ),
        ],
      ),
    );

    if (!mounted || action == null) return;
    switch (action) {
      case 'open':
        if (playlist.id != null) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PlaylistDetailPage(
                playlistId: playlist.id!,
                initialPlaylist: playlist,
              ),
            ),
          );
        }
        break;
      case 'duplicate':
        await _duplicatePlaylist(playlist);
        break;
      case 'delete':
        await _deletePlaylist(playlist);
        break;
    }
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
                MswSpacing.md,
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
                    ],
                  ),
                  const SizedBox(height: MswSpacing.sm),
                  Text('Playlists', style: theme.textTheme.displaySmall),
                  const SizedBox(height: 2),
                  Text(
                    'Playlists por servicio',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: tokens.subtleText,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<ServicePlaylist>>(
                stream: stream,
                initialData: const [],
                builder: (context, snapshot) {
                  final playlists = _sorted(snapshot.data ?? const []);
                  if (playlists.isEmpty) {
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
                                  Icons.queue_music,
                                  size: 28,
                                  color: tokens.accentSoftForeground,
                                ),
                              ),
                              const SizedBox(height: MswSpacing.sm),
                              Text(
                                'Sin playlists aún',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: MswSpacing.xs),
                              Text(
                                'No hay playlists guardadas todavía.\n'
                                'Crea la lista de canciones para el próximo domingo.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: MswSpacing.md),
                              MswPrimaryButton(
                                key: const Key('create-first-playlist'),
                                icon: Icons.add,
                                label: 'Nueva playlist',
                                onPressed: _createPlaylist,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  final hero = playlists.first;
                  final remaining = playlists.skip(1).toList();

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
                            _FeaturedPlaylistCard(
                              playlist: hero,
                              cardKey: Key(
                                'playlist-card-${hero.id ?? 0}',
                              ),
                              duplicateKey: Key(
                                'duplicate-playlist-${hero.id ?? 0}',
                              ),
                              deleteKey: Key('delete-playlist-${hero.id ?? 0}'),
                              onTap: hero.id == null
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => PlaylistDetailPage(
                                          playlistId: hero.id!,
                                          initialPlaylist: hero,
                                        ),
                                      ),
                                    ),
                              onDuplicate: () => _duplicatePlaylist(hero),
                              onDelete: () => _deletePlaylist(hero),
                              onManage: () => _openManageSheet(hero),
                            ),
                            const SizedBox(height: MswSpacing.md),
                            Row(
                              children: [
                                Text(
                                  'TUS REPERTORIOS',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: tokens.accentSoftForeground,
                                  ),
                                ),
                                const Spacer(),
                                InkWell(
                                  key: const Key('toggle-playlist-sort'),
                                      borderRadius: BorderRadius.circular(20),
                                  onTap: () => setState(
                                    () => _newestFirst = !_newestFirst,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: MswSpacing.sm,
                                      vertical: MswSpacing.xxs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.surface,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: tokens.border),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _newestFirst
                                              ? 'Recientes primero'
                                              : 'Antiguas primero',
                                          style: theme.textTheme.labelMedium,
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          _newestFirst
                                              ? Icons.arrow_drop_down
                                              : Icons.arrow_drop_up,
                                          size: 16,
                                          color: tokens.subtleText,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: MswSpacing.xs),
                                Text(
                                  '${playlists.length} ${playlists.length == 1 ? 'playlist' : 'playlists'}',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: MswSpacing.xs),
                            for (var i = 0; i < remaining.length; i++) ...[
                              _PlaylistListRow(
                                playlist: remaining[i],
                                cardKey: Key(
                                  'playlist-card-${remaining[i].id ?? (i + 1)}',
                                ),
                                duplicateKey: Key(
                                  'duplicate-playlist-${remaining[i].id ?? (i + 1)}',
                                ),
                                deleteKey: Key(
                                  'delete-playlist-${remaining[i].id ?? (i + 1)}',
                                ),
                                onTap: remaining[i].id == null
                                    ? null
                                    : () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => PlaylistDetailPage(
                                            playlistId: remaining[i].id!,
                                            initialPlaylist: remaining[i],
                                          ),
                                        ),
                                      ),
                                onDuplicate: () =>
                                    _duplicatePlaylist(remaining[i]),
                                onDelete: () => _deletePlaylist(remaining[i]),
                                onManage: () => _openManageSheet(remaining[i]),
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
                        child: MswPrimaryButton(
                          key: const Key('add-playlist-button'),
                          icon: Icons.add,
                          label: 'Nueva playlist',
                          onPressed: _createPlaylist,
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

class _FeaturedPlaylistCard extends StatelessWidget {
  const _FeaturedPlaylistCard({
    required this.playlist,
    required this.cardKey,
    required this.duplicateKey,
    required this.deleteKey,
    required this.onTap,
    required this.onDuplicate,
    required this.onDelete,
    required this.onManage,
  });

  final ServicePlaylist playlist;
  final Key cardKey;
  final Key duplicateKey;
  final Key deleteKey;
  final VoidCallback? onTap;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final summary = playlist.items
        .map((item) {
          final title = item.song?.title ?? 'Canción #${item.songId}';
          final key = item.effectiveKey;
          return key != null ? '$title ($key)' : title;
        })
        .join(' · ');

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
                  '${formatServiceDate(playlist.serviceDate).toUpperCase()} · PRÓXIMO SERVICIO',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              IconButton(
                key: duplicateKey,
                tooltip: 'Duplicar playlist',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.copy_outlined,
                  size: 18,
                  color: tokens.accentSoftForeground,
                ),
                onPressed: onDuplicate,
              ),
              IconButton(
                key: deleteKey,
                tooltip: 'Eliminar playlist',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: tokens.destructive,
                ),
                onPressed: onDelete,
              ),
              IconButton(
                tooltip: 'Gestionar playlist',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.more_horiz, color: tokens.accentSoftForeground),
                onPressed: onManage,
              ),
            ],
          ),
          const SizedBox(height: MswSpacing.xxs),
          Text(playlist.name, style: theme.textTheme.headlineMedium),
          const SizedBox(height: MswSpacing.xxs),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${playlist.items.length} ${playlist.items.length == 1 ? 'canción' : 'canciones'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.accentSoftForeground,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, color: tokens.accentSoftForeground),
            ],
          ),
          if (summary.isNotEmpty) ...[
            const SizedBox(height: MswSpacing.xxs),
            Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _PlaylistListRow extends StatelessWidget {
  const _PlaylistListRow({
    required this.playlist,
    required this.cardKey,
    required this.duplicateKey,
    required this.deleteKey,
    required this.onTap,
    required this.onDuplicate,
    required this.onDelete,
    required this.onManage,
  });

  final ServicePlaylist playlist;
  final Key cardKey;
  final Key duplicateKey;
  final Key deleteKey;
  final VoidCallback? onTap;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final summary = playlist.items
        .map((item) {
          final title = item.song?.title ?? 'Canción #${item.songId}';
          final key = item.effectiveKey;
          return key != null ? '$title ($key)' : title;
        })
        .join(' · ');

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
                  playlist.name,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${formatServiceDate(playlist.serviceDate)} · '
                  '${playlist.items.length} '
                  '${playlist.items.length == 1 ? 'canción' : 'canciones'}',
                  style: theme.textTheme.bodySmall,
                ),
                if (summary.isNotEmpty)
                  Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.subtleText,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            key: duplicateKey,
            tooltip: 'Duplicar playlist',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.copy_outlined, size: 18, color: tokens.subtleText),
            onPressed: onDuplicate,
          ),
          IconButton(
            key: deleteKey,
            tooltip: 'Eliminar playlist',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.delete_outline,
              size: 18,
              color: tokens.destructive,
            ),
            onPressed: onDelete,
          ),
          IconButton(
            tooltip: 'Gestionar playlist',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.more_horiz, color: tokens.subtleText),
            onPressed: onManage,
          ),
        ],
      ),
    );
  }
}
