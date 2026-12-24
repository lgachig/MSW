import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/medley_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../playlists/playlist_dialogs.dart';
import '../rehearsal/rehearsal_page.dart';

class MedleyEditorPage extends ConsumerStatefulWidget {
  const MedleyEditorPage({super.key, this.initialMedley});

  final MedleyPlan? initialMedley;

  @override
  ConsumerState<MedleyEditorPage> createState() => _MedleyEditorPageState();
}

class _MedleyEditorPageState extends ConsumerState<MedleyEditorPage> {
  late final TextEditingController _nameController;
  late int _tempo;
  late TimeSignature _timeSignature;
  late List<MedleySegment> _segments;

  Map<int, SongDocument> _songsById = const {};
  List<SongDocument> _allSongs = const [];
  bool _loadingSongs = true;
  bool _saving = false;
  int _idSeed = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialMedley;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _tempo = (initial?.tempo ?? 120).clamp(40, 220);
    _timeSignature =
        TimeSignature.tryParse(initial?.timeSignature) ??
        TimeSignature.fourFour;
    _segments = List<MedleySegment>.from(initial?.segments ?? const []);
    _idSeed = _segments.length;
    _loadSongs();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadSongs() async {
    try {
      final songs = await ref.read(songRepositoryProvider).readAll();
      if (!mounted) return;
      setState(() {
        _allSongs = songs;
        _songsById = {
          for (final song in songs)
            if (song.id != null) song.id!: song,
        };
        _loadingSongs = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingSongs = false);
    }
  }

  MedleyPlan _buildDraftPlan() {
    final trimmed = _nameController.text.trim();
    return MedleyPlan(
      id: widget.initialMedley?.id,
      name: trimmed.isEmpty ? 'Medley' : trimmed,
      tempo: _tempo,
      timeSignature: _timeSignature.label,
      segments: List.unmodifiable(_segments),
    );
  }

  Future<void> _addSegment() async {
    if (_allSongs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Agrega canciones en tu biblioteca primero.'),
        ),
      );
      return;
    }

    final defaultTargetKey = _segments.isNotEmpty
        ? _segments.last.effectiveKey
        : null;

    final config = await showMswBottomSheet<MedleySegment>(
      context: context,
      title: 'Añadir al medley',
      subtitle: 'Elige canción, tono y orden de secciones.',
      builder: (_) => _SegmentConfigSheet(
        songs: _allSongs,
        segmentId: 'seg_${++_idSeed}',
        suggestedTargetKey: defaultTargetKey,
      ),
    );
    if (config == null || !mounted) return;
    setState(() {
      _segments.add(config);
    });
  }

  Future<void> _editSegment(int index) async {
    final current = _segments[index];
    final song = _songsById[current.songId];
    if (song == null && _allSongs.isEmpty) return;

    final updated = await showMswBottomSheet<MedleySegment>(
      context: context,
      title: 'Estructura y tono',
      subtitle: current.songTitle,
      builder: (_) => _SegmentConfigSheet(
        songs: song != null ? [song] : _allSongs,
        segmentId: current.id,
        initialSegment: current,
        lockSongSelection: song != null,
      ),
    );
    if (updated == null || !mounted) return;
    setState(() {
      _segments[index] = updated.copyWith(bridgeAfter: current.bridgeAfter);
    });
  }

  Future<void> _configureBridge(int index) async {
    final current = _segments[index];
    final nextSegment =
        index + 1 < _segments.length ? _segments[index + 1] : null;
    final fromKey = current.effectiveKey;
    final toKey = nextSegment?.effectiveKey;

    final bridge = await showMswBottomSheet<MedleyBridge>(
      context: context,
      title: 'Puente / Transición',
      subtitle: fromKey != null && toKey != null
          ? 'Transición sugerida $fromKey → $toKey'
          : 'Define acordes y compases del enlace.',
      builder: (_) => _BridgeConfigSheet(
        initialBridge:
            current.bridgeAfter ??
            MedleyBridge.suggestTransition(fromKey, toKey),
        fromKey: fromKey,
        toKey: toKey,
      ),
    );
    if (bridge == null || !mounted) return;
    setState(() {
      _segments[index] = current.copyWith(bridgeAfter: bridge);
    });
  }

  void _removeBridge(int index) {
    setState(() {
      _segments[index] = _segments[index].copyWith(clearBridgeAfter: true);
    });
  }

  void _moveSegment(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _segments.length) return;
    setState(() {
      final moved = _segments.removeAt(index);
      _segments.insert(target, moved);
    });
  }

  void _removeSegment(int index) {
    setState(() => _segments.removeAt(index));
  }

  void _repeatSegment(int index) {
    final source = _segments[index];
    final currentEndKey = _segments.last.effectiveKey;
    setState(() {
      _segments.add(
        MedleySegment(
          id: 'seg_${++_idSeed}',
          songId: source.songId,
          songTitle: source.songTitle,
          originalKey: source.originalKey,
          targetKey: currentEndKey ?? source.targetKey,
          selectedSectionNames: List<String>.from(source.selectedSectionNames),
          sectionSteps: List<MedleySectionStep>.from(source.sectionSteps),
        ),
      );
    });
  }

  Future<void> _save() async {
    if (_segments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Agrega al menos una canción al medley.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(medleyRepositoryProvider);
      final draft = _buildDraftPlan();
      final saved = draft.id == null
          ? await repo.create(draft)
          : await repo.update(draft);
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar el medley: $e')),
      );
    }
  }

  Future<void> _rehearseMedley() async {
    if (_segments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Agrega al menos una canción para ensayar.'),
        ),
      );
      return;
    }
    final draft = _buildDraftPlan();
    final plan = compileMedleyToRehearsalPlan(draft, _songsById);
    final syntheticSong = medleyToRehearsalDocument(draft, plan);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RehearsalPage(
          song: syntheticSong,
          plan: plan,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = _buildDraftPlan();
    final progression = draft.keyProgressionLabel;
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          widget.initialMedley == null ? 'Nuevo medley' : 'Editar medley',
          style: theme.textTheme.titleLarge,
        ),
        actions: [
          IconButton(
            key: const Key('rehearse-medley-button'),
            tooltip: 'Ensayar medley',
            icon: Icon(
              Icons.play_circle_filled,
              color: tokens.accentSoftForeground,
            ),
            onPressed: _rehearseMedley,
          ),
          IconButton(
            key: const Key('save-medley-button'),
            tooltip: 'Guardar medley',
            icon: const Icon(Icons.check),
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
      body: _loadingSongs
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              top: false,
              child: Column(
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
                        TextField(
                          key: const Key('medley-name-input'),
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Nombre del medley',
                            hintText: 'Ej. Medley Adoración Domingo',
                          ),
                        ),
                        const SizedBox(height: MswSpacing.sm),
                        MswSurfaceCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: MswSpacing.md,
                            vertical: MswSpacing.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tempo y compás',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: tokens.accentSoftForeground,
                                ),
                              ),
                              const SizedBox(height: MswSpacing.xs),
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: '-5 BPM',
                                    icon: const Icon(Icons.remove),
                                    onPressed: _tempo > 40
                                        ? () => setState(
                                            () => _tempo = (_tempo - 5).clamp(
                                              40,
                                              220,
                                            ),
                                          )
                                        : null,
                                  ),
                                  Text(
                                    '$_tempo BPM',
                                    style: AppTheme.monoStyle(
                                      context,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: tokens.chord,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '+5 BPM',
                                    icon: const Icon(Icons.add),
                                    onPressed: _tempo < 220
                                        ? () => setState(
                                            () => _tempo = (_tempo + 5).clamp(
                                              40,
                                              220,
                                            ),
                                          )
                                        : null,
                                  ),
                                  const Spacer(),
                                  DropdownButton<TimeSignature>(
                                    key: const Key('medley-time-signature'),
                                    value: _timeSignature,
                                    underline: const SizedBox.shrink(),
                                    items: [
                                      for (final sig
                                          in TimeSignature.commonSignatures)
                                        DropdownMenuItem(
                                          value: sig,
                                          child: Text(sig.label),
                                        ),
                                    ],
                                    onChanged: (value) {
                                      if (value != null) {
                                        setState(() => _timeSignature = value);
                                      }
                                    },
                                  ),
                                ],
                              ),
                              if (progression.isNotEmpty) ...[
                                const SizedBox(height: MswSpacing.xs),
                                MswMetaBadge(
                                  key: const Key('medley-key-progression'),
                                  label: 'Tonos: $progression',
                                  isChordOrPulse: true,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: MswSpacing.md),
                        if (_segments.isEmpty)
                          MswSurfaceCard(
                            padding: const EdgeInsets.all(MswSpacing.lg),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.link,
                                  size: 36,
                                  color: tokens.accentSoftForeground,
                                ),
                                const SizedBox(height: MswSpacing.xs),
                                Text(
                                  'Agrega canciones y secciones para unirlas con puentes y cambios de tono.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          )
                        else
                          for (var index = 0; index < _segments.length; index++)
                            _buildSegmentBlock(
                              context,
                              theme,
                              tokens,
                              index,
                            ),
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
                          child: MswSecondaryButton(
                            key: const Key('add-medley-segment-button'),
                            icon: Icons.add,
                            label: 'Añadir canción',
                            onPressed: _addSegment,
                          ),
                        ),
                        const SizedBox(width: MswSpacing.xs),
                        Expanded(
                          child: MswPrimaryButton(
                            icon: Icons.check,
                            label: _saving ? 'Guardando…' : 'Guardar medley',
                            onPressed: _saving ? null : _save,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildSegmentBlock(
    BuildContext context,
    ThemeData theme,
    MswThemeTokens tokens,
    int index,
  ) {
    final seg = _segments[index];
    final shift = seg.semitoneShift;
    final shiftLabel = shift == null
        ? null
        : Transposer.formatSemitoneDifference(shift);
    final resolvedSteps = seg.resolvedSteps;
    final sectionsSummary = resolvedSteps.isEmpty
        ? 'Todas las secciones'
        : resolvedSteps.map((s) => s.displayLabel).join(' → ');
    final hasNext = index + 1 < _segments.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MswSurfaceCard(
          key: Key('medley-segment-$index'),
          padding: const EdgeInsets.all(MswSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 24,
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
                    child: Text(
                      seg.songTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    key: Key('move-segment-up-$index'),
                    tooltip: 'Subir',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_upward, size: 18),
                    onPressed: index > 0 ? () => _moveSegment(index, -1) : null,
                  ),
                  IconButton(
                    key: Key('move-segment-down-$index'),
                    tooltip: 'Bajar',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_downward, size: 18),
                    onPressed: hasNext ? () => _moveSegment(index, 1) : null,
                  ),
                  IconButton(
                    key: Key('edit-segment-$index'),
                    tooltip: 'Editar estructura y tono',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.tune, size: 18),
                    onPressed: () => _editSegment(index),
                  ),
                  IconButton(
                    key: Key('repeat-segment-$index'),
                    tooltip: 'Volver a agregar esta canción',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.repeat, size: 18),
                    onPressed: () => _repeatSegment(index),
                  ),
                  IconButton(
                    key: Key('remove-segment-$index'),
                    tooltip: 'Quitar del medley',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close, size: 18, color: tokens.subtleText),
                    onPressed: () => _removeSegment(index),
                  ),
                ],
              ),
              const SizedBox(height: MswSpacing.xs),
              Wrap(
                spacing: MswSpacing.xs,
                runSpacing: MswSpacing.xxs,
                children: [
                  MswMetaBadge(
                    label:
                        'Tono: ${seg.effectiveKey ?? '—'}'
                        '${shiftLabel != null ? ' ($shiftLabel)' : ''}',
                    isChordOrPulse: true,
                  ),
                  MswMetaBadge(
                    label: sectionsSummary,
                    monospace: false,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (hasNext)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: MswSpacing.xs),
            child: seg.bridgeAfter == null
                ? MswActionTileCard(
                    key: Key('add-bridge-$index'),
                    title: 'Agregar puente'
                        '${_segments[index + 1].effectiveKey != null ? ' hacia ${_segments[index + 1].effectiveKey}' : ''}',
                    subtitle: 'Sugerir transición o definir acordes',
                    onTap: () => _configureBridge(index),
                  )
                : MswSurfaceCard(
                    key: Key('bridge-card-$index'),
                    backgroundColor: tokens.accentSoftBackground,
                    borderColor: tokens.action.withValues(alpha: 0.28),
                    padding: const EdgeInsets.symmetric(
                      horizontal: MswSpacing.sm,
                      vertical: MswSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.swap_horiz,
                          size: 18,
                          color: tokens.accentSoftForeground,
                        ),
                        const SizedBox(width: MswSpacing.xs),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                seg.bridgeAfter!.label,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: tokens.accentSoftForeground,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${seg.bridgeAfter!.chords.join('  ')} · ${seg.bridgeAfter!.bars} compases',
                                style: AppTheme.monoStyle(
                                  context,
                                  fontSize: 12,
                                  color: tokens.chord,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: Key('edit-bridge-$index'),
                          tooltip: 'Editar puente',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _configureBridge(index),
                        ),
                        IconButton(
                          key: Key('remove-bridge-$index'),
                          tooltip: 'Quitar puente',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.close,
                            size: 18,
                            color: tokens.destructive,
                          ),
                          onPressed: () => _removeBridge(index),
                        ),
                      ],
                    ),
                  ),
          ),
        const SizedBox(height: MswSpacing.xs),
      ],
    );
  }
}

class _SegmentConfigSheet extends StatefulWidget {
  const _SegmentConfigSheet({
    required this.songs,
    required this.segmentId,
    this.initialSegment,
    this.suggestedTargetKey,
    this.lockSongSelection = false,
  });

  final List<SongDocument> songs;
  final String segmentId;
  final MedleySegment? initialSegment;
  final String? suggestedTargetKey;
  final bool lockSongSelection;

  @override
  State<_SegmentConfigSheet> createState() => _SegmentConfigSheetState();
}

class _SegmentConfigSheetState extends State<_SegmentConfigSheet> {
  late SongDocument _selectedSong;
  late String? _targetKey;
  late List<MedleySectionStep> _steps;

  @override
  void initState() {
    super.initState();
    _selectedSong = widget.songs.firstWhere(
      (s) => s.id == widget.initialSegment?.songId,
      orElse: () => widget.songs.first,
    );
    _targetKey =
        widget.initialSegment?.targetKey ??
        widget.suggestedTargetKey ??
        _selectedSong.originalKey;
    _initStepsForSong(_selectedSong, widget.initialSegment);
  }

  void _initStepsForSong(SongDocument song, MedleySegment? existing) {
    if (existing != null &&
        existing.songId == song.id &&
        existing.resolvedSteps.isNotEmpty) {
      _steps = List<MedleySectionStep>.from(existing.resolvedSteps);
    } else {
      _steps = [
        for (final s in song.sections)
          MedleySectionStep(name: s.name, repeatCount: 1),
      ];
    }
  }

  void _addStep(String sectionName) {
    setState(() {
      _steps.add(MedleySectionStep(name: sectionName, repeatCount: 1));
    });
  }

  void _moveStep(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _steps.length) return;
    setState(() {
      final moved = _steps.removeAt(index);
      _steps.insert(target, moved);
    });
  }

  void _changeStepRepeat(int index, int delta) {
    setState(() {
      final next = (_steps[index].repeatCount + delta).clamp(1, 16);
      _steps[index] = _steps[index].copyWith(repeatCount: next);
    });
  }

  void _removeStep(int index) {
    setState(() => _steps.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final availableSectionNames = _selectedSong.sections
        .map((s) => s.name)
        .toList();
    final diff = Transposer.semitoneDifferenceBetween(
      _selectedSong.originalKey,
      _targetKey ?? _selectedSong.originalKey,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.68,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!widget.lockSongSelection)
                    DropdownButtonFormField<int>(
                      key: const Key('segment-song-dropdown'),
                      initialValue: _selectedSong.id,
                      decoration: const InputDecoration(
                        labelText: 'Canción',
                      ),
                      items: [
                        for (final song in widget.songs)
                          if (song.id != null)
                            DropdownMenuItem(
                              value: song.id,
                              child: Text(
                                '${song.title} (${song.originalKey ?? '—'})',
                              ),
                            ),
                      ],
                      onChanged: (songId) {
                        if (songId == null) return;
                        final song = widget.songs.firstWhere(
                          (s) => s.id == songId,
                        );
                        setState(() {
                          _selectedSong = song;
                          _targetKey =
                              widget.suggestedTargetKey ?? song.originalKey;
                          _initStepsForSong(song, null);
                        });
                      },
                    ),
                  const SizedBox(height: MswSpacing.sm),
                  Text(
                    'Tonalidad en el medley'
                    '${diff != null ? ' (${Transposer.formatSemitoneDifference(diff)})' : ''}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: tokens.accentSoftForeground,
                    ),
                  ),
                  const SizedBox(height: MswSpacing.xs),
                  Wrap(
                    spacing: MswSpacing.xxs,
                    runSpacing: MswSpacing.xxs,
                    children: [
                      for (final keyOpt in playlistKeyOptions)
                        ChoiceChip(
                          key: Key('segment-key-$keyOpt'),
                          label: Text(keyOpt),
                          selected: _targetKey == keyOpt,
                          onSelected: (_) =>
                              setState(() => _targetKey = keyOpt),
                        ),
                    ],
                  ),
                  if (availableSectionNames.isNotEmpty) ...[
                    const SizedBox(height: MswSpacing.md),
                    Text(
                      'Agregar sección a la estructura',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: tokens.accentSoftForeground,
                      ),
                    ),
                    const SizedBox(height: MswSpacing.xs),
                    Wrap(
                      spacing: MswSpacing.xxs,
                      runSpacing: MswSpacing.xxs,
                      children: [
                        for (final secName in availableSectionNames)
                          ActionChip(
                            key: Key('add-segment-section-$secName'),
                            avatar: const Icon(Icons.add, size: 16),
                            label: Text(secName),
                            onPressed: () => _addStep(secName),
                          ),
                      ],
                    ),
                    const SizedBox(height: MswSpacing.sm),
                    Text(
                      'Orden y repeticiones en el medley',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: tokens.accentSoftForeground,
                      ),
                    ),
                    const SizedBox(height: MswSpacing.xs),
                    if (_steps.isEmpty)
                      Text(
                        'Sin secciones seleccionadas (se usará toda la canción 1x).',
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      for (var i = 0; i < _steps.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: MswSpacing.xs),
                          child: MswSurfaceCard(
                            key: Key('segment-step-$i'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: MswSpacing.sm,
                              vertical: MswSpacing.xxs,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${i + 1}. ${_steps[i].name}',
                                    style: theme.textTheme.titleSmall,
                                  ),
                                ),
                                IconButton(
                                  key: Key('step-dec-$i'),
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove, size: 16),
                                  onPressed: _steps[i].repeatCount > 1
                                      ? () => _changeStepRepeat(i, -1)
                                      : null,
                                ),
                                Text(
                                  '${_steps[i].repeatCount}x',
                                  key: Key('step-repeat-$i'),
                                  style: AppTheme.monoStyle(
                                    context,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                IconButton(
                                  key: Key('step-inc-$i'),
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add, size: 16),
                                  onPressed: () => _changeStepRepeat(i, 1),
                                ),
                                IconButton(
                                  key: Key('step-up-$i'),
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.arrow_upward,
                                    size: 16,
                                  ),
                                  onPressed: i > 0
                                      ? () => _moveStep(i, -1)
                                      : null,
                                ),
                                IconButton(
                                  key: Key('step-down-$i'),
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.arrow_downward,
                                    size: 16,
                                  ),
                                  onPressed: i + 1 < _steps.length
                                      ? () => _moveStep(i, 1)
                                      : null,
                                ),
                                IconButton(
                                  key: Key('step-remove-$i'),
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: () => _removeStep(i),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: MswSpacing.sm),
          MswPrimaryButton(
            key: const Key('confirm-segment-button'),
            label: 'Confirmar segmento',
            onPressed: _selectedSong.id == null
                ? null
                : () {
                    final names = _steps.map((s) => s.name).toList();
                    Navigator.of(context).pop(
                      MedleySegment(
                        id: widget.segmentId,
                        songId: _selectedSong.id!,
                        songTitle: _selectedSong.title,
                        originalKey: _selectedSong.originalKey,
                        targetKey: _targetKey,
                        selectedSectionNames: names,
                        sectionSteps: List<MedleySectionStep>.unmodifiable(
                          _steps,
                        ),
                      ),
                    );
                  },
          ),
        ],
      ),
    );
  }
}

class _BridgeConfigSheet extends StatefulWidget {
  const _BridgeConfigSheet({
    required this.initialBridge,
    this.fromKey,
    this.toKey,
  });

  final MedleyBridge initialBridge;
  final String? fromKey;
  final String? toKey;

  @override
  State<_BridgeConfigSheet> createState() => _BridgeConfigSheetState();
}

class _BridgeConfigSheetState extends State<_BridgeConfigSheet> {
  late final TextEditingController _labelController;
  late final TextEditingController _chordsController;
  late final TextEditingController _notesController;
  late int _bars;

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(text: widget.initialBridge.label);
    _chordsController = TextEditingController(
      text: widget.initialBridge.chords.join(' '),
    );
    _notesController = TextEditingController(
      text: widget.initialBridge.notes ?? '',
    );
    _bars = widget.initialBridge.bars.clamp(1, 16);
  }

  @override
  void dispose() {
    _labelController.dispose();
    _chordsController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _applySuggestion() {
    final suggested = MedleyBridge.suggestTransition(
      widget.fromKey,
      widget.toKey,
      bars: _bars,
    );
    setState(() {
      _labelController.text = suggested.label;
      _chordsController.text = suggested.chords.join(' ');
      _notesController.text = suggested.notes ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('bridge-label-input'),
          controller: _labelController,
          decoration: const InputDecoration(labelText: 'Nombre del puente'),
        ),
        const SizedBox(height: MswSpacing.sm),
        TextField(
          key: const Key('bridge-chords-input'),
          controller: _chordsController,
          style: AppTheme.monoStyle(context, fontSize: 14),
          decoration: const InputDecoration(
            labelText: 'Acordes (separados por espacio)',
            hintText: 'Ej. G/B A7sus4 A7',
          ),
        ),
        const SizedBox(height: MswSpacing.xs),
        MswSecondaryButton(
          key: const Key('suggest-bridge-chords-button'),
          icon: Icons.auto_fix_high,
          label: widget.fromKey != null && widget.toKey != null
              ? 'Sugerir modulación ${widget.fromKey} → ${widget.toKey}'
              : 'Sugerir puente',
          onPressed: _applySuggestion,
        ),
        const SizedBox(height: MswSpacing.sm),
        MswSurfaceCard(
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.md,
            vertical: MswSpacing.xs,
          ),
          child: Row(
            children: [
              Text('Compases', style: theme.textTheme.bodyMedium),
              const Spacer(),
              DropdownButton<int>(
                key: const Key('bridge-bars-dropdown'),
                value: [2, 4, 8].contains(_bars) ? _bars : 4,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 2, child: Text('2 compases')),
                  DropdownMenuItem(value: 4, child: Text('4 compases')),
                  DropdownMenuItem(value: 8, child: Text('8 compases')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _bars = val);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: MswSpacing.sm),
        TextField(
          key: const Key('bridge-notes-input'),
          controller: _notesController,
          decoration: const InputDecoration(
            labelText: 'Indicaciones (opcional)',
          ),
        ),
        const SizedBox(height: MswSpacing.md),
        MswSecondaryButton(
          label: 'Cancelar',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: MswSpacing.xs),
        MswPrimaryButton(
          key: const Key('confirm-bridge-button'),
          label: 'Guardar puente',
          onPressed: () {
            final chords = _chordsController.text
                .trim()
                .split(RegExp(r'\s+'))
                .where((c) => c.isNotEmpty)
                .toList();
            final notes = _notesController.text.trim();
            Navigator.of(context).pop(
              MedleyBridge(
                label: _labelController.text.trim().isEmpty
                    ? 'Puente de transición'
                    : _labelController.text.trim(),
                chords: chords,
                bars: _bars,
                notes: notes.isEmpty ? null : notes,
              ),
            );
          },
        ),
      ],
    );
  }
}
