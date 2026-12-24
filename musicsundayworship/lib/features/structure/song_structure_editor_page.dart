import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai_trace_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../capture/ai_guard_service.dart';

/// Provides distinct colors and icons for each musical section type across
/// light and dark themes with accessible foreground contrast.
class SectionStyle {
  const SectionStyle._();

  static MaterialColor _swatch(SectionType type) => switch (type) {
    SectionType.intro => Colors.teal,
    SectionType.verso => Colors.blue,
    SectionType.precoro => Colors.purple,
    SectionType.coro => Colors.amber,
    SectionType.puente => Colors.green,
    SectionType.interludio => Colors.indigo,
    SectionType.finalSection => Colors.red,
    SectionType.otro => Colors.grey,
  };

  static Color backgroundColor(
    SectionType type, {
    Brightness brightness = Brightness.light,
  }) {
    final swatch = _swatch(type);
    if (brightness == Brightness.dark) {
      return swatch.shade900.withValues(alpha: 0.48);
    }
    return type == SectionType.otro ? Colors.grey.shade100 : swatch.shade50;
  }

  static Color borderColor(
    SectionType type, {
    Brightness brightness = Brightness.light,
  }) {
    final swatch = _swatch(type);
    if (brightness == Brightness.dark) {
      return swatch.shade400.withValues(alpha: 0.78);
    }
    return switch (type) {
      SectionType.coro => Colors.amber.shade500,
      SectionType.puente => Colors.green.shade400,
      SectionType.otro => Colors.grey.shade400,
      _ => swatch.shade300,
    };
  }

  static Color textColor(
    SectionType type, {
    Brightness brightness = Brightness.light,
  }) {
    final swatch = _swatch(type);
    return brightness == Brightness.dark ? swatch.shade100 : swatch.shade900;
  }

  static IconData icon(SectionType type) => switch (type) {
    SectionType.intro => Icons.play_circle_outline,
    SectionType.verso => Icons.format_quote,
    SectionType.precoro => Icons.trending_up,
    SectionType.coro => Icons.star_rounded,
    SectionType.puente => Icons.wb_sunny_outlined,
    SectionType.interludio => Icons.music_note,
    SectionType.finalSection => Icons.flag_outlined,
    SectionType.otro => Icons.label_outline,
  };
}

/// Interactive screen to reorder sections with drag & drop and adjust repetitions.
class SongStructureEditorPage extends ConsumerStatefulWidget {
  const SongStructureEditorPage({
    super.key,
    required this.song,
    this.initialStructure,
    this.onStructureSaved,
  });

  final SongDocument song;
  final SongStructure? initialStructure;
  final ValueChanged<SongStructure>? onStructureSaved;

  @override
  ConsumerState<SongStructureEditorPage> createState() =>
      _SongStructureEditorPageState();
}

class _SongStructureEditorPageState
    extends ConsumerState<SongStructureEditorPage> {
  late final TextEditingController _nameController;
  late List<StructureItem> _items;
  List<SongStructure> _availableStructures = const [];
  SongStructure? _selectedStructure;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initializeStructure(widget.initialStructure);
    _loadAllStructures();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _initializeStructure(SongStructure? structure) {
    if (structure != null) {
      _selectedStructure = structure;
      _nameController = TextEditingController(text: structure.name);
      _items = List<StructureItem>.from(structure.items);
    } else {
      // Build default structure from song sections
      final defaultItems = <StructureItem>[];
      if (widget.song.sections.isNotEmpty) {
        final proposal =
            LyricsStructureSuggester.suggestFromSections(widget.song.sections);
        if (proposal.items.isNotEmpty) {
          defaultItems.addAll(proposal.items);
        } else {
          for (var i = 0; i < widget.song.sections.length; i++) {
            final sec = widget.song.sections[i];
            final header = LyricsStructureSuggester.matchHeader(sec.name);
            final name = header?.rawName ??
                (sec.name.trim().isEmpty ? 'Sección ${i + 1}' : sec.name);
            final type = header?.type ?? SectionType.fromString(sec.name);
            defaultItems.add(
              StructureItem(
                id: 'sec_${sec.position}_$i',
                type: type,
                name: name,
                repeatCount: header?.repeatCount ?? 1,
              ),
            );
          }
        }
      } else {
        defaultItems.addAll([
          const StructureItem(
            id: 'init_intro',
            type: SectionType.intro,
            name: 'Intro',
            repeatCount: 1,
          ),
          const StructureItem(
            id: 'init_verso',
            type: SectionType.verso,
            name: 'Verso 1',
            repeatCount: 1,
          ),
          const StructureItem(
            id: 'init_coro',
            type: SectionType.coro,
            name: 'Coro',
            repeatCount: 2,
          ),
        ]);
      }

      _nameController = TextEditingController(text: 'Estructura Estándar');
      _items = defaultItems;
    }
  }

  Future<void> _loadAllStructures() async {
    final songId = widget.song.id;
    if (songId == null) return;
    try {
      final repo = ref.read(songRepositoryProvider);
      final structures = await repo.readStructures(songId);
      if (!mounted) return;
      setState(() {
        _availableStructures = structures;
      });
    } catch (_) {}
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (oldIndex < newIndex) {
        newIndex -= 1;
      }
      final item = _items.removeAt(oldIndex);
      _items.insert(newIndex, item);
    });
  }

  void _updateRepeatCount(int index, int newCount) {
    if (newCount < 1 || newCount > 99) return;
    setState(() {
      _items[index] = _items[index].copyWith(repeatCount: newCount);
    });
  }

  List<SongSection> _getMatchingSongSections(SectionType type) {
    return widget.song.sections.where((sec) {
      final header = LyricsStructureSuggester.matchHeader(sec.name);
      final secType = header?.type ?? SectionType.fromString(sec.name);
      return secType == type;
    }).toList();
  }

  void _addSectionItem({
    required SectionType type,
    required String name,
    int repeatCount = 1,
  }) {
    setState(() {
      _items.add(
        StructureItem(
          id: 'item_${DateTime.now().millisecondsSinceEpoch}_${_items.length}',
          type: type,
          name: name,
          repeatCount: repeatCount,
        ),
      );
    });
  }

  Future<void> _addSection(SectionType type) async {
    final matchingSections = _getMatchingSongSections(type);

    // If there are multiple matching sections in the song, or if it's Verso and the song has at least 1 verse:
    if (matchingSections.length > 1 ||
        (type == SectionType.verso && matchingSections.isNotEmpty)) {
      await _showAddSectionPicker(type, matchingSections);
      return;
    }

    // If there is exactly 1 section of this type in the song, use its exact name
    if (matchingSections.length == 1) {
      _addSectionItem(type: type, name: matchingSections.first.name);
      return;
    }

    // Fallback when song has no sections matching this type
    final count = _items.where((i) => i.type == type).length + 1;
    final name = type == SectionType.verso || type == SectionType.puente
        ? '${type.displayName} $count'
        : type.displayName;

    _addSectionItem(type: type, name: name);
  }

  Future<void> _showAddSectionPicker(
    SectionType type,
    List<SongSection> matchingSections,
  ) async {
    final bgColor = SectionStyle.backgroundColor(type);
    final borderColor = SectionStyle.borderColor(type);
    final textColor = SectionStyle.textColor(type);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (bottomSheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Icon(SectionStyle.icon(type), color: textColor, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Agregar ${type.displayName}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Selecciona cuál ${type.displayName.toLowerCase()} deseas añadir a la estructura:',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(bottomSheetContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // List of matching sections
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.45,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: matchingSections.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final sec = matchingSections[idx];
                      final snippet = sec.lines
                          .map((l) => l.content.trim())
                          .where((t) => t.isNotEmpty)
                          .take(2)
                          .join(' / ');

                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: Key('select-section-${sec.name.toLowerCase().replaceAll(' ', '-')}'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            Navigator.of(bottomSheetContext).pop();
                            _addSectionItem(type: type, name: sec.name);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: bgColor.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: borderColor.withValues(alpha: 0.3),
                                  child: Text(
                                    '${idx + 1}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: textColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sec.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: textColor,
                                        ),
                                      ),
                                      if (snippet.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          snippet,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontStyle: FontStyle.italic,
                                            color: Colors.grey.shade700,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                Icon(Icons.add_circle_outline, color: textColor, size: 22),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 12),
                const Divider(),

                // Option to add a new generic section (e.g. "Verso 3")
                ListTile(
                  key: const Key('add-new-custom-section-tile'),
                  dense: true,
                  leading: const Icon(Icons.add, color: Colors.blueAccent),
                  title: Text(
                    'Crear nuevo ${type.displayName} (${type.displayName} ${_items.where((i) => i.type == type).length + 1})',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  onTap: () {
                    Navigator.of(bottomSheetContext).pop();
                    final count = _items.where((i) => i.type == type).length + 1;
                    _addSectionItem(type: type, name: '${type.displayName} $count');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showChangeSectionNameDialog(int index, StructureItem item) async {
    final controller = TextEditingController(text: item.name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Renombrar sección'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nombre de la sección',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.of(dialogCtx).pop(text);
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty && mounted) {
      setState(() {
        _items[index] = item.copyWith(name: result);
      });
    }
  }

  void _removeItem(int index) {
    setState(() {
      _items.removeAt(index);
    });
  }

  Future<void> _duplicateStructure() async {
    final newName = '${_nameController.text.trim()} (Copia)';
    setState(() {
      _selectedStructure = null;
      _nameController.text = newName;
      _items = _items
          .map(
            (i) => i.copyWith(
              id: 'copy_${DateTime.now().microsecondsSinceEpoch}_${i.id}',
            ),
          )
          .toList();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Estructura duplicada como "$newName"'),
        backgroundColor: Colors.blue.shade700,
      ),
    );
  }

  Future<void> _saveStructure() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = 'Ingresa un nombre para la estructura');
      return;
    }
    if (_items.isEmpty) {
      setState(() => _errorMessage = 'Agrega al menos una sección');
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(songRepositoryProvider);
      final structure = SongStructure(
        id: _selectedStructure?.id,
        songId: widget.song.id,
        name: name,
        items: List<StructureItem>.from(_items),
        isDefault: _selectedStructure?.isDefault ?? false,
      );

      final saved = structure.id != null
          ? await repo.updateStructure(structure)
          : await repo.createStructure(structure);

      widget.onStructureSaved?.call(saved);

      if (!mounted) return;
      setState(() {
        _saving = false;
        _selectedStructure = saved;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Estructura "${saved.name}" guardada exitosamente'),
          backgroundColor: Colors.green.shade800,
        ),
      );

      Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = 'Error al guardar estructura: $e';
      });
    }
  }

  Future<void> _showSuggestStructureDialog() async {
    final buffer = StringBuffer();
    for (final sec in widget.song.sections) {
      final header = LyricsStructureSuggester.matchHeader(sec.name);
      if (header != null) {
        buffer.writeln('[${header.rawName}]');
      }
      for (final line in sec.lines) {
        if (line.chords.isNotEmpty) {
          final chordRow = StringBuffer();
          for (final c in line.chords) {
            if (chordRow.length < c.position) {
              chordRow.write(' ' * (c.position - chordRow.length));
            }
            chordRow.write(c.chord);
          }
          buffer.writeln(chordRow.toString());
        }
        buffer.writeln(line.content);
      }
      buffer.writeln();
    }

    final lyricsController = TextEditingController(
      text: buffer.toString().trim(),
    );

    var applied = false;
    StructureProposal? lastProposal = LyricsStructureSuggester.suggestFromText(
      lyricsController.text,
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final proposal = LyricsStructureSuggester.suggestFromText(
              lyricsController.text,
            );
            lastProposal = proposal;

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
                top: 16,
                left: 16,
                right: 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          color: Theme.of(ctx).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Estructura propuesta desde la letra',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('close-suggestion-modal'),
                          tooltip: 'Cerrar sugerencia',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(bottomSheetContext),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pega o edita la letra para detectar automáticamente estrofas, coros, pre-coros y puentes.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('suggestion-lyrics-input'),
                      controller: lyricsController,
                      minLines: 4,
                      maxLines: 8,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Letra a analizar',
                        hintText: 'Pega aquí la letra o acordes...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    const SizedBox(height: 12),
                    if (proposal.items.isNotEmpty) ...[
                      Container(
                        key: const Key('proposal-summary-card'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(ctx).colorScheme.primaryContainer
                              .withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Theme.of(ctx).colorScheme.primary
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.lightbulb,
                                  size: 16,
                                  color: Theme.of(ctx).colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    proposal.explanation,
                                    key: const Key('proposal-explanation-text'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(ctx)
                                          .colorScheme
                                          .onPrimaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              key: const Key('proposal-preview-chips'),
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final it in proposal.items)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor:
                                        SectionStyle.backgroundColor(
                                          it.type,
                                          brightness: Theme.of(ctx).brightness,
                                        ),
                                    side: BorderSide(
                                      color: SectionStyle.borderColor(
                                        it.type,
                                        brightness: Theme.of(ctx).brightness,
                                      ),
                                    ),
                                    avatar: Icon(
                                      SectionStyle.icon(it.type),
                                      size: 14,
                                      color: SectionStyle.textColor(
                                        it.type,
                                        brightness: Theme.of(ctx).brightness,
                                      ),
                                    ),
                                    label: Text(
                                      it.name,
                                      style: TextStyle(
                                        color: SectionStyle.textColor(
                                          it.type,
                                          brightness: Theme.of(ctx).brightness,
                                        ),
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          proposal.explanation,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          key: const Key('discard-suggestion-button'),
                          onPressed: () => Navigator.pop(bottomSheetContext),
                          child: const Text('Descartar'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          key: const Key('apply-suggestion-button'),
                          icon: const Icon(Icons.check),
                          label: const Text('Aplicar estructura'),
                          onPressed: proposal.items.isEmpty
                              ? null
                              : () {
                                  applied = true;
                                  lastProposal = proposal;
                                  setState(() {
                                    _items = List<StructureItem>.from(
                                      proposal.items,
                                    );
                                  });
                                  Navigator.pop(bottomSheetContext);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Estructura aplicada (${proposal.items.length} secciones). Guarda para persistir.',
                                      ),
                                      backgroundColor:
                                          Colors.deepPurple.shade800,
                                    ),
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
      },
    );

    final recorded = lastProposal;
    if (recorded != null) {
      final rawText = lyricsController.text.trim();
      final lineCount = rawText.isEmpty ? 0 : rawText.split('\n').length;
      await ref.read(aiGuardServiceProvider).recordLocalProposal(
        agentName: 'Agente de Estructura',
        inputSummary: '${widget.song.title} ($lineCount líneas)',
        outputSummary: applied && recorded.items.isNotEmpty
            ? 'Estructura aplicada: ${recorded.items.map((e) => e.name).join(' → ')}'
            : (recorded.items.isEmpty
                ? recorded.explanation
                : 'Propuesta de ${recorded.items.length} secciones descartada'),
        decision: applied ? AiDecision.aceptada : AiDecision.descartada,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentStructure = SongStructure(
      name: _nameController.text.trim(),
      items: _items,
    );
    final expandedSections = currentStructure.expand();

    final tokens = AppTheme.tokensOf(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editor de estructura'),
        actions: [
          IconButton(
            key: const Key('suggest-structure-button'),
            tooltip: 'Sugerir estructura desde letra',
            onPressed: _showSuggestStructureDialog,
            icon: Icon(
              Icons.auto_awesome,
              color: tokens.accentSoftForeground,
            ),
          ),
          IconButton(
            key: const Key('duplicate-structure-button'),
            tooltip: 'Duplicar versión',
            onPressed: _duplicateStructure,
            icon: const Icon(Icons.copy_all_outlined),
          ),
          IconButton(
            key: const Key('save-structure-button'),
            tooltip: 'Guardar estructura',
            onPressed: _saving ? null : _saveStructure,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MswSpacing.md,
              MswSpacing.xs,
              MswSpacing.md,
              MswSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.song.title,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Bloques de letra',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: MswSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('structure-name-field'),
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Nombre de la versión de estructura',
                          isDense: true,
                          prefixIcon: Icon(Icons.folder_special_outlined, size: 20),
                        ),
                      ),
                    ),
                    if (_availableStructures.length > 1) ...[
                      const SizedBox(width: MswSpacing.xs),
                      PopupMenuButton<SongStructure>(
                        tooltip: 'Cambiar de versión',
                        icon: const Icon(Icons.swap_horiz),
                        onSelected: (structure) {
                          setState(() {
                            _selectedStructure = structure;
                            _nameController.text = structure.name;
                            _items = List<StructureItem>.from(structure.items);
                          });
                        },
                        itemBuilder: (context) => [
                          for (final s in _availableStructures)
                            PopupMenuItem(value: s, child: Text(s.name)),
                        ],
                      ),
                    ],
                  ],
                ),
                if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: MswSpacing.xs),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(color: tokens.destructive, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MswSpacing.md,
              vertical: MswSpacing.xxs,
            ),
            child: MswSurfaceCard(
              key: const Key('expanded-sequence-preview'),
              padding: const EdgeInsets.all(MswSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.playlist_play,
                        size: 18,
                        color: tokens.accentSoftForeground,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Secuencia expandida (${expandedSections.length} bloques):',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: tokens.accentSoftForeground,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: MswSpacing.xs),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < expandedSections.length; i++) ...[
                          _buildPreviewChip(expandedSections[i]),
                          if (i < expandedSections.length - 1)
                            Icon(
                              Icons.chevron_right,
                              size: 16,
                              color: tokens.subtleText,
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MswSpacing.md,
              vertical: MswSpacing.xs,
            ),
            child: Row(
              children: [
                Text(
                  'Agregar:',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                  ),
                ),
                const SizedBox(width: MswSpacing.xs),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          key: const Key('suggest-from-lyrics-chip'),
                          avatar: Icon(
                            Icons.auto_awesome,
                            size: 14,
                            color: tokens.accentSoftForeground,
                          ),
                          label: Text(
                            'Sugerir de letra',
                            style: TextStyle(
                              color: tokens.accentSoftForeground,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          backgroundColor: tokens.accentSoftBackground,
                          side: BorderSide(color: tokens.action),
                          visualDensity: VisualDensity.compact,
                          onPressed: _showSuggestStructureDialog,
                        ),
                        const SizedBox(width: MswSpacing.xs),
                        _buildAddButton(SectionType.intro),
                        _buildAddButton(SectionType.verso),
                        _buildAddButton(SectionType.precoro),
                        _buildAddButton(SectionType.coro),
                        _buildAddButton(SectionType.puente),
                        _buildAddButton(SectionType.interludio),
                        _buildAddButton(SectionType.finalSection),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Reorderable list of sections with repeat controls and color coding
          Expanded(
            child: _items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.reorder,
                          size: 48,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No hay secciones en la estructura.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text('Usa los botones de arriba para agregar.'),
                      ],
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: _items.length,
                    // ignore: deprecated_member_use
                    onReorder: _onReorder,
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      return _buildStructureCard(item, index);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewChip(StructureItem item) {
    final brightness = Theme.of(context).brightness;
    final bgColor = SectionStyle.backgroundColor(item.type, brightness: brightness);
    final txtColor = SectionStyle.textColor(item.type, brightness: brightness);
    final borderColor = SectionStyle.borderColor(item.type, brightness: brightness);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        item.name,
        style: TextStyle(
          color: txtColor,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }

  Widget _buildAddButton(SectionType type) {
    final brightness = Theme.of(context).brightness;
    final keyName = type.name.toLowerCase();
    final borderColor = SectionStyle.borderColor(type, brightness: brightness);
    final bgColor = SectionStyle.backgroundColor(type, brightness: brightness);
    final textColor = SectionStyle.textColor(type, brightness: brightness);

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Semantics(
        button: true,
        label: 'Agregar sección ${type.displayName}',
        child: ActionChip(
          key: Key('add-section-$keyName'),
          avatar: Icon(SectionStyle.icon(type), size: 14, color: textColor),
          label: Text(
            type.displayName,
            style: TextStyle(color: textColor, fontSize: 12),
          ),
          backgroundColor: bgColor,
          side: BorderSide(color: borderColor),
          visualDensity: VisualDensity.compact,
          onPressed: () => _addSection(type),
        ),
      ),
    );
  }

  Widget _buildStructureCard(StructureItem item, int index) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final textColor = SectionStyle.textColor(item.type, brightness: brightness);
    final matchingSections = _getMatchingSongSections(item.type);

    final tokens = AppTheme.tokensOf(context);
    final indexLabel = (index + 1).toString().padLeft(2, '0');

    return Semantics(
      key: ValueKey(item.id),
      container: true,
      label:
          '${item.name}, ${item.type.displayName}, repetir ${item.repeatCount} veces',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: MswSurfaceCard(
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.sm,
            vertical: MswSpacing.xs,
          ),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: 'Reordenar ${item.name}',
                  child: Icon(Icons.drag_indicator, color: tokens.subtleText),
                ),
              ),
              const SizedBox(width: MswSpacing.xs),
              Text(
                indexLabel,
                style: AppTheme.monoStyle(
                  context,
                  fontSize: 13,
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            item.name,
                            style: theme.textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (matchingSections.length > 1) ...[
                          PopupMenuButton<String>(
                            key: Key('switch-section-$index'),
                            icon: Icon(
                              Icons.arrow_drop_down,
                              color: textColor,
                              size: 20,
                            ),
                            tooltip:
                                'Cambiar a otro ${item.type.displayName.toLowerCase()}',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            onSelected: (newName) {
                              if (newName == '__rename__') {
                                _showChangeSectionNameDialog(index, item);
                              } else {
                                setState(() {
                                  _items[index] = item.copyWith(name: newName);
                                });
                              }
                            },
                            itemBuilder: (context) => [
                              for (final s in matchingSections)
                                PopupMenuItem(
                                  value: s.name,
                                  child: Row(
                                    children: [
                                      if (s.name == item.name)
                                        Icon(
                                          Icons.check,
                                          size: 16,
                                          color: textColor,
                                        )
                                      else
                                        const SizedBox(width: 16),
                                      const SizedBox(width: 8),
                                      Text(
                                        s.name,
                                        style: TextStyle(
                                          fontWeight: s.name == item.name
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const PopupMenuDivider(),
                              const PopupMenuItem(
                                value: '__rename__',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit_outlined, size: 16),
                                    SizedBox(width: 8),
                                    Text('Cambiar nombre...'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                    Text(
                      item.type.displayName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: tokens.background,
                  borderRadius: BorderRadius.circular(MswRadius.sm),
                  border: Border.all(color: tokens.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('decrement-repeat-$index'),
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      tooltip: 'Reducir repetición de ${item.name}',
                      icon: const Icon(Icons.remove),
                      onPressed: item.repeatCount > 1
                          ? () =>
                                _updateRepeatCount(index, item.repeatCount - 1)
                          : null,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        'x${item.repeatCount}',
                        key: Key('repeat-count-$index'),
                        style: AppTheme.monoStyle(
                          context,
                          fontSize: 13,
                          color: tokens.accentSoftForeground,
                        ),
                      ),
                    ),
                    IconButton(
                      key: Key('increment-repeat-$index'),
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      tooltip: 'Aumentar repetición de ${item.name}',
                      icon: const Icon(Icons.add),
                      onPressed: item.repeatCount < 99
                          ? () =>
                                _updateRepeatCount(index, item.repeatCount + 1)
                          : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: Key('delete-item-$index'),
                iconSize: 20,
                color: tokens.destructive,
                tooltip: 'Eliminar sección ${item.name}',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _removeItem(index),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
