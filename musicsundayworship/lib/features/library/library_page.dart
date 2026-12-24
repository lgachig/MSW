import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/song_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../capture/ai_activity_page.dart';
import '../capture/offline_photo_queue.dart';
import '../capture/offline_queue_page.dart';
import '../capture/privacy_consent_dialog.dart';
import '../capture/privacy_settings_page.dart';
import '../medleys/medleys_page.dart';
import '../playlists/playlists_page.dart';
import '../songs/song_detail_page.dart';
import '../songs/song_editor_page.dart';
import '../songs/song_photo_page.dart';
import '../songs/song_review_correction_page.dart';

enum LibrarySort { title, author, key, label }

String _sortLabel(LibrarySort sort) => switch (sort) {
  LibrarySort.title => 'Título · A–Z',
  LibrarySort.author => 'Autor',
  LibrarySort.key => 'Tono',
  LibrarySort.label => 'Etiqueta',
};

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key, this.onAddSong});

  final VoidCallback? onAddSong;

  void _addSong(BuildContext context) {
    if (onAddSong != null) {
      onAddSong!();
    } else {
      _showNewSongSheet(context);
    }
  }

  static Future<void> _showNewSongSheet(BuildContext context) =>
      showMswBottomSheet<void>(
        context: context,
        title: 'Nueva canción',
        subtitle: 'Elige cómo agregarla a la biblioteca.',
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MswActionTileCard(
              key: const Key('new-song-manual-option'),
              title: 'Crear manualmente',
              subtitle: 'Escribe la letra, los acordes y los datos.',
              onTap: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SongEditorPage(),
                  ),
                );
              },
            ),
            const SizedBox(height: MswSpacing.xs),
            MswActionTileCard(
              key: const Key('new-song-scan-option'),
              title: 'Escanear foto con IA',
              subtitle: 'Digitaliza una hoja de acordes.',
              onTap: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const SongPhotoPage(songTitle: 'Nueva canción'),
                  ),
                );
              },
            ),
          ],
        ),
      );

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  int _selectedTab = 0;
  String _query = '';
  String? _keyFilter;
  String? _labelFilter;
  LibrarySort _sort = LibrarySort.title;
  final Set<String> _dismissedKeys = {};

  String _songKey(SongDocument song) =>
      song.id?.toString() ?? '${song.title}_${song.author}_${song.originalKey}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(photoQueueProcessorProvider).processPendingQueue();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(photoQueueProcessorProvider).processPendingQueue();
    }
  }

  List<SongDocument> _visible(List<SongDocument> songs) {
    final query = _query.trim().toLowerCase();
    final result = songs.where((song) {
      final matchesQuery =
          query.isEmpty ||
          song.title.toLowerCase().contains(query) ||
          (song.author?.toLowerCase().contains(query) ?? false);
      return matchesQuery &&
          (_keyFilter == null || song.originalKey == _keyFilter) &&
          (_labelFilter == null || song.label == _labelFilter);
    }).toList();
    result.sort((a, b) {
      String value(SongDocument song) => switch (_sort) {
        LibrarySort.title => song.title,
        LibrarySort.author => song.author ?? '',
        LibrarySort.key => song.originalKey ?? '',
        LibrarySort.label => song.label ?? '',
      };
      return value(a).toLowerCase().compareTo(value(b).toLowerCase());
    });
    return result;
  }

  Future<void> _openFilterSheet(List<String> keys, List<String> labels) async {
    String? tempKey = _keyFilter;
    String? tempLabel = _labelFilter;
    LibrarySort tempSort = _sort;

    await showMswBottomSheet<void>(
      context: context,
      title: 'Filtros y orden',
      subtitle: 'Afina tu búsqueda.',
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final tokens = AppTheme.tokensOf(sheetContext);
        return StatefulBuilder(
          builder: (context, setSheetState) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'TONALIDAD',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Wrap(
                spacing: MswSpacing.xs,
                runSpacing: MswSpacing.xs,
                children: [
                  _FilterOptionPill(
                    key: const Key('filter-key-all'),
                    label: 'Todas',
                    selected: tempKey == null,
                    onTap: () => setSheetState(() => tempKey = null),
                  ),
                  for (final keyValue in keys)
                    _FilterOptionPill(
                      key: Key('filter-key-$keyValue'),
                      label: keyValue,
                      selected: tempKey == keyValue,
                      onTap: () => setSheetState(() => tempKey = keyValue),
                    ),
                ],
              ),
              const SizedBox(height: MswSpacing.md),
              Text(
                'ETIQUETAS',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Wrap(
                spacing: MswSpacing.xs,
                runSpacing: MswSpacing.xs,
                children: [
                  _FilterOptionPill(
                    key: const Key('filter-label-all'),
                    label: 'Todas',
                    selected: tempLabel == null,
                    onTap: () => setSheetState(() => tempLabel = null),
                  ),
                  for (final labelValue in labels)
                    _FilterOptionPill(
                      key: Key('filter-label-$labelValue'),
                      label: labelValue,
                      selected: tempLabel == labelValue,
                      onTap: () => setSheetState(() => tempLabel = labelValue),
                    ),
                ],
              ),
              const SizedBox(height: MswSpacing.md),
              Text(
                'ORDEN',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Wrap(
                spacing: MswSpacing.xs,
                runSpacing: MswSpacing.xs,
                children: [
                  for (final sortOption in LibrarySort.values)
                    _FilterOptionPill(
                      key: Key('sort-option-${sortOption.name}'),
                      label: _sortLabel(sortOption),
                      selected: tempSort == sortOption,
                      onTap: () => setSheetState(() => tempSort = sortOption),
                    ),
                ],
              ),
              const SizedBox(height: MswSpacing.md),
              Text(
                'Orden: ${_sortLabel(tempSort)}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(height: MswSpacing.md),
              MswPrimaryButton(
                key: const Key('apply-filters-button'),
                label: 'Aplicar filtros',
                onPressed: () {
                  setState(() {
                    _keyFilter = tempKey;
                    _labelFilter = tempLabel;
                    _sort = tempSort;
                  });
                  Navigator.of(sheetContext).pop();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLibraryBody(
    BuildContext context,
    List<PhotoQueueItem> queueItems,
  ) {
    final songs = ref.watch(songRepositoryProvider).watchAll();
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final hasActiveFilters =
        _keyFilter != null ||
        _labelFilter != null ||
        _sort != LibrarySort.title;

    return SafeArea(
      bottom: false,
      child: StreamBuilder<List<SongDocument>>(
        stream: songs,
        initialData: const [],
        builder: (context, snapshot) {
          final allSongs = snapshot.data ?? const <SongDocument>[];
          final activeSongs = allSongs
              .where((song) => !_dismissedKeys.contains(_songKey(song)))
              .toList();
          final visible = _visible(activeSongs);
          final keys =
              activeSongs
                  .map((song) => song.originalKey)
                  .whereType<String>()
                  .toSet()
                  .toList()
                ..sort();
          final labels =
              activeSongs
                  .map((song) => song.label)
                  .whereType<String>()
                  .toSet()
                  .toList()
                ..sort();

          final trimmedQuery = _query.trim();
          final countLabel =
              '${visible.length} ${visible.length == 1 ? 'canción' : 'canciones'}';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _LibraryTopHeader(
                onCameraTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const SongPhotoPage(songTitle: 'Nueva canción'),
                  ),
                ),
                onAiActivityTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AiActivityPage(),
                  ),
                ),
                onPrivacyTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PrivacySettingsPage(),
                  ),
                ),
              ),
              Padding(
                padding: MswSpacing.pagePadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Biblioteca', style: theme.textTheme.headlineMedium),
                    const SizedBox(height: MswSpacing.xxs),
                    Text(
                      trimmedQuery.isEmpty
                          ? 'Tu catálogo, listo para tocar.'
                          : 'Resultados para «$trimmedQuery»',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: MswSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: MswTextField(
                            controller: _searchController,
                            hint: 'Buscar canciones',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: trimmedQuery.isEmpty
                                ? null
                                : IconButton(
                                    key: const Key('clear-search-button'),
                                    tooltip: 'Limpiar búsqueda',
                                    icon: const Icon(Icons.close),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _query = '');
                                    },
                                  ),
                            onChanged: (value) =>
                                setState(() => _query = value),
                          ),
                        ),
                        const SizedBox(width: MswSpacing.xs),
                        SizedBox(
                          width: MswSpacing.minTouchTarget,
                          height: MswSpacing.minTouchTarget,
                          child: Tooltip(
                            message: 'Filtros y orden',
                            child: Material(
                              color: hasActiveFilters
                                  ? tokens.accentSoftBackground
                                  : tokens.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  MswRadius.md,
                                ),
                                side: BorderSide(
                                  color: hasActiveFilters
                                      ? tokens.action
                                      : tokens.border,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                key: const Key('library-filter-button'),
                                onTap: () => _openFilterSheet(keys, labels),
                                child: Icon(
                                  Icons.filter_list,
                                  color: hasActiveFilters
                                      ? tokens.accentSoftForeground
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: MswSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            trimmedQuery.isEmpty
                                ? 'TU COLECCIÓN'
                                : 'RESULTADOS',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: tokens.accentSoftForeground,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(countLabel, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Expanded(
                child: visible.isEmpty
                    ? SingleChildScrollView(
                        child: Column(
                          children: [
                            if (queueItems.isNotEmpty)
                              _OfflineQueueSection(items: queueItems),
                            const SizedBox(height: MswSpacing.md),
                            _EmptyState(
                              hasSongs: activeSongs.isNotEmpty,
                              onAddSong: () => widget._addSong(context),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          MswSpacing.md,
                          MswSpacing.xxs,
                          MswSpacing.md,
                          MswSpacing.md,
                        ),
                        itemCount: visible.length + (queueItems.isNotEmpty ? 1 : 0),
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: MswSpacing.xs),
                        itemBuilder: (context, index) {
                          if (queueItems.isNotEmpty && index == 0) {
                            return _OfflineQueueSection(items: queueItems);
                          }
                          final song =
                              visible[index - (queueItems.isNotEmpty ? 1 : 0)];
                          final sKey = _songKey(song);
                          final metaParts = <String>[
                            if (song.originalKey != null &&
                                song.originalKey!.isNotEmpty)
                              song.originalKey!,
                            if (song.tempo != null) '${song.tempo} BPM',
                          ];
                          final metaText = metaParts.isEmpty
                              ? '—'
                              : metaParts.join(' · ');

                          return Dismissible(
                            key: Key('song-dismiss-$sKey'),
                            direction: DismissDirection.horizontal,
                            background: _DismissBackground(
                              alignment: Alignment.centerLeft,
                              destructiveColor: tokens.destructive,
                            ),
                            secondaryBackground: _DismissBackground(
                              alignment: Alignment.centerRight,
                              destructiveColor: tokens.destructive,
                            ),
                            confirmDismiss: (direction) => showMswConfirmSheet(
                              context: context,
                              title: '¿Eliminar canción?',
                              message:
                                  '¿Estás seguro de que deseas eliminar "${song.title}"? Esta acción no se puede deshacer.',
                              confirmLabel: 'Eliminar',
                              cancelButtonKey: const Key(
                                'cancel-delete-song-button',
                              ),
                              confirmButtonKey: const Key(
                                'confirm-delete-song-button',
                              ),
                            ),
                            onDismissed: (direction) async {
                              setState(() {
                                _dismissedKeys.add(sKey);
                              });
                              final songId = song.id;
                              if (songId != null) {
                                try {
                                  await ref
                                      .read(songRepositoryProvider)
                                      .delete(songId);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Canción "${song.title}" eliminada',
                                        ),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  setState(() {
                                    _dismissedKeys.remove(sKey);
                                  });
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Error al eliminar canción: $e',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              }
                            },
                            child: MswSurfaceCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: MswSpacing.sm,
                                vertical: MswSpacing.sm,
                              ),
                              onTap: song.id == null
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            SongDetailPage(song: song),
                                      ),
                                    ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: tokens.accentSoftBackground,
                                      borderRadius: BorderRadius.circular(
                                        MswRadius.sm,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.music_note_rounded,
                                      color: tokens.accentSoftForeground,
                                    ),
                                  ),
                                  const SizedBox(width: MswSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          song.title,
                                          style: theme.textTheme.titleMedium,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          [
                                            song.author ?? 'Autor desconocido',
                                            if (song.source != null)
                                              song.source!,
                                          ].join(' · '),
                                          style: theme.textTheme.bodySmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: MswSpacing.xs),
                                  Text(
                                    metaText,
                                    style: AppTheme.monoStyle(
                                      context,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.accentSoftForeground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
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
                  key: const Key('add-song-button'),
                  icon: Icons.add,
                  label: 'Nueva canción',
                  onPressed: () => widget._addSong(context),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final queueAsync = ref.watch(photoQueueStreamProvider);
    final queueItems = queueAsync.value ?? const <PhotoQueueItem>[];

    final body = switch (_selectedTab) {
      0 => _buildLibraryBody(context, queueItems),
      1 => const PlaylistsPage(),
      _ => const MedleysPage(),
    };

    return Scaffold(
      body: body,
      bottomNavigationBar: _MswBottomNavBar(
        selectedIndex: _selectedTab,
        onSelected: (index) => setState(() => _selectedTab = index),
      ),
    );
  }
}

class _LibraryTopHeader extends StatelessWidget {
  const _LibraryTopHeader({
    required this.onCameraTap,
    required this.onAiActivityTap,
    required this.onPrivacyTap,
  });

  final VoidCallback onCameraTap;
  final VoidCallback onAiActivityTap;
  final VoidCallback onPrivacyTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MswSpacing.md,
        MswSpacing.xs,
        MswSpacing.xs,
        MswSpacing.xs,
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: tokens.accentSoftBackground,
              borderRadius: BorderRadius.circular(MswRadius.sm),
            ),
            child: Icon(
              Icons.graphic_eq,
              size: 18,
              color: tokens.accentSoftForeground,
            ),
          ),
          const SizedBox(width: MswSpacing.xs),
          Expanded(
            child: Text(
              'MUSICSUNDAYWORSHIP',
              style: theme.textTheme.labelSmall?.copyWith(
                color: tokens.accentSoftForeground,
                letterSpacing: 0.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            key: const Key('library-camera-button'),
            tooltip: 'Digitalizar desde foto',
            icon: const Icon(Icons.document_scanner_outlined),
            onPressed: onCameraTap,
          ),
          IconButton(
            key: const Key('open-ai-activity-button'),
            tooltip: 'Registro y límites de IA',
            icon: const Icon(Icons.analytics_outlined),
            onPressed: onAiActivityTap,
          ),
          IconButton(
            key: const Key('open-privacy-settings-button'),
            tooltip: 'Apariencia y privacidad',
            icon: const Icon(Icons.settings_outlined),
            onPressed: onPrivacyTap,
          ),
        ],
      ),
    );
  }
}

class _MswBottomNavBar extends StatelessWidget {
  const _MswBottomNavBar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    return Container(
      decoration: BoxDecoration(
        color: tokens.background,
        border: Border(top: BorderSide(color: tokens.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.md,
            vertical: MswSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: _BottomNavItem(
                  key: const Key('open-library-tab'),
                  icon: Icons.menu_book_outlined,
                  label: 'Biblioteca',
                  selected: selectedIndex == 0,
                  onTap: () => onSelected(0),
                ),
              ),
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                child: _BottomNavItem(
                  key: const Key('open-playlists-button'),
                  icon: Icons.queue_music,
                  label: 'Playlists',
                  selected: selectedIndex == 1,
                  onTap: () => onSelected(1),
                ),
              ),
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                child: _BottomNavItem(
                  key: const Key('open-medleys-button'),
                  icon: Icons.link,
                  label: 'Medleys',
                  selected: selectedIndex == 2,
                  onTap: () => onSelected(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final color = selected ? tokens.accentSoftForeground : tokens.subtleText;

    return Material(
      color: selected ? tokens.accentSoftBackground : Colors.transparent,
      borderRadius: BorderRadius.circular(MswRadius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MswSpacing.xs,
              vertical: 6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterOptionPill extends StatelessWidget {
  const _FilterOptionPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Material(
      color: selected ? tokens.accentSoftBackground : tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MswRadius.md),
        side: BorderSide(color: selected ? tokens.action : tokens.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: MswSpacing.minTouchTarget,
            minHeight: MswSpacing.minTouchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MswSpacing.md,
              vertical: MswSpacing.sm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 14,
                    color: selected
                        ? tokens.accentSoftForeground
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DismissBackground extends StatelessWidget {
  const _DismissBackground({
    required this.alignment,
    required this.destructiveColor,
  });

  final Alignment alignment;
  final Color destructiveColor;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: destructiveColor,
      borderRadius: BorderRadius.circular(MswRadius.lg),
    ),
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.delete_outline, color: Colors.white),
        SizedBox(width: 8),
        Text(
          'Eliminar',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasSongs, this.onAddSong});

  final bool hasSongs;
  final VoidCallback? onAddSong;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: MswSpacing.pagePadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            hasSongs
                ? 'No hay canciones que coincidan'
                : 'Tu biblioteca está vacía',
            style: Theme.of(context).textTheme.bodyLarge,
            textAlign: TextAlign.center,
          ),
          if (!hasSongs) ...[
            const SizedBox(height: MswSpacing.sm),
            MswSecondaryButton(
              expand: false,
              icon: Icons.add,
              label: 'Agregar primera canción',
              onPressed: onAddSong,
            ),
          ],
        ],
      ),
    ),
  );
}

class _OfflineQueueSection extends ConsumerWidget {
  const _OfflineQueueSection({required this.items});

  final List<PhotoQueueItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTheme.tokensOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MswSpacing.md,
        MswSpacing.xxs,
        MswSpacing.md,
        MswSpacing.xs,
      ),
      child: MswSurfaceCard(
        key: const Key('offline-queue-section'),
        padding: const EdgeInsets.all(MswSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.cloud_sync_outlined,
                  color: tokens.accentSoftForeground,
                ),
                const SizedBox(width: MswSpacing.xs),
                Expanded(
                  child: Text(
                    'Cola de digitalización (${items.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  key: const Key('open-offline-queue-page-button'),
                  tooltip: 'Ver cola offline',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const OfflineQueuePage(),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('sync-queue-button'),
                  tooltip: 'Sincronizar cola',
                  icon: const Icon(Icons.sync),
                  onPressed: () async {
                    final outcome = await ensureCloudAiConsent(context, ref);
                    if (outcome == CloudAiConsentOutcome.accepted) {
                      await ref
                          .read(photoQueueProcessorProvider)
                          .processPendingQueue();
                    } else if (context.mounted &&
                        outcome == CloudAiConsentOutcome.deviceOnly) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Modo "Solo en el dispositivo" activo. La cola no se subirá a la nube.',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
            const Divider(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: items
                      .map((item) => _QueueItemTile(item: item))
                      .toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueItemTile extends ConsumerWidget {
  const _QueueItemTile({required this.item});

  final PhotoQueueItem item;

  Color _statusColor(Brightness brightness) => switch (item.status) {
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
      brightness == Brightness.dark ? Colors.red.shade300 : Colors.red.shade700,
  };

  Widget _statusIcon(Brightness brightness) {
    final color = _statusColor(brightness);
    return switch (item.status) {
      QueueStatus.pending => Icon(
        Icons.hourglass_empty,
        color: color,
        size: 20,
        key: Key('status-pending-${item.id}'),
      ),
      QueueStatus.processing => SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation(color),
          key: Key('status-processing-${item.id}'),
        ),
      ),
      QueueStatus.ready => Icon(
        Icons.check_circle,
        color: color,
        size: 20,
        key: Key('status-ready-${item.id}'),
      ),
      QueueStatus.error => Icon(
        Icons.error_outline,
        color: color,
        size: 20,
        key: Key('status-error-${item.id}'),
      ),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = Theme.of(context).brightness;
    final statusColor = _statusColor(brightness);
    final title = item.songTitle?.isNotEmpty == true
        ? item.songTitle!
        : 'Foto #${item.id}';

    return Container(
      key: Key('queue-item-${item.id}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.tokensOf(context).surface,
        borderRadius: BorderRadius.circular(MswRadius.sm),
        border: Border.all(color: statusColor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          _statusIcon(brightness),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                Text(
                  item.status == QueueStatus.error && item.errorMessage != null
                      ? 'Error: ${item.errorMessage}'
                      : 'Estado: ${item.status.label}',
                  style: TextStyle(fontSize: 12, color: statusColor),
                ),
              ],
            ),
          ),
          if (item.status == QueueStatus.ready)
            FilledButton.tonal(
              key: Key('open-queue-item-${item.id}'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: () => _openReadyItem(context, ref, item),
              child: const Text('Revisar'),
            ),
          if (item.status == QueueStatus.pending ||
              item.status == QueueStatus.error)
            IconButton(
              key: Key('retry-queue-item-${item.id}'),
              icon: const Icon(Icons.replay, size: 20),
              tooltip: 'Reintentar',
              onPressed: () async {
                final outcome = await ensureCloudAiConsent(context, ref);
                if (outcome == CloudAiConsentOutcome.accepted) {
                  await ref.read(photoQueueProcessorProvider).retryItem(item);
                }
              },
            ),
          IconButton(
            key: Key('delete-queue-item-${item.id}'),
            icon: const Icon(Icons.close, size: 18),
            tooltip: 'Eliminar de la cola',
            onPressed: () =>
                ref.read(photoQueueRepositoryProvider).delete(item.id),
          ),
        ],
      ),
    );
  }

  Future<void> _openReadyItem(
    BuildContext context,
    WidgetRef ref,
    PhotoQueueItem item,
  ) async {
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
}
