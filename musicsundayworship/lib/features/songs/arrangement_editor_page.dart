import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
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
}) => transposeSongSections(
  sections,
  fromKey: fromKey,
  toKey: toKey,
  semitones: semitones,
);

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
  return showMswBottomSheet<ArrangementSetupResult>(
    context: context,
    title: 'Nuevo arreglo',
    subtitle: currentKey != null
        ? 'Nota actual: $currentKey. Elige si deseas mantenerla o cambiarla.'
        : 'Configura el nombre y tonalidad del arreglo.',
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

    final tokens = AppTheme.tokensOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('arrangement-setup-name'),
          controller: _nameController,
          decoration: const InputDecoration(labelText: 'Nombre del arreglo'),
        ),
        const SizedBox(height: MswSpacing.md),
        Wrap(
          spacing: MswSpacing.xs,
          runSpacing: MswSpacing.xs,
          children: [
            ChoiceChip(
              key: const Key('arrangement-keep-key-chip'),
              selectedColor: tokens.accentSoftBackground,
              label: Text(
                baseKey != null ? 'Mantener nota ($baseKey)' : 'Mantener nota',
              ),
              selected: !_changeKey,
              onSelected: (_) => setState(() => _changeKey = false),
            ),
            ChoiceChip(
              key: const Key('arrangement-change-key-chip'),
              selectedColor: tokens.accentSoftBackground,
              label: const Text('Cambiar nota'),
              selected: _changeKey,
              onSelected: (_) => setState(() => _changeKey = true),
            ),
          ],
        ),
        if (_changeKey) ...[
          const SizedBox(height: MswSpacing.sm),
          Text(
            'Nueva tonalidad:',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: MswSpacing.xs),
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
                      selectedColor: tokens.accentSoftBackground,
                      label: Text(
                        label,
                        style: AppTheme.chordStyle(context, fontSize: 13),
                      ),
                      selected: _selectedKey == label,
                      onSelected: (_) => setState(() => _selectedKey = label),
                    );
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: MswSpacing.md),
        MswPrimaryButton(
          key: const Key('arrangement-setup-edit-button'),
          icon: Icons.edit_outlined,
          label: 'Editar canción',
          onPressed: () => Navigator.of(context).pop(
            ArrangementSetupResult(
              name: name,
              targetKey: finalKey,
              editStructureFirst: false,
            ),
          ),
        ),
        const SizedBox(height: MswSpacing.xs),
        MswSecondaryButton(
          key: const Key('arrangement-setup-structure-button'),
          icon: Icons.reorder,
          label: 'Cambiar estructura',
          onPressed: () => Navigator.of(context).pop(
            ArrangementSetupResult(
              name: name,
              targetKey: finalKey,
              editStructureFirst: true,
            ),
          ),
        ),
        const SizedBox(height: MswSpacing.xs),
        MswSecondaryButton(
          label: 'Cancelar',
          onPressed: () => Navigator.of(context).pop(),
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
    final chosen = await showMswBottomSheet<String>(
      context: context,
      title: 'Cambiar tonalidad del arreglo',
      subtitle: 'Los acordes se transpondrán automáticamente.',
      builder: (sheetContext) {
        final tokens = AppTheme.tokensOf(sheetContext);
        return Wrap(
          spacing: MswSpacing.xs,
          runSpacing: MswSpacing.xs,
          children: [
            for (final root in _arrangementBaseKeys)
              Builder(
                builder: (context) {
                  final label = _formatKeyChoice(root, minor: minor);
                  final selected = _currentKey == label;
                  return ChoiceChip(
                    key: Key('editor-key-$label'),
                    selectedColor: tokens.accentSoftBackground,
                    label: Text(
                      label,
                      style: AppTheme.chordStyle(sheetContext, fontSize: 14),
                    ),
                    selected: selected,
                    onSelected: (_) => Navigator.of(sheetContext).pop(label),
                  );
                },
              ),
          ],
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            key: const Key('save-arrangement-appbar-button'),
            tooltip: 'Guardar arreglo',
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          MswSpacing.md,
          MswSpacing.xs,
          MswSpacing.md,
          MswSpacing.lg,
        ),
        children: [
          Text(
            widget.arrangementId == null ? 'Nuevo arreglo' : 'Editar arreglo',
            style: theme.textTheme.headlineMedium,
          ),
          if (widget.song != null) ...[
            const SizedBox(height: MswSpacing.xxs),
            Text(
              '${widget.song!.title} / Orden de ejecución',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: MswSpacing.md),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nombre del arreglo'),
          ),
          const SizedBox(height: MswSpacing.sm),
          MswSurfaceCard(
            padding: const EdgeInsets.all(MswSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nota: ${_currentKey ?? 'Sin especificar'}',
                  key: const Key('arrangement-editor-key'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: _currentKey != null ? tokens.chord : null,
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: MswSecondaryButton(
                        key: const Key('arrangement-change-key-button'),
                        icon: Icons.music_note_outlined,
                        label: 'Cambiar nota',
                        onPressed: _changeArrangementKey,
                      ),
                    ),
                    const SizedBox(width: MswSpacing.xs),
                    Expanded(
                      child: MswSecondaryButton(
                        key: const Key('arrangement-edit-structure-button'),
                        icon: Icons.reorder,
                        label: 'Cambiar estructura',
                        onPressed: _editStructure,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.sm),
          TextField(
            controller: _content,
            minLines: 14,
            maxLines: 26,
            style: AppTheme.monoStyle(context, fontSize: 15),
            decoration: const InputDecoration(
              labelText: 'Letra y acordes',
              alignLabelWithHint: true,
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: MswSpacing.sm),
              child: Text(
                _error!,
                key: const Key('arrangement-save-error'),
                style: TextStyle(color: tokens.destructive),
              ),
            ),
          const SizedBox(height: MswSpacing.md),
          MswPrimaryButton(
            key: const Key('save-arrangement-button'),
            icon: Icons.save_outlined,
            label: _saving ? 'Guardando…' : 'Guardar arreglo',
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
