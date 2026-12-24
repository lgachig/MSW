import 'package:flutter/material.dart';

import '../../data/song_repository.dart';
import '../../music_engine/chord.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';

/// Editor táctil compacto para ubicar y editar acordes sobre la letra.
class ChordEditor extends StatefulWidget {
  const ChordEditor({
    super.key,
    required this.lines,
    required this.onChanged,
    this.showHeader = true,
  });

  final List<SongLine> lines;
  final ValueChanged<List<SongLine>> onChanged;
  final bool showHeader;

  @override
  State<ChordEditor> createState() => _ChordEditorState();
}

class _ChordEditorState extends State<ChordEditor> {
  static const _characterWidth = 9.6;
  late List<SongLine> _lines;
  final _undo = <List<SongLine>>[];
  final _redo = <List<SongLine>>[];

  @override
  void initState() {
    super.initState();
    _lines = List.of(widget.lines);
  }

  @override
  void didUpdateWidget(covariant ChordEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines != widget.lines) _lines = List.of(widget.lines);
  }

  List<SongLine> _copyLines() => _lines
      .map(
        (line) => SongLine(
          content: line.content,
          position: line.position,
          chords: List.of(line.chords),
        ),
      )
      .toList();

  void _commit(List<SongLine> next) {
    _undo.add(_copyLines());
    _redo.clear();
    setState(() => _lines = next);
    widget.onChanged(List.unmodifiable(next));
  }

  void _undoEdit() {
    if (_undo.isEmpty) return;
    _redo.add(_copyLines());
    setState(() => _lines = _undo.removeLast());
    widget.onChanged(List.unmodifiable(_lines));
  }

  void _redoEdit() {
    if (_redo.isEmpty) return;
    _undo.add(_copyLines());
    setState(() => _lines = _redo.removeLast());
    widget.onChanged(List.unmodifiable(_lines));
  }

  Future<void> _addAt(int lineIndex, int position) async {
    final value = await _chordDialog(initialPosition: position);
    if (value == null) return;
    final next = _copyLines();
    final chords = [...next[lineIndex].chords, value]
      ..sort((a, b) => a.position.compareTo(b.position));
    next[lineIndex] = SongLine(
      content: next[lineIndex].content,
      position: next[lineIndex].position,
      chords: chords,
    );
    _commit(next);
  }

  Future<void> _editChord(int lineIndex, ChordPlacementData chord) async {
    final value = await _chordDialog(
      initialChord: chord.chord,
      initialPosition: chord.position,
      allowDelete: true,
      onDelete: () {
        final next = _copyLines();
        final chords = next[lineIndex].chords.toList()..remove(chord);
        next[lineIndex] = SongLine(
          content: next[lineIndex].content,
          position: next[lineIndex].position,
          chords: chords,
        );
        _commit(next);
      },
    );
    if (!mounted || value == null) return;
    final next = _copyLines();
    final chords = next[lineIndex].chords.toList()
      ..removeWhere((item) => item == chord);
    chords.add(value);
    chords.sort((a, b) => a.position.compareTo(b.position));
    next[lineIndex] = SongLine(
      content: next[lineIndex].content,
      position: next[lineIndex].position,
      chords: chords,
    );
    _commit(next);
  }

  Future<ChordPlacementData?> _chordDialog({
    String initialChord = '',
    int initialPosition = 0,
    bool allowDelete = false,
    VoidCallback? onDelete,
  }) async {
    const roots = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
    const qualities = ['m', '7', 'maj7', 'sus2', 'sus4', 'dim', 'aug', '/'];
    final chord = TextEditingController(text: initialChord);
    final position = TextEditingController(text: '$initialPosition');
    String? error;

    final result = await showMswBottomSheet<ChordPlacementData?>(
      context: context,
      title: allowDelete ? 'Editar acorde' : 'Agregar acorde',
      subtitle: 'Toca la nota o escribe el acorde directamente.',
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final tokens = AppTheme.tokensOf(sheetCtx);

          void setChordText(String nextText) {
            chord.text = nextText;
            chord.selection = TextSelection.collapsed(offset: nextText.length);
            setSheetState(() => error = null);
          }

          void appendToken(String token) {
            final current = chord.text.trim();
            if (current.isEmpty && !roots.contains(token)) return;
            setChordText('$current$token');
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      key: const Key('chord-input'),
                      controller: chord,
                      autofocus: true,
                      style: AppTheme.chordStyle(sheetCtx, fontSize: 18),
                      decoration: InputDecoration(
                        labelText: 'Acorde',
                        errorText: error,
                      ),
                      onChanged: (_) => setSheetState(() => error = null),
                    ),
                  ),
                  const SizedBox(width: MswSpacing.xs),
                  Expanded(
                    child: TextField(
                      key: const Key('chord-position-input'),
                      controller: position,
                      keyboardType: TextInputType.number,
                      style: AppTheme.monoStyle(sheetCtx, fontSize: 16),
                      decoration: const InputDecoration(labelText: 'Columna'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MswSpacing.sm),
              Text(
                'NOTA RAÍZ',
                style: Theme.of(sheetCtx).textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Row(
                children: [
                  for (final root in roots)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: root == 'B' ? 0 : 4),
                        child: _ChordPickButton(
                          label: root,
                          selected: chord.text.trim().startsWith(root),
                          onTap: () => setChordText(root),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: MswSpacing.sm),
              Text(
                'ALTERACIÓN',
                style: Theme.of(sheetCtx).textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: _ChordPickButton(
                      label: '#',
                      selected: chord.text.contains('#'),
                      onTap: () => appendToken('#'),
                    ),
                  ),
                  const SizedBox(width: MswSpacing.xs),
                  Expanded(
                    child: _ChordPickButton(
                      label: 'b',
                      selected: chord.text.length > 1 &&
                          chord.text.substring(1).contains('b'),
                      onTap: () => appendToken('b'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MswSpacing.sm),
              Text(
                'CUALIDAD / EXTENSIÓN',
                style: Theme.of(sheetCtx).textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final q in qualities)
                    SizedBox(
                      width: 72,
                      child: _ChordPickButton(
                        label: q,
                        selected: chord.text.endsWith(q),
                        onTap: () => appendToken(q),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: MswSpacing.md),
              if (allowDelete && onDelete != null) ...[
                MswDestructiveButton(
                  label: 'Borrar acorde',
                  onPressed: () {
                    onDelete();
                    Navigator.pop(sheetCtx);
                  },
                ),
                const SizedBox(height: MswSpacing.xs),
              ],
              MswPrimaryButton(
                key: const Key('confirm-chord'),
                label: 'Aplicar acorde',
                onPressed: () {
                  final value = chord.text.trim();
                  if (Chord.parse(value) == null) {
                    setSheetState(() => error = 'Acorde no válido');
                    return;
                  }
                  Navigator.pop(
                    sheetCtx,
                    ChordPlacementData(
                      chord: value,
                      position: int.tryParse(position.text) ?? 0,
                    ),
                  );
                },
              ),
              const SizedBox(height: MswSpacing.xs),
              MswSecondaryButton(
                label: 'Cancelar',
                onPressed: () => Navigator.pop(sheetCtx),
              ),
            ],
          );
        },
      ),
    );
    return result;
  }

  void _moveChord(int fromLine, ChordPlacementData chord, Offset globalOffset) {
    final box = context.findRenderObject() as RenderBox;
    final local = box.globalToLocal(globalOffset);
    final targetLine = (local.dy / 72).floor().clamp(0, _lines.length - 1);
    final targetColumn = (local.dx / _characterWidth).round().clamp(0, 10000);
    final next = _copyLines();
    next[fromLine] = SongLine(
      content: next[fromLine].content,
      position: next[fromLine].position,
      chords: next[fromLine].chords.where((item) => item != chord).toList(),
    );
    final target = next[targetLine];
    final chords = [
      ...target.chords,
      ChordPlacementData(chord: chord.chord, position: targetColumn),
    ]..sort((a, b) => a.position.compareTo(b.position));
    next[targetLine] = SongLine(
      content: target.content,
      position: target.position,
      chords: chords,
    );
    _commit(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader)
          Row(
            children: [
              Expanded(
                child: Text(
                  'Acordes sobre la letra',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: const Key('undo-chord-edit'),
                tooltip: 'Deshacer',
                onPressed: _undo.isEmpty ? null : _undoEdit,
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                key: const Key('redo-chord-edit'),
                tooltip: 'Rehacer',
                onPressed: _redo.isEmpty ? null : _redoEdit,
                icon: const Icon(Icons.redo),
              ),
            ],
          ),
        if (!widget.showHeader)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                key: const Key('undo-chord-edit'),
                tooltip: 'Deshacer',
                onPressed: _undo.isEmpty ? null : _undoEdit,
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                key: const Key('redo-chord-edit'),
                tooltip: 'Rehacer',
                onPressed: _redo.isEmpty ? null : _redoEdit,
                icon: const Icon(Icons.redo),
              ),
            ],
          ),
        ...List.generate(_lines.length, (index) {
          final line = _lines[index];
          return DragTarget<_DraggedChord>(
            onAcceptWithDetails: (details) =>
                _moveChord(details.data.line, details.data.chord, details.offset),
            builder: (context, candidate, rejected) => GestureDetector(
              key: Key('chord-line-$index'),
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => _addAt(
                index,
                (details.localPosition.dx / _characterWidth).round().clamp(
                  0,
                  line.content.length,
                ),
              ),
              child: SizedBox(
                height: 72,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 28,
                      child: Text(
                        line.content,
                        style: AppTheme.monoStyle(context, fontSize: 16),
                      ),
                    ),
                    for (final chord in line.chords)
                      Positioned(
                        left: chord.position * _characterWidth,
                        top: 2,
                        child: Dismissible(
                          key: ValueKey(
                            'chord-$index-${chord.chord}-${chord.position}',
                          ),
                          direction: DismissDirection.horizontal,
                          onDismissed: (_) {
                            final next = _copyLines();
                            final chords = next[index].chords.toList()
                              ..remove(chord);
                            next[index] = SongLine(
                              content: line.content,
                              position: line.position,
                              chords: chords,
                            );
                            _commit(next);
                          },
                          child: LongPressDraggable<_DraggedChord>(
                            data: _DraggedChord(index, chord),
                            feedback: Material(
                              color: Colors.transparent,
                              child: Chip(
                                label: Text(
                                  chord.chord,
                                  style: AppTheme.chordStyle(
                                    context,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                            child: ActionChip(
                              key: Key('chord-${chord.chord}-${chord.position}'),
                              backgroundColor: tokens.surface,
                              side: BorderSide(color: tokens.border),
                              label: Text(
                                chord.chord,
                                style: AppTheme.chordStyle(
                                  context,
                                  fontSize: 13,
                                ),
                              ),
                              onPressed: () => _editChord(index, chord),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _ChordPickButton extends StatelessWidget {
  const _ChordPickButton({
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
        borderRadius: BorderRadius.circular(MswRadius.sm),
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
            child: Text(
              label,
              style: AppTheme.chordStyle(context, fontSize: 14),
            ),
          ),
        ),
      ),
    );
  }
}

class _DraggedChord {
  const _DraggedChord(this.line, this.chord);

  final int line;
  final ChordPlacementData chord;
}
