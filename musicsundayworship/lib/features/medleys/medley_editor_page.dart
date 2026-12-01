import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/medley_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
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
    _nameController = TextEditingController(
      text: initial?.name ?? '',
    );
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

    final config = await showModalBottomSheet<MedleySegment>(
      context: context,
      isScrollControlled: true,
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

    final updated = await showModalBottomSheet<MedleySegment>(
      context: context,
      isScrollControlled: true,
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

    final bridge = await showDialog<MedleyBridge>(
      context: context,
      builder: (_) => _BridgeConfigDialog(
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

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initialMedley == null ? 'Nuevo Medley' : 'Editar Medley',
        ),
        actions: [
          IconButton(
            key: const Key('rehearse-medley-button'),
            tooltip: 'Ensayar medley',
            icon: const Icon(Icons.play_circle_filled, color: Colors.green),
            onPressed: _rehearseMedley,
          ),
          IconButton(
            key: const Key('save-medley-button'),
            tooltip: 'Guardar medley',
            icon: const Icon(Icons.save),
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
      body: _loadingSongs
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const Key('medley-name-input'),
                            controller: _nameController,
                            decoration: const InputDecoration(
                              labelText: 'Nombre del medley',
                              hintText: 'Ej. Medley Adoración Domingo',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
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
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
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
                                ],
                              ),
                              DropdownButton<TimeSignature>(
                                key: const Key('medley-time-signature'),
                                value: _timeSignature,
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
                              if (progression.isNotEmpty)
                                Chip(
                                  key: const Key('medley-key-progression'),
                                  label: Text('Tonos: $progression'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _segments.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Agrega canciones y secciones para unirlas con puentes y cambios de tono.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                          itemCount: _segments.length,
                          itemBuilder: (context, index) {
                            final seg = _segments[index];
                            final shift = seg.semitoneShift;
                            final shiftLabel = shift == null
                                ? null
                                : Transposer.formatSemitoneDifference(shift);
                            final resolvedSteps = seg.resolvedSteps;
                            final sectionsSummary = resolvedSteps.isEmpty
                                ? 'Todas las secciones'
                                : resolvedSteps
                                      .map((s) => s.displayLabel)
                                      .join(' → ');
                            final hasNext = index + 1 < _segments.length;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Card(
                                  key: Key('medley-segment-$index'),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            CircleAvatar(
                                              radius: 13,
                                              child: Text('${index + 1}'),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                seg.songTitle,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15,
                                                ),
                                              ),
                                            ),
                                            IconButton(
                                              key: Key(
                                                'move-segment-up-$index',
                                              ),
                                              tooltip: 'Subir',
                                              icon: const Icon(
                                                Icons.arrow_upward,
                                                size: 18,
                                              ),
                                              onPressed: index > 0
                                                  ? () =>
                                                        _moveSegment(index, -1)
                                                  : null,
                                            ),
                                            IconButton(
                                              key: Key(
                                                'move-segment-down-$index',
                                              ),
                                              tooltip: 'Bajar',
                                              icon: const Icon(
                                                Icons.arrow_downward,
                                                size: 18,
                                              ),
                                              onPressed: hasNext
                                                  ? () => _moveSegment(index, 1)
                                                  : null,
                                            ),
                                            IconButton(
                                              key: Key('edit-segment-$index'),
                                              tooltip:
                                                  'Editar estructura y tono',
                                              icon: const Icon(
                                                Icons.tune,
                                                size: 18,
                                              ),
                                              onPressed: () =>
                                                  _editSegment(index),
                                            ),
                                            IconButton(
                                              key: Key('repeat-segment-$index'),
                                              tooltip:
                                                  'Volver a agregar esta canción',
                                              icon: const Icon(
                                                Icons.repeat,
                                                size: 18,
                                              ),
                                              onPressed: () =>
                                                  _repeatSegment(index),
                                            ),
                                            IconButton(
                                              key: Key('remove-segment-$index'),
                                              tooltip: 'Quitar del medley',
                                              icon: const Icon(
                                                Icons.close,
                                                size: 18,
                                              ),
                                              onPressed: () =>
                                                  _removeSegment(index),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            Chip(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              label: Text(
                                                'Tono: ${seg.effectiveKey ?? '—'}'
                                                '${shiftLabel != null ? ' ($shiftLabel)' : ''}',
                                              ),
                                            ),
                                            Chip(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              label: Text(sectionsSummary),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (hasNext)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 4,
                                    ),
                                    child: seg.bridgeAfter == null
                                        ? OutlinedButton.icon(
                                            key: Key('add-bridge-$index'),
                                            onPressed: () =>
                                                _configureBridge(index),
                                            icon: const Icon(
                                              Icons.compare_arrows,
                                              size: 18,
                                            ),
                                            label: Text(
                                              'Agregar puente'
                                              '${_segments[index + 1].effectiveKey != null ? ' hacia ${_segments[index + 1].effectiveKey}' : ''}',
                                            ),
                                          )
                                        : Card(
                                            key: Key('bridge-card-$index'),
                                            color: Theme.of(context)
                                                .colorScheme
                                                .secondaryContainer
                                                .withValues(alpha: 0.55),
                                            child: ListTile(
                                              dense: true,
                                              leading: const Icon(
                                                Icons.swap_horiz,
                                              ),
                                              title: Text(
                                                seg.bridgeAfter!.label,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              subtitle: Text(
                                                '${seg.bridgeAfter!.chords.join('  ')} · ${seg.bridgeAfter!.bars} compases',
                                              ),
                                              trailing: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    key: Key(
                                                      'edit-bridge-$index',
                                                    ),
                                                    icon: const Icon(
                                                      Icons.edit,
                                                      size: 18,
                                                    ),
                                                    onPressed: () =>
                                                        _configureBridge(index),
                                                  ),
                                                  IconButton(
                                                    key: Key(
                                                      'remove-bridge-$index',
                                                    ),
                                                    icon: const Icon(
                                                      Icons.close,
                                                      size: 18,
                                                    ),
                                                    onPressed: () =>
                                                        _removeBridge(index),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                  ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-medley-segment-button'),
        onPressed: _addSegment,
        icon: const Icon(Icons.add),
        label: const Text('Agregar canción'),
      ),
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
    final availableSectionNames = _selectedSong.sections
        .map((s) => s.name)
        .toList();
    final diff = Transposer.semitoneDifferenceBetween(
      _selectedSong.originalKey,
      _targetKey ?? _selectedSong.originalKey,
    );

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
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
                      Text(
                        widget.initialSegment == null
                            ? 'Agregar canción al medley'
                            : 'Estructura y tono del segmento',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      if (!widget.lockSongSelection)
                        DropdownButtonFormField<int>(
                          key: const Key('segment-song-dropdown'),
                          initialValue: _selectedSong.id,
                          decoration: const InputDecoration(
                            labelText: 'Canción',
                            border: OutlineInputBorder(),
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
                      const SizedBox(height: 12),
                      Text(
                        'Tonalidad en el medley'
                        '${diff != null ? ' (${Transposer.formatSemitoneDifference(diff)})' : ''}:',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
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
                        const SizedBox(height: 14),
                        const Text(
                          'Agregar sección a la estructura:',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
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
                        const SizedBox(height: 10),
                        const Text(
                          'Orden y repeticiones en el medley:',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        if (_steps.isEmpty)
                          const Text(
                            'Sin secciones seleccionadas (se usará toda la canción 1x).',
                            style: TextStyle(fontSize: 12),
                          )
                        else
                          for (var i = 0; i < _steps.length; i++)
                            Card(
                              key: Key('segment-step-$i'),
                              margin: const EdgeInsets.only(bottom: 6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${i + 1}. ${_steps[i].name}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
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
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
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
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('confirm-segment-button'),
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
                child: const Text('Confirmar segmento'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BridgeConfigDialog extends StatefulWidget {
  const _BridgeConfigDialog({
    required this.initialBridge,
    this.fromKey,
    this.toKey,
  });

  final MedleyBridge initialBridge;
  final String? fromKey;
  final String? toKey;

  @override
  State<_BridgeConfigDialog> createState() => _BridgeConfigDialogState();
}

class _BridgeConfigDialogState extends State<_BridgeConfigDialog> {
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
    return AlertDialog(
      title: const Text('Puente / Transición'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('bridge-label-input'),
              controller: _labelController,
              decoration: const InputDecoration(labelText: 'Nombre del puente'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('bridge-chords-input'),
              controller: _chordsController,
              decoration: const InputDecoration(
                labelText: 'Acordes (separados por espacio)',
                hintText: 'Ej. G/B A7sus4 A7',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('suggest-bridge-chords-button'),
              onPressed: _applySuggestion,
              icon: const Icon(Icons.auto_fix_high, size: 16),
              label: Text(
                widget.fromKey != null && widget.toKey != null
                    ? 'Sugerir modulación ${widget.fromKey} → ${widget.toKey}'
                    : 'Sugerir puente',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('Compases:'),
                const Spacer(),
                DropdownButton<int>(
                  key: const Key('bridge-bars-dropdown'),
                  value: [2, 4, 8].contains(_bars) ? _bars : 4,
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
            TextField(
              key: const Key('bridge-notes-input'),
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: 'Indicaciones (opcional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('confirm-bridge-button'),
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
          child: const Text('Guardar puente'),
        ),
      ],
    );
  }
}
