import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../rehearsal/rehearsal_page.dart';
import '../rehearsal/visual_metronome_card.dart';
import '../structure/song_structure_editor_page.dart';
import 'arrangement_editor_page.dart';
import 'song_editor_page.dart';
import 'song_photo_page.dart';

class SongDetailPage extends ConsumerStatefulWidget {
  const SongDetailPage({super.key, required this.song, this.initialTargetKey});

  final SongDocument song;
  final String? initialTargetKey;

  @override
  ConsumerState<SongDetailPage> createState() => _SongDetailPageState();
}

class _SongDetailPageState extends ConsumerState<SongDetailPage> {
  late SongDocument _currentSong;
  NoteNotation _notation = NoteNotation.american;
  int _semitones = 0;
  MusicKey? _targetKey;
  List<SongArrangement> _arrangements = const [];
  SongArrangement? _selectedArrangement;
  List<SongStructure> _structures = const [];
  SongStructure? _selectedStructure;

  @override
  void initState() {
    super.initState();
    _currentSong = widget.song;
    _applyInitialTargetKey();
    _loadArrangements();
    _loadStructures();
  }

  void _applyInitialTargetKey() {
    final raw = widget.initialTargetKey?.trim();
    if (raw == null || raw.isEmpty) return;
    final parsedChord = Chord.parse(raw);
    final root = parsedChord?.root ?? NoteName.parse(raw);
    final source = _sourceKey;
    if (root == null || source == null) return;
    final parsedKey = MusicKey(root);
    final matched = _targetKeys.firstWhere(
      (k) => k == parsedKey,
      orElse: () => _targetKeys.firstWhere((k) => k.semitone == parsedKey.semitone),
    );
    _targetKey = matched;
    _semitones = source.semitonesTo(matched);
  }

  @override
  void didUpdateWidget(covariant SongDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.song.id != oldWidget.song.id) {
      _currentSong = widget.song;
    }
  }

  Future<void> _loadArrangements({int? selectArrangementId}) async {
    final id = widget.song.id;
    if (id == null) return;
    try {
      final arrangements = await ref
          .read(songRepositoryProvider)
          .readArrangements(id);
      if (!mounted) return;
      final targetId = selectArrangementId ?? _selectedArrangement?.id;
      setState(() {
        _arrangements = arrangements;
        _selectedArrangement = targetId == null
            ? null
            : arrangements.where((a) => a.id == targetId).firstOrNull;
      });
    } catch (_) {}
  }

  Future<void> _loadStructures({
    int? selectStructureId,
    SongStructure? fallbackStructure,
  }) async {
    final id = widget.song.id;
    if (id == null) return;
    try {
      final loaded = await ref.read(songRepositoryProvider).readStructures(id);
      if (!mounted) return;
      final structures = _deduplicateStructures(loaded);
      if (fallbackStructure != null &&
          !structures.any(
            (s) =>
                identical(s, fallbackStructure) ||
                (fallbackStructure.id != null && s.id == fallbackStructure.id),
          )) {
        structures.add(fallbackStructure);
      }
      final targetId = selectStructureId ?? _selectedStructure?.id;
      setState(() {
        _structures = structures;
        _selectedStructure = _resolveStructureInList(
          structures,
          targetId: targetId,
          preferredInstance: fallbackStructure ?? _selectedStructure,
        );
      });
    } catch (_) {}
  }

  List<SongStructure> _deduplicateStructures(List<SongStructure> source) {
    final result = <SongStructure>[];
    final seenIds = <int>{};
    for (final s in source) {
      if (s.id != null) {
        if (!seenIds.add(s.id!)) continue;
      } else if (result.any((existing) => identical(existing, s))) {
        continue;
      }
      result.add(s);
    }
    return result;
  }

  SongStructure? _resolveStructureInList(
    List<SongStructure> structures, {
    int? targetId,
    SongStructure? preferredInstance,
  }) {
    if (structures.isEmpty) return null;
    if (preferredInstance != null) {
      for (final s in structures) {
        if (identical(s, preferredInstance)) return s;
      }
    }
    if (targetId != null) {
      for (final s in structures) {
        if (s.id == targetId) return s;
      }
    }
    return structures.firstWhere(
      (s) => s.isDefault,
      orElse: () => structures.first,
    );
  }

  List<SongSection> get _sections =>
      _selectedArrangement?.sections ?? _currentSong.sections;

  String get _originalKey =>
      _selectedArrangement?.key ?? _currentSong.originalKey ?? '—';

  Chord? get _sourceChord =>
      Chord.parse(_selectedArrangement?.key ?? _currentSong.originalKey ?? '');

  MusicKey? get _sourceKey {
    final chord = _sourceChord;
    return chord == null ? null : MusicKey(chord.root);
  }

  String get _currentKey {
    final source = _sourceChord;
    if (source == null) return _originalKey;
    return _renderChord(source, _semitones);
  }

  void _setSemitones(int value) {
    setState(() {
      _semitones = (value % 12 + 12) % 12;
      _targetKey = null;
    });
  }

  void _setTargetKey(MusicKey? key) {
    final source = _sourceKey;
    if (source == null || key == null) return;
    setState(() {
      _targetKey = key;
      _semitones = source.semitonesTo(key);
    });
  }

  Future<void> _openToneAndNotationSheet() async {
    const roots = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
    final currentNote = _sourceChord != null
        ? Transposer.transpose(_sourceChord!, _semitones, targetKey: _targetKey)
              .root
        : NoteName.parse(_originalKey);
    var selectedRoot = currentNote?.letter ?? 'G';
    var selectedAccidental = currentNote?.accidental ?? '';
    var selectedNotation = _notation;

    await showMswBottomSheet<void>(
      context: context,
      title: 'Tono y notación',
      subtitle: 'Transposición de esta canción.',
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final tokens = AppTheme.tokensOf(sheetCtx);
          final previewNote = NoteName(
            selectedRoot,
            accidental: selectedAccidental,
          );
          final previewText = selectedNotation == NoteNotation.latin
              ? previewNote.toLatin().toString()
              : previewNote.toAmerican().toString();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              MswSurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: MswSpacing.md,
                  vertical: MswSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tono destino',
                      style: Theme.of(sheetCtx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      previewText,
                      style: AppTheme.monoStyle(
                        sheetCtx,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: tokens.chord,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MswSpacing.sm),
              Row(
                children: [
                  for (final letter in roots)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: letter == 'B' ? 0 : 4),
                        child: _ToneChipButton(
                          label: letter,
                          selected: selectedRoot == letter,
                          onTap: () =>
                              setSheetState(() => selectedRoot = letter),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: MswSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: _ToneChipButton(
                      label: 'b',
                      selected: selectedAccidental == 'b',
                      onTap: () => setSheetState(() => selectedAccidental = 'b'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ToneChipButton(
                      label: '♮',
                      selected: selectedAccidental.isEmpty,
                      onTap: () => setSheetState(() => selectedAccidental = ''),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ToneChipButton(
                      label: '#',
                      selected: selectedAccidental == '#',
                      onTap: () => setSheetState(() => selectedAccidental = '#'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MswSpacing.md),
              Text(
                'NOTACIÓN · ${selectedNotation == NoteNotation.american ? 'AMERICANA' : 'LATINA'}',
                style: Theme.of(sheetCtx).textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: _ToneChipButton(
                      label: 'Americana',
                      selected: selectedNotation == NoteNotation.american,
                      onTap: () => setSheetState(
                        () => selectedNotation = NoteNotation.american,
                      ),
                    ),
                  ),
                  const SizedBox(width: MswSpacing.xs),
                  Expanded(
                    child: _ToneChipButton(
                      label: 'Latina',
                      selected: selectedNotation == NoteNotation.latin,
                      onTap: () => setSheetState(
                        () => selectedNotation = NoteNotation.latin,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MswSpacing.md),
              MswPrimaryButton(
                label: 'Aplicar tono',
                onPressed: () {
                  final source = _sourceKey;
                  final chosenKey = MusicKey(previewNote);
                  setState(() {
                    _notation = selectedNotation;
                    if (source != null) {
                      final matched = _targetKeys.firstWhere(
                        (k) => k == chosenKey,
                        orElse: () => _targetKeys.firstWhere(
                          (k) => k.semitone == chosenKey.semitone,
                          orElse: () => chosenKey,
                        ),
                      );
                      _targetKey = matched;
                      _semitones = source.semitonesTo(matched);
                    }
                  });
                  Navigator.of(sheetCtx).pop();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openVersionsSheet() async {
    await showMswBottomSheet<void>(
      context: context,
      title: 'Versión de canción',
      subtitle: 'Elige el original o un arreglo.',
      builder: (sheetCtx) {
        final tokens = AppTheme.tokensOf(sheetCtx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MswActionTileCard(
              title: 'Original',
              trailing: _selectedArrangement == null
                  ? Icon(Icons.check, color: tokens.accentSoftForeground)
                  : const SizedBox.shrink(),
              onTap: () {
                setState(() {
                  _selectedArrangement = null;
                  _semitones = 0;
                  _targetKey = null;
                });
                Navigator.of(sheetCtx).pop();
              },
            ),
            for (final arrangement in _arrangements) ...[
              const SizedBox(height: MswSpacing.xs),
              MswActionTileCard(
                title: arrangement.key != null
                    ? '${arrangement.name} (${arrangement.key})'
                    : arrangement.name,
                trailing: _selectedArrangement?.id == arrangement.id
                    ? Icon(Icons.check, color: tokens.accentSoftForeground)
                    : const SizedBox.shrink(),
                onTap: () {
                  setState(() {
                    _selectedArrangement = arrangement;
                    _semitones = 0;
                    _targetKey = null;
                  });
                  Navigator.of(sheetCtx).pop();
                },
              ),
            ],
            const SizedBox(height: MswSpacing.xs),
            if (_selectedArrangement != null) ...[
              MswActionTileCard(
                title: 'Editar arreglo actual',
                onTap: () {
                  final arr = _selectedArrangement!;
                  Navigator.of(sheetCtx).pop();
                  _editArrangement(arr);
                },
              ),
              const SizedBox(height: MswSpacing.xs),
            ],
            MswActionTileCard(
              title: 'Crear nuevo arreglo',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _createArrangement(_selectedArrangement);
              },
            ),
            const SizedBox(height: MswSpacing.xs),
            MswSecondaryButton(
              label: 'Cancelar',
              onPressed: () => Navigator.of(sheetCtx).pop(),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openSongActionsSheet() async {
    await showMswBottomSheet<void>(
      context: context,
      title: 'Acciones de canción',
      subtitle: _currentSong.title,
      builder: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_currentSong.id != null) ...[
            MswActionTileCard(
              title: 'Editar canción',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _openSongEditor();
              },
            ),
            const SizedBox(height: MswSpacing.xs),
            MswActionTileCard(
              title: 'Editar arreglos',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                if (_selectedArrangement != null) {
                  _editArrangement(_selectedArrangement!);
                } else {
                  _createArrangement(null);
                }
              },
            ),
            const SizedBox(height: MswSpacing.xs),
          ],
          MswActionTileCard(
            title: 'Editar estructura',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              _openStructureEditor();
            },
          ),
          if (_currentSong.id != null) ...[
            const SizedBox(height: MswSpacing.xs),
            MswActionTileCard(
              title: 'Ver o escanear foto original',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _editPhoto();
              },
            ),
            const SizedBox(height: MswSpacing.xs),
            MswActionTileCard(
              title: 'Eliminar canción',
              destructive: true,
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _confirmDeleteSong();
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openSongEditor() async {
    final saved = await Navigator.of(context).push<SongDocument>(
      MaterialPageRoute(
        builder: (_) => SongEditorPage(songId: _currentSong.id),
      ),
    );
    if (saved != null && mounted) {
      setState(() => _currentSong = saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final diffSemitones = _semitones > 6 ? _semitones - 12 : _semitones;
    final hasPlaylistKey =
        widget.initialTargetKey != null &&
        widget.initialTargetKey!.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            key: const Key('start-rehearsal-mode'),
            tooltip: 'Modo Ensayo',
            icon: Icon(
              Icons.play_circle_outline,
              color: tokens.accentSoftForeground,
            ),
            onPressed: _openRehearsalMode,
          ),
          IconButton(
            key: const Key('edit-structure'),
            tooltip: 'Estructura y repeticiones',
            onPressed: _openStructureEditor,
            icon: const Icon(Icons.reorder),
          ),
          IconButton(
            key: const Key('new-arrangement'),
            tooltip: 'Crear arreglo',
            onPressed: () => _createArrangement(_selectedArrangement),
            icon: const Icon(Icons.copy_outlined),
          ),
          IconButton(
            key: const Key('song-photo'),
            tooltip: 'Capturar foto para digitalizar',
            onPressed: _editPhoto,
            icon: const Icon(Icons.photo_camera_outlined),
          ),
          if (_currentSong.id != null)
            IconButton(
              key: const Key('delete-song'),
              tooltip: 'Eliminar canción',
              icon: Icon(Icons.delete_outline, color: tokens.destructive),
              onPressed: _confirmDeleteSong,
            ),
          IconButton(
            key: const Key('song-actions-button'),
            tooltip: 'Más acciones',
            icon: const Icon(Icons.more_horiz),
            onPressed: _openSongActionsSheet,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          MswSpacing.md,
          MswSpacing.xs,
          MswSpacing.md,
          MswSpacing.md,
        ),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          Text(_currentSong.title, style: theme.textTheme.headlineMedium),
          if (_currentSong.author != null) ...[
            const SizedBox(height: MswSpacing.xxs),
            Text(_currentSong.author!, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: MswSpacing.md),
          MswActionTileCard(
            title:
                'Versión: ${_selectedArrangement == null ? 'Original' : _selectedArrangement!.name}',
            onTap: _openVersionsSheet,
          ),
          if (_arrangements.isNotEmpty) ...[
            const SizedBox(height: MswSpacing.xs),
            MswSurfaceCard(
              padding: const EdgeInsets.symmetric(
                horizontal: MswSpacing.sm,
                vertical: 4,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButton<SongArrangement?>(
                      key: const Key('arrangement-selector'),
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      value: _selectedArrangement,
                      hint: const Text('Versión original'),
                      items: [
                        const DropdownMenuItem<SongArrangement?>(
                          child: Text('Versión original'),
                        ),
                        ..._arrangements.map(
                          (arrangement) => DropdownMenuItem<SongArrangement?>(
                            value: arrangement,
                            child: Text(
                              arrangement.key != null
                                  ? '${arrangement.name} (${arrangement.key})'
                                  : arrangement.name,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (value) => setState(() {
                        _selectedArrangement = value;
                        _semitones = 0;
                        _targetKey = null;
                      }),
                    ),
                  ),
                  if (_selectedArrangement != null)
                    IconButton(
                      key: const Key('edit-arrangement'),
                      tooltip: 'Editar arreglo',
                      onPressed: () => _editArrangement(_selectedArrangement!),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: MswSpacing.sm),
          Wrap(
            spacing: MswSpacing.xs,
            runSpacing: MswSpacing.xs,
            children: [
              MswMetaBadge(label: _currentKey, isChordOrPulse: true),
              MswMetaBadge(label: '${_currentSong.tempo ?? 120} BPM'),
              MswMetaBadge(label: _currentSong.timeSignature ?? '4/4'),
            ],
          ),
          const SizedBox(height: MswSpacing.sm),
          MswSurfaceCard(
            padding: const EdgeInsets.all(MswSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Transponer',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      key: const Key('transpose-down'),
                      tooltip: 'Bajar semitono',
                      onPressed: () => _setSemitones(_semitones - 1),
                      icon: const Icon(Icons.remove),
                    ),
                    InkWell(
                      onTap: _openToneAndNotationSheet,
                      borderRadius: BorderRadius.circular(MswRadius.sm),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: MswSpacing.sm,
                          vertical: MswSpacing.xs,
                        ),
                        child: Semantics(
                          label: 'Transposición actual $_semitones semitonos',
                          child: Text(
                            _currentKey,
                            style: AppTheme.chordStyle(context, fontSize: 18),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('transpose-up'),
                      tooltip: 'Subir semitono',
                      onPressed: () => _setSemitones(_semitones + 1),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: MswSpacing.xs),
                Wrap(
                  spacing: MswSpacing.md,
                  runSpacing: MswSpacing.xs,
                  children: [
                    Text(
                      'Tono original: $_originalKey',
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      'Tono actual: $_currentKey',
                      key: const Key('current-key'),
                      style: AppTheme.chordStyle(context, fontSize: 14),
                    ),
                    if (hasPlaylistKey)
                      Text(
                        'Tono playlist: ${widget.initialTargetKey}',
                        key: const Key('playlist-assigned-key'),
                        style: theme.textTheme.bodySmall,
                      ),
                    if (hasPlaylistKey || _semitones != 0)
                      Text(
                        'Diferencia: ${Transposer.formatSemitoneDifference(diffSemitones)}',
                        key: const Key('semitone-difference'),
                        style: AppTheme.monoStyle(
                          context,
                          fontSize: 13,
                          color: tokens.chord,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: MswSpacing.sm),
                DropdownButton<MusicKey>(
                  key: const Key('target-key'),
                  isExpanded: true,
                  value: _targetKey,
                  hint: const Text('Elegir tono destino'),
                  items: _targetKeys
                      .map(
                        (key) => DropdownMenuItem(
                          value: key,
                          child: Text(key.toString()),
                        ),
                      )
                      .toList(),
                  onChanged: _setTargetKey,
                ),
                const SizedBox(height: MswSpacing.xs),
                SegmentedButton<NoteNotation>(
                  key: const Key('notation-toggle'),
                  segments: const [
                    ButtonSegment(
                      value: NoteNotation.american,
                      label: Text('Americana'),
                    ),
                    ButtonSegment(
                      value: NoteNotation.latin,
                      label: Text('Latina'),
                    ),
                  ],
                  selected: {_notation},
                  onSelectionChanged: (value) =>
                      setState(() => _notation = value.first),
                ),
                if (_semitones != 0) ...[
                  const SizedBox(height: MswSpacing.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _semitones = 0;
                        _targetKey = null;
                      }),
                      child: const Text('Restablecer tono original'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.sm),
          VisualMetronomeCard(
            song: _currentSong,
            compact: true,
            onSaved: (tempo, sig) => setState(() {
              _currentSong = _currentSong.copyWith(
                tempo: tempo,
                timeSignature: sig,
              );
            }),
          ),
          const SizedBox(height: MswSpacing.sm),
          if (_selectedStructure != null) ...[
            Builder(
              builder: (context) {
                final brightness = theme.brightness;
                final dropdownStructures = _deduplicateStructures(_structures);
                final dropdownValue = _resolveStructureInList(
                  dropdownStructures,
                  targetId: _selectedStructure?.id,
                  preferredInstance: _selectedStructure,
                );
                final displayStructure = dropdownValue ?? _selectedStructure!;
                return MswSurfaceCard(
                  key: const Key('song-structure-card'),
                  padding: const EdgeInsets.all(MswSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: dropdownStructures.length > 1
                                ? DropdownButton<SongStructure>(
                                    key: const Key('structure-selector'),
                                    isExpanded: true,
                                    value: dropdownValue,
                                    underline: const SizedBox.shrink(),
                                    items: [
                                      for (final s in dropdownStructures)
                                        DropdownMenuItem(
                                          value: s,
                                          child: Text(
                                            'Estructura · ${s.name}',
                                            style: theme.textTheme.titleMedium,
                                          ),
                                        ),
                                    ],
                                    onChanged: (value) => setState(() {
                                      _selectedStructure = value;
                                    }),
                                  )
                                : Text(
                                    'Estructura · ${displayStructure.name}',
                                    style: theme.textTheme.titleMedium,
                                  ),
                          ),
                          IconButton(
                            key: const Key('edit-current-structure'),
                            tooltip: 'Editar estructura',
                            onPressed: _openStructureEditor,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      const SizedBox(height: MswSpacing.xs),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final item in displayStructure.items)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: SectionStyle.backgroundColor(
                                item.type,
                                brightness: brightness,
                              ),
                              side: BorderSide(
                                color: SectionStyle.borderColor(
                                  item.type,
                                  brightness: brightness,
                                ),
                              ),
                              label: Text(
                                item.repeatCount > 1
                                    ? '${item.name} ×${item.repeatCount}'
                                    : item.name,
                                style: TextStyle(
                                  color: SectionStyle.textColor(
                                    item.type,
                                    brightness: brightness,
                                  ),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: MswSpacing.sm),
          ],
          for (var i = 0; i < _sections.length; i++)
            _buildSectionCard(_sections[i], i),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MswSpacing.md,
            MswSpacing.xs,
            MswSpacing.md,
            MswSpacing.sm,
          ),
          child: MswPrimaryButton(
            key: const Key('start-rehearsal-fab'),
            icon: Icons.play_arrow_outlined,
            label: 'Iniciar ensayo',
            onPressed: _openRehearsalMode,
          ),
        ),
      ),
    );
  }

  Future<void> _openRehearsalMode() async {
    final rehearsalSong = _semitones == 0 && _selectedArrangement == null
        ? _currentSong
        : _currentSong.copyWith(
            originalKey: _currentKey == '—'
                ? _currentSong.originalKey
                : _currentKey,
            sections: _semitones == 0
                ? _sections
                : transposeSongSections(
                    _sections,
                    semitones: _semitones,
                    toKey: _targetKey?.toString(),
                  ),
          );
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            RehearsalPage(song: rehearsalSong, structure: _selectedStructure),
      ),
    );
  }

  Future<void> _openStructureEditor() async {
    final saved = await Navigator.of(context).push<SongStructure>(
      MaterialPageRoute(
        builder: (_) => SongStructureEditorPage(
          song: _currentSong,
          initialStructure: _selectedStructure,
        ),
      ),
    );
    if (!mounted || saved == null) return;
    await _loadStructures(
      selectStructureId: saved.id,
      fallbackStructure: saved,
    );
  }

  Future<void> _createArrangement(SongArrangement? source) async {
    final id = _currentSong.id;
    if (id == null) return;

    final currentKeyLabel = _currentKey == '—' ? null : _currentKey;
    final setup = await showArrangementSetupDialog(
      context,
      defaultName: 'Arreglo ${_arrangements.length + 1}',
      currentKey: currentKeyLabel,
    );
    if (!mounted || setup == null) return;

    var workingSections = source?.sections ?? _currentSong.sections;
    if (_semitones != 0) {
      workingSections = transposeArrangementSections(
        workingSections,
        semitones: _semitones,
        toKey: _targetKey?.toString(),
      );
    }
    if (setup.targetKey != null &&
        currentKeyLabel != null &&
        setup.targetKey != currentKeyLabel) {
      workingSections = transposeArrangementSections(
        workingSections,
        fromKey: currentKeyLabel,
        toKey: setup.targetKey,
      );
    }

    if (setup.editStructureFirst) {
      final structure = await Navigator.of(context).push<SongStructure>(
        MaterialPageRoute(
          builder: (_) => SongStructureEditorPage(
            song: _currentSong.copyWith(
              originalKey: setup.targetKey ?? _currentSong.originalKey,
              sections: workingSections,
            ),
            initialStructure: _selectedStructure,
          ),
        ),
      );
      if (!mounted || structure == null) return;
      workingSections = applyStructureToSections(workingSections, structure);
      await _loadStructures(
        selectStructureId: structure.id,
        fallbackStructure: structure,
      );
      if (!mounted) return;
    }

    final saved = await Navigator.of(context).push<SongArrangement>(
      MaterialPageRoute(
        builder: (_) => ArrangementEditorPage(
          songId: id,
          initialName: setup.name,
          initialKey: setup.targetKey,
          sections: workingSections,
          song: _currentSong,
        ),
      ),
    );
    if (!mounted || saved == null) return;
    await _loadArrangements(selectArrangementId: saved.id);
    if (!mounted) return;
    setState(() {
      _semitones = 0;
      _targetKey = null;
      if (!_arrangements.any((a) => a.id == saved.id)) {
        _arrangements = [..._arrangements, saved];
      }
      _selectedArrangement =
          _arrangements.where((a) => a.id == saved.id).firstOrNull ?? saved;
    });
  }

  Future<void> _editPhoto() async {
    final id = _currentSong.id;
    if (id == null) return;
    await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => SongPhotoPage(songId: id, songTitle: _currentSong.title),
      ),
    );
  }

  Future<void> _confirmDeleteSong() async {
    final id = _currentSong.id;
    if (id == null) return;
    final confirmed = await showMswConfirmSheet(
      context: context,
      title: '¿Eliminar canción?',
      message: 'La canción se eliminará de tu biblioteca.',
      confirmLabel: 'Eliminar canción',
      cancelButtonKey: const Key('cancel-delete-song-button'),
      confirmButtonKey: const Key('confirm-delete-song-button'),
    );
    if (confirmed && mounted) {
      await ref.read(songRepositoryProvider).delete(id);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Canción "${_currentSong.title}" eliminada')),
        );
      }
    }
  }

  Future<void> _editArrangement(SongArrangement arrangement) async {
    final saved = await Navigator.of(context).push<SongArrangement>(
      MaterialPageRoute(
        builder: (_) => ArrangementEditorPage(
          songId: arrangement.songId,
          arrangementId: arrangement.id,
          initialName: arrangement.name,
          initialKey: arrangement.key ?? _currentSong.originalKey,
          sections: arrangement.sections,
          song: _currentSong,
        ),
      ),
    );
    if (!mounted || saved == null) return;
    setState(() {
      _arrangements = [
        for (final item in _arrangements)
          if (item.id == saved.id) saved else item,
      ];
      _selectedArrangement = saved;
      _semitones = 0;
      _targetKey = null;
    });
  }

  Widget _buildSectionCard(SongSection section, int index) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final headerInfo = LyricsStructureSuggester.matchHeader(section.name);
    final displayName =
        headerInfo?.rawName ??
        (section.name.trim().isEmpty ? 'Sección' : section.name);
    final type = headerInfo?.type ?? SectionType.fromString(section.name);

    return Padding(
      key: Key('section-card-$index'),
      padding: const EdgeInsets.only(bottom: MswSpacing.sm),
      child: MswSurfaceCard(
        padding: const EdgeInsets.all(MswSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  SectionStyle.icon(type),
                  size: 16,
                  color: tokens.accentSoftForeground,
                ),
                const SizedBox(width: MswSpacing.xs),
                Expanded(
                  child: Text(
                    displayName,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: tokens.accentSoftForeground,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: MswSpacing.sm),
            for (final line in section.lines) _buildLine(line),
          ],
        ),
      ),
    );
  }

  Widget _buildLine(SongLine line) {
    final chordLine = _formatChords(line.chords);
    return Padding(
      padding: const EdgeInsets.only(bottom: MswSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (chordLine.isNotEmpty)
            Text(chordLine, style: AppTheme.chordStyle(context, fontSize: 15)),
          Text(line.content, style: AppTheme.monoStyle(context, fontSize: 15)),
        ],
      ),
    );
  }

  String _formatChords(List<ChordPlacementData> chords) {
    final buffer = StringBuffer();
    for (final placement in chords) {
      final chord = Chord.parse(placement.chord);
      final rendered = chord == null
          ? placement.chord
          : _renderChord(chord, _semitones);
      final position = placement.position;
      if (buffer.length < position) {
        buffer.write(' ' * (position - buffer.length));
      }
      if (buffer.length > position) buffer.write(' ');
      buffer.write(rendered);
    }
    return buffer.toString();
  }

  String _renderChord(Chord chord, int semitones) {
    final transposed = Transposer.transpose(
      chord,
      semitones,
      targetKey: _targetKey,
    );
    final rendered = _notation == NoteNotation.latin
        ? transposed.toLatin()
        : transposed.toAmerican();
    return rendered.toString();
  }
}

class _ToneChipButton extends StatelessWidget {
  const _ToneChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
            minHeight: MswSpacing.minTouchTarget,
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: 14,
                  color: selected
                      ? tokens.accentSoftForeground
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _targetKeys = [
  MusicKey(NoteName('C')),
  MusicKey(NoteName('D', accidental: 'b')),
  MusicKey(NoteName('D')),
  MusicKey(NoteName('E', accidental: 'b')),
  MusicKey(NoteName('E')),
  MusicKey(NoteName('F')),
  MusicKey(NoteName('G', accidental: 'b')),
  MusicKey(NoteName('G')),
  MusicKey(NoteName('A', accidental: 'b')),
  MusicKey(NoteName('A')),
  MusicKey(NoteName('B', accidental: 'b')),
  MusicKey(NoteName('B')),
];
