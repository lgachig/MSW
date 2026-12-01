import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../structure/song_structure_editor_page.dart';
import 'song_editor_page.dart';

const List<String> _arrangementBaseKeys = [
  'C',
  'Db',
  'D',
  'Eb',
  'E',
  'F',
  'Gb',
  'G',
  'Ab',
  'A',
  'Bb',
  'B',
];

bool _isMinorKeyLabel(String? key) {
  if (key == null) return false;
  final trimmed = key.trim();
  return trimmed.endsWith('m') && !trimmed.endsWith('maj');
}

String _formatKeyChoice(String baseRoot, {required bool minor}) =>
    minor ? '${baseRoot}m' : baseRoot;

/// Transposes all chord placements across [sections] from [fromKey] to [toKey],
/// or by an explicit [semitones] offset.
List<SongSection> transposeArrangementSections(
  List<SongSection> sections, {
  String? fromKey,
  String? toKey,
  int? semitones,
}) {
  final targetRoot = toKey == null
      ? null
      : (Chord.parse(toKey.trim())?.root ?? NoteName.parse(toKey.trim()));
  final targetMusicKey = targetRoot == null ? null : MusicKey(targetRoot);

  int delta = semitones ?? 0;
  if (semitones == null && fromKey != null && targetMusicKey != null) {
    final sourceRoot =
        Chord.parse(fromKey.trim())?.root ?? NoteName.parse(fromKey.trim());
    if (sourceRoot != null) {
      delta = MusicKey(sourceRoot).semitonesTo(targetMusicKey);
    }
  }

  final normalizedDelta = (delta % 12 + 12) % 12;
  if (normalizedDelta == 0 && targetMusicKey == null) {
    return sections;
  }

  return sections
      .map(
        (section) => SongSection(
          name: section.name,
          position: section.position,
          lines: section.lines
              .map(
                (line) => SongLine(
                  content: line.content,
                  position: line.position,
                  chords: line.chords
                      .map((placement) {
                        final parsed = Chord.parse(placement.chord);
                        if (parsed == null) return placement;
                        final transposed = Transposer.transpose(
                          parsed,
                          normalizedDelta,
                          targetKey: targetMusicKey,
                        );
                        return ChordPlacementData(
                          chord: transposed.toAmerican().toString(),
                          position: placement.position,
                        );
                      })
                      .toList(growable: false),
                ),
              )
              .toList(growable: false),
        ),
      )
      .toList(growable: false);
}

/// Applies the order and repetitions of [structure] onto [availableSections].
List<SongSection> applyStructureToSections(
  List<SongSection> availableSections,
  SongStructure structure,
) {
  if (availableSections.isEmpty || structure.items.isEmpty) {
    return availableSections;
  }

  String norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
      .replaceAll(RegExp(r'[^a-z0-9áéíóúñ]'), '');

  SongSection? findMatch(StructureItem item) {
    final targetNorm = norm(item.name);
    for (final s in availableSections) {
      if (norm(s.name) == targetNorm) return s;
    }
    for (final s in availableSections) {
      final sNorm = norm(s.name);
      if (sNorm.contains(targetNorm) || targetNorm.contains(sNorm)) return s;
    }
    for (final s in availableSections) {
      if (SectionType.fromString(s.name) == item.type) return s;
    }
    return null;
  }

  final result = <SongSection>[];
  for (final item in structure.items) {
    final matched = findMatch(item);
    final label = item.repeatCount > 1
        ? '${item.name} (${item.repeatCount}x)'
        : item.name;
    result.add(
      SongSection(
        name: label,
        position: result.length,
        lines: matched?.lines ?? const [],
      ),
    );
  }
  return result;
}

class ArrangementSetupResult {
  const ArrangementSetupResult({
    required this.name,
    required this.targetKey,
    required this.editStructureFirst,
  });

  final String name;
  final String? targetKey;
  final bool editStructureFirst;
}

/// Prompts Luis whether to keep or change the song key and whether to edit
/// structure before entering the arrangement editor.
Future<ArrangementSetupResult?> showArrangementSetupDialog(
  BuildContext context, {
  required String defaultName,
  String? currentKey,
}) {
  return showDialog<ArrangementSetupResult>(
    context: context,
    builder: (_) => _ArrangementSetupDialog(
      defaultName: defaultName,
      currentKey: currentKey,
    ),
  );
}

class _ArrangementSetupDialog extends StatefulWidget {
  const _ArrangementSetupDialog({
    required this.defaultName,
    this.currentKey,
  });

  final String defaultName;
  final String? currentKey;

  @override
  State<_ArrangementSetupDialog> createState() =>
      _ArrangementSetupDialogState();
}

class _ArrangementSetupDialogState extends State<_ArrangementSetupDialog> {
  late final TextEditingController _nameController;
  bool _changeKey = false;
  late String _selectedKey;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.defaultName);
    final minor = _isMinorKeyLabel(widget.currentKey);
    final initialRoot = widget.currentKey == null
        ? null
        : (Chord.parse(widget.currentKey!)?.root ??
              NoteName.parse(widget.currentKey!));
    _selectedKey = initialRoot != null
        ? _formatKeyChoice(initialRoot.toAmerican().toString(), minor: minor)
        : 'C';
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseKey = widget.currentKey;
    final minor = _isMinorKeyLabel(baseKey);
    final finalKey = _changeKey ? _selectedKey : baseKey;
    final name = _nameController.text.trim().isEmpty
        ? widget.defaultName
        : _nameController.text.trim();

    return AlertDialog(
      title: const Text('Nuevo arreglo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('arrangement-setup-name'),
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nombre del arreglo',
              ),
            ),
            const SizedBox(height: 16),
            Text(
              baseKey != null
                  ? 'Nota actual: $baseKey. ¿Deseas mantener la nota o cambiar de tonalidad?'
                  : '¿Deseas asignar o cambiar la tonalidad del arreglo?',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('arrangement-keep-key-chip'),
                  label: Text(
                    baseKey != null ? 'Mantener nota ($baseKey)' : 'Mantener nota',
                  ),
                  selected: !_changeKey,
                  onSelected: (_) => setState(() => _changeKey = false),
                ),
                ChoiceChip(
                  key: const Key('arrangement-change-key-chip'),
                  label: const Text('Cambiar nota'),
                  selected: _changeKey,
                  onSelected: (_) => setState(() => _changeKey = true),
                ),
              ],
            ),
            if (_changeKey) ...[
              const SizedBox(height: 12),
              const Text(
                'Nueva tonalidad:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final root in _arrangementBaseKeys)
                    Builder(
                      builder: (context) {
                        final label = _formatKeyChoice(root, minor: minor);
                        return ChoiceChip(
                          key: Key('setup-key-$label'),
                          label: Text(label),
                          selected: _selectedKey == label,
                          onSelected: (_) =>
                              setState(() => _selectedKey = label),
                        );
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        OutlinedButton.icon(
          key: const Key('arrangement-setup-structure-button'),
          onPressed: () => Navigator.of(context).pop(
            ArrangementSetupResult(
              name: name,
              targetKey: finalKey,
              editStructureFirst: true,
            ),
          ),
          icon: const Icon(Icons.reorder, size: 18),
          label: const Text('Cambiar estructura'),
        ),
        FilledButton.icon(
          key: const Key('arrangement-setup-edit-button'),
          onPressed: () => Navigator.of(context).pop(
            ArrangementSetupResult(
              name: name,
              targetKey: finalKey,
              editStructureFirst: false,
            ),
          ),
          icon: const Icon(Icons.edit, size: 18),
          label: const Text('Editar canción'),
        ),
      ],
    );
  }
}

class ArrangementEditorPage extends ConsumerStatefulWidget {
  const ArrangementEditorPage({
    super.key,
    required this.songId,
    required this.initialName,
    required this.sections,
    this.arrangementId,
    this.initialKey,
    this.song,
  });

  final int songId;
  final int? arrangementId;
  final String initialName;
  final List<SongSection> sections;
  final String? initialKey;
  final SongDocument? song;

  @override
  ConsumerState<ArrangementEditorPage> createState() =>
      _ArrangementEditorPageState();
}

class _ArrangementEditorPageState extends ConsumerState<ArrangementEditorPage> {
  late final TextEditingController _name;
  late final TextEditingController _content;
  String? _currentKey;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
    _content = TextEditingController(
      text: SongTextParser.format(widget.sections),
    );
    _currentKey = widget.initialKey;
  }

  @override
  void dispose() {
    _name.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _changeArrangementKey() async {
    final minor = _isMinorKeyLabel(_currentKey);
    final chosen = await showModalBottomSheet<String>(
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
                  'Cambiar tonalidad del arreglo',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final root in _arrangementBaseKeys)
                      Builder(
                        builder: (context) {
                          final label = _formatKeyChoice(root, minor: minor);
                          return ChoiceChip(
                            key: Key('editor-key-$label'),
                            label: Text(label),
                            selected: _currentKey == label,
                            onSelected: (_) =>
                                Navigator.of(sheetContext).pop(label),
                          );
                        },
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

    final parsedSections = SongTextParser.parse(_content.text);
    final transposed = _currentKey != null
        ? transposeArrangementSections(
            parsedSections,
            fromKey: _currentKey,
            toKey: chosen,
          )
        : parsedSections;

    setState(() {
      _currentKey = chosen;
      _content.text = SongTextParser.format(transposed);
    });
  }

  Future<void> _editStructure() async {
    final parsedSections = SongTextParser.parse(_content.text);
    final baseSong =
        widget.song ??
        SongDocument(
          id: widget.songId,
          title: _name.text.trim().isEmpty ? widget.initialName : _name.text,
          originalKey: _currentKey,
          sections: parsedSections,
        );
    final structure = await Navigator.of(context).push<SongStructure>(
      MaterialPageRoute(
        builder: (_) => SongStructureEditorPage(
          song: baseSong.copyWith(
            sections: parsedSections,
            originalKey: _currentKey,
          ),
        ),
      ),
    );
    if (structure == null || !mounted) return;
    final updatedSections = applyStructureToSections(parsedSections, structure);
    setState(() {
      _content.text = SongTextParser.format(updatedSections);
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _content.text.trim().isEmpty) {
      setState(() => _error = 'Ingresa un nombre y contenido');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repository = ref.read(songRepositoryProvider);
    final value = SongArrangement(
      id: widget.arrangementId,
      songId: widget.songId,
      name: name,
      key: _currentKey,
      sections: SongTextParser.parse(_content.text),
    );
    try {
      final saved = widget.arrangementId == null
          ? await repository.createArrangement(value)
          : await repository.updateArrangement(value);
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar el arreglo: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.arrangementId == null ? 'Nuevo arreglo' : 'Editar arreglo',
      ),
      actions: [
        IconButton(
          key: const Key('save-arrangement-appbar-button'),
          tooltip: 'Guardar arreglo',
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nombre del arreglo'),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Nota: ${_currentKey ?? 'Sin especificar'}',
                  key: const Key('arrangement-editor-key'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                OutlinedButton.icon(
                  key: const Key('arrangement-change-key-button'),
                  onPressed: _changeArrangementKey,
                  icon: const Icon(Icons.music_note, size: 18),
                  label: const Text('Cambiar nota'),
                ),
                OutlinedButton.icon(
                  key: const Key('arrangement-edit-structure-button'),
                  onPressed: _editStructure,
                  icon: const Icon(Icons.reorder, size: 18),
                  label: const Text('Cambiar estructura'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _content,
          minLines: 16,
          maxLines: 28,
          style: const TextStyle(fontFamily: 'monospace'),
          decoration: const InputDecoration(
            labelText: 'Letra y acordes',
            border: OutlineInputBorder(),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, key: const Key('arrangement-save-error')),
          ),
        const SizedBox(height: 20),
        FilledButton.icon(
          key: const Key('save-arrangement-button'),
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save),
          label: Text(_saving ? 'Guardando…' : 'Guardar arreglo'),
        ),
      ],
    ),
  );
}
