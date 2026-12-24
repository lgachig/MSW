import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import 'song_photo_page.dart';

/// Converts pasted chord-over-lyric text into the ordered song model.
class SongTextParser {
  const SongTextParser._();

  static final RegExp _genericSectionNamePattern = RegExp(
    r'^Sección\s+\d+$',
    caseSensitive: false,
  );

  static bool _isGenericSectionName(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty || _genericSectionNamePattern.hasMatch(trimmed);
  }

  static bool _looksLikeExplicitDelimiterHeader(String line) {
    final trimmed = line.trim();
    return trimmed.startsWith('#') ||
        trimmed.startsWith('[') ||
        trimmed.startsWith('(') ||
        trimmed.startsWith('{') ||
        trimmed.startsWith('//') ||
        trimmed.startsWith('--') ||
        trimmed.endsWith(':');
  }

  static List<SongSection> parse(String text) {
    final sections = <SongSection>[];
    final blocks = text.replaceAll('\r\n', '\n').split(RegExp(r'\n\s*\n'));
    for (var sectionIndex = 0; sectionIndex < blocks.length; sectionIndex++) {
      final lines = <SongLine>[];
      final pending = <ChordPlacementData>[];
      final sourceLines = blocks[sectionIndex].split('\n');
      final firstTrimmed = sourceLines.first.trim();
      final headingMatch = RegExp(r'^##\s+(.+?)\s*$').firstMatch(firstTrimmed);

      String? headerName = headingMatch?.group(1);
      var skipFirstLine = headingMatch != null;

      if (headerName == null && firstTrimmed.isNotEmpty) {
        final isChordHeader = _parseChordLine(sourceLines.first) != null;
        if (!isChordHeader &&
            (_looksLikeExplicitDelimiterHeader(firstTrimmed) ||
                sourceLines.length > 1)) {
          final detectedHeader = LyricsStructureSuggester.matchHeader(
            firstTrimmed,
          );
          if (detectedHeader != null) {
            headerName = detectedHeader.rawName;
            skipFirstLine = true;
          }
        }
      }

      final sectionName = headerName ?? 'Sección ${sections.length + 1}';
      for (final sourceLine in sourceLines.skip(skipFirstLine ? 1 : 0)) {
        final placements = _parseChordLine(sourceLine);
        if (placements != null) {
          pending
            ..clear()
            ..addAll(placements);
        } else if (sourceLine.trim().isNotEmpty || pending.isNotEmpty) {
          lines.add(
            SongLine(
              content: sourceLine,
              position: lines.length,
              chords: List.unmodifiable(pending),
            ),
          );
          pending.clear();
        }
      }
      if (pending.isNotEmpty) {
        lines.add(
          SongLine(
            content: '',
            position: lines.length,
            chords: List.unmodifiable(pending),
          ),
        );
      }
      if (lines.isNotEmpty) {
        sections.add(
          SongSection(
            name: sectionName,
            position: sections.length,
            lines: List.unmodifiable(lines),
          ),
        );
      }
    }
    return List.unmodifiable(sections);
  }

  static List<ChordPlacementData>? _parseChordLine(String sourceLine) {
    final tokenPattern = RegExp(r'[^\s|–—-]+');
    final tokens = tokenPattern
        .allMatches(sourceLine)
        .map((match) => (text: match.group(0)!, start: match.start))
        .toList();
    final chordTokens = tokens
        .map((token) => _splitPunctuation(token.text))
        .whereType<_ChordToken>()
        .toList();
    if (chordTokens.isEmpty || chordTokens.length * 2 <= tokens.length) {
      return null;
    }

    final placements = <ChordPlacementData>[];
    for (final token in tokens) {
      final parsed = _splitPunctuation(token.text);
      if (parsed == null) {
        if (_isStandalonePunctuation(token.text)) {
          placements.add(
            ChordPlacementData(chord: token.text, position: token.start),
          );
        }
        continue;
      }
      if (parsed.prefix.isNotEmpty) {
        placements.add(
          ChordPlacementData(chord: parsed.prefix, position: token.start),
        );
      }
      placements.add(
        ChordPlacementData(
          chord: parsed.chord,
          position: token.start + parsed.prefix.length,
        ),
      );
      if (parsed.suffix.isNotEmpty) {
        placements.add(
          ChordPlacementData(
            chord: parsed.suffix,
            position: token.start + parsed.prefix.length + parsed.chord.length,
          ),
        );
      }
    }
    return placements;
  }

  static _ChordToken? _splitPunctuation(String value) {
    for (var start = 0; start < value.length; start++) {
      for (var end = value.length; end > start; end--) {
        final core = value.substring(start, end);
        if (Chord.parse(core) == null) continue;
        final prefix = value.substring(0, start);
        final suffix = value.substring(end);
        if (_isStandalonePunctuation(prefix) &&
            _isStandalonePunctuation(suffix)) {
          return _ChordToken(prefix: prefix, chord: core, suffix: suffix);
        }
      }
    }
    return null;
  }

  static bool _isStandalonePunctuation(String value) =>
      value.isEmpty || RegExp(r'^[^A-Za-zÁÉÍÓÚáéíóúÑñ0-9]+$').hasMatch(value);

  static List<SongSection> parseWithAutoSections(String text) {
    final parsed = parse(text);
    if (parsed.isEmpty) return parsed;

    final allGeneric = parsed.every((sec) => _isGenericSectionName(sec.name));
    if (!allGeneric) return parsed;

    if (parsed.length == 1 && parsed.single.lines.length >= 8) {
      final proposal = LyricsStructureSuggester.suggestFromText(text);
      if (proposal.sections.length > 1) {
        return proposal.sections;
      }
      return parsed;
    }

    if (parsed.length <= 1) return parsed;

    final proposal = LyricsStructureSuggester.suggestFromSections(parsed);
    if (proposal.sections.isEmpty) return parsed;

    var verseCount = 0;
    var bridgeCount = 0;
    return List.unmodifiable([
      for (var i = 0; i < parsed.length; i++)
        () {
          final original = parsed[i];
          if (i < proposal.items.length && proposal.items.length == parsed.length) {
            final item = proposal.items[i];
            return SongSection(
              name: item.name,
              position: i,
              lines: original.lines,
            );
          }
          if (i < proposal.sections.length) {
            final suggested = proposal.sections[i];
            return SongSection(
              name: suggested.name,
              position: i,
              lines: original.lines,
            );
          }
          if (i >= parsed.length - 1 && parsed.length >= 3) {
            bridgeCount++;
            return SongSection(
              name: bridgeCount > 1 ? 'Puente $bridgeCount' : 'Puente',
              position: i,
              lines: original.lines,
            );
          }
          verseCount++;
          return SongSection(
            name: 'Verso $verseCount',
            position: i,
            lines: original.lines,
          );
        }(),
    ]);
  }

  static String format(List<SongSection> sections) => [
    for (var sectionIndex = 0; sectionIndex < sections.length; sectionIndex++)
      if (sections[sectionIndex].lines.isNotEmpty)
        [
          if (sections[sectionIndex].name != 'Sección ${sectionIndex + 1}')
            '## ${sections[sectionIndex].name}',
          ...sections[sectionIndex].lines.expand(
            (line) => [
              if (line.chords.isNotEmpty) _formatChordLine(line.chords),
              line.content,
            ],
          ),
        ].join('\n'),
  ].join('\n\n');

  static String _formatChordLine(List<ChordPlacementData> chords) {
    final buffer = StringBuffer();
    for (final chord in chords) {
      final position = chord.position.clamp(0, 100000);
      if (buffer.length < position) {
        buffer.write(' ' * (position - buffer.length));
      }
      if (buffer.length > position) {
        buffer.write(' ');
      }
      buffer.write(chord.chord);
    }
    return buffer.toString();
  }
}

class _ChordToken {
  const _ChordToken({
    required this.prefix,
    required this.chord,
    required this.suffix,
  });

  final String prefix;
  final String chord;
  final String suffix;
}

class SongEditorPage extends ConsumerStatefulWidget {
  const SongEditorPage({
    super.key,
    this.songId,
    this.initialTitle,
    this.initialKey,
    this.initialLyrics,
  });

  final int? songId;
  final String? initialTitle;
  final String? initialKey;
  final String? initialLyrics;

  @override
  ConsumerState<SongEditorPage> createState() => _SongEditorPageState();
}

class _SongEditorPageState extends ConsumerState<SongEditorPage> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _author = TextEditingController();
  final _source = TextEditingController();
  final _key = TextEditingController();
  final _tempo = TextEditingController();
  final _timeSignature = TextEditingController();
  final _lyrics = TextEditingController();
  bool _loading = false;
  bool _saving = false;
  String? _saveError;
  SongDocument? _song;

  bool get editing => widget.songId != null;

  @override
  void initState() {
    super.initState();
    if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) {
      _title.text = widget.initialTitle!;
    }
    if (widget.initialKey != null && widget.initialKey!.isNotEmpty) {
      _key.text = widget.initialKey!;
    }
    if (widget.initialLyrics != null && widget.initialLyrics!.isNotEmpty) {
      _lyrics.text = widget.initialLyrics!;
    }
    if (widget.songId != null) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final song = await ref.read(songRepositoryProvider).read(widget.songId!);
    if (!mounted) return;
    if (song != null) {
      _song = song;
      if (_title.text.trim().isEmpty) {
        _title.text = song.title;
      }
      if (_author.text.trim().isEmpty) {
        _author.text = song.author ?? '';
      }
      if (_source.text.trim().isEmpty) {
        _source.text = song.source ?? '';
      }
      if (_key.text.trim().isEmpty) {
        _key.text = song.originalKey ?? '';
      }
      if (_tempo.text.trim().isEmpty) {
        _tempo.text = song.tempo?.toString() ?? '';
      }
      if (_timeSignature.text.trim().isEmpty) {
        _timeSignature.text = song.timeSignature ?? '';
      }
      if (widget.initialLyrics == null ||
          widget.initialLyrics!.trim().isEmpty) {
        _lyrics.text = _toText(song);
      }
    }
    setState(() => _loading = false);
  }

  String _toText(SongDocument song) => SongTextParser.format(song.sections);

  String? _required(String? value, String label) =>
      value == null || value.trim().isEmpty ? 'Ingresa $label' : null;

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final song = SongDocument(
      id: _song?.id,
      title: _title.text.trim(),
      author: _optional(_author.text),
      source: _optional(_source.text),
      originalKey: _key.text.trim(),
      tempo: int.tryParse(_tempo.text.trim()),
      timeSignature: _optional(_timeSignature.text),
      sections: SongTextParser.parseWithAutoSections(_lyrics.text),
    );
    final repository = ref.read(songRepositoryProvider);
    try {
      final saved = editing
          ? await repository.update(song)
          : await repository.create(song);
      if (!mounted) return;
      setState(() => _saving = false);
      Navigator.of(context).pop(saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'No se pudo guardar la canción: $error';
      });
    }
  }

  String? _optional(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _author,
      _source,
      _key,
      _tempo,
      _timeSignature,
      _lyrics,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Editar canción')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            key: const Key('editor-photo-button'),
            tooltip: 'Cargar desde foto',
            icon: const Icon(Icons.document_scanner_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SongPhotoPage(
                  songTitle:
                      _title.text.isNotEmpty ? _title.text : 'Nueva canción',
                  songId: widget.songId,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MswSpacing.md,
            MswSpacing.xs,
            MswSpacing.md,
            MswSpacing.lg,
          ),
          children: [
            Text(
              editing ? 'Editar canción' : 'Nueva canción',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: MswSpacing.xxs),
            Text(
              editing && _title.text.trim().isNotEmpty
                  ? _title.text.trim()
                  : 'Letra, acordes y datos musicales',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: MswSpacing.md),
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'Título *',
                hintText: 'Nombre de la canción',
              ),
              validator: (value) => _required(value, 'el título'),
            ),
            const SizedBox(height: MswSpacing.sm),
            TextFormField(
              controller: _author,
              decoration: const InputDecoration(
                labelText: 'Autor',
                hintText: 'Nombre del autor',
              ),
            ),
            const SizedBox(height: MswSpacing.sm),
            TextFormField(
              controller: _source,
              decoration: const InputDecoration(
                labelText: 'Fuente',
                hintText: 'URL o referencia',
              ),
            ),
            const SizedBox(height: MswSpacing.sm),
            TextFormField(
              controller: _key,
              decoration: const InputDecoration(
                labelText: 'Tono *',
                hintText: 'Ej. G, Am, D',
              ),
              validator: (value) => _required(value, 'el tono'),
            ),
            const SizedBox(height: MswSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _tempo,
                    keyboardType: TextInputType.number,
                    style: AppTheme.monoStyle(context, fontSize: 15),
                    decoration: const InputDecoration(
                      labelText: 'Tempo',
                      hintText: '72',
                    ),
                  ),
                ),
                const SizedBox(width: MswSpacing.sm),
                Expanded(
                  child: TextFormField(
                    controller: _timeSignature,
                    style: AppTheme.monoStyle(context, fontSize: 15),
                    decoration: const InputDecoration(
                      labelText: 'Compás',
                      hintText: '4/4',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: MswSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: MswSecondaryButton(
                    label: _tempo.text.trim().isNotEmpty
                        ? 'Tap: ${_tempo.text.trim()} BPM'
                        : 'Tap Tempo',
                    onPressed: _openTapTempoSheet,
                  ),
                ),
                const SizedBox(width: MswSpacing.xs),
                Expanded(
                  child: MswSecondaryButton(
                    label: 'Sugerir tempo',
                    onPressed: _applySuggestedTempo,
                  ),
                ),
              ],
            ),
            const SizedBox(height: MswSpacing.sm),
            TextFormField(
              controller: _lyrics,
              minLines: 9,
              maxLines: 20,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 16),
              decoration: const InputDecoration(
                labelText: 'Letra y acordes (importar)',
                hintText: 'G        C\nTu amor no cambia',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: MswSpacing.xs),
            MswActionTileCard(
              key: const Key('auto-split-sections-button'),
              title: 'Sugerir estructura',
              subtitle: 'Divide la letra en Verso, Coro y Puente automáticamente.',
              onTap: _detectSectionsInLyrics,
            ),
            const SizedBox(height: MswSpacing.md),
            MswPrimaryButton(
              icon: Icons.save_outlined,
              label: _saving ? 'Guardando…' : 'Guardar canción',
              onPressed: _saving ? null : _save,
            ),
            if (_saveError != null) ...[
              const SizedBox(height: MswSpacing.sm),
              Text(
                _saveError!,
                key: const Key('song-save-error'),
                style: TextStyle(color: tokens.destructive),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openTapTempoSheet() async {
    final tracker = TapTempoTracker();
    int? measured = int.tryParse(_tempo.text.trim());
    await showMswBottomSheet<void>(
      context: context,
      title: 'Tap Tempo',
      subtitle: 'Toca varias veces siguiendo el pulso.',
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MswSurfaceCard(
              child: Center(
                child: Text(
                  '${measured ?? 72} BPM',
                  style: AppTheme.monoStyle(
                    sheetCtx,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.tokensOf(sheetCtx).chord,
                  ),
                ),
              ),
            ),
            const SizedBox(height: MswSpacing.sm),
            MswActionTileCard(
              title: 'Tocar al ritmo',
              trailing: const Icon(Icons.touch_app_outlined),
              onTap: () {
                final bpm = tracker.recordTap();
                if (bpm != null) setSheetState(() => measured = bpm);
              },
            ),
            const SizedBox(height: MswSpacing.md),
            MswPrimaryButton(
              label: 'Usar BPM',
              onPressed: () {
                if (measured != null) {
                  setState(() => _tempo.text = '$measured');
                }
                Navigator.of(sheetCtx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _detectSectionsInLyrics() {
    final raw = _lyrics.text;
    if (raw.trim().isEmpty) return;
    final detected = SongTextParser.parseWithAutoSections(raw);
    if (detected.isEmpty) return;
    final formatted = SongTextParser.format(detected);
    setState(() {
      _lyrics.text = formatted;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Secciones detectadas: ${detected.map((s) => s.name).join(' · ')}',
        ),
      ),
    );
  }

  void _applySuggestedTempo() {
    final suggestion = TempoSuggester.suggest(
      title: _title.text,
      text: _lyrics.text,
    );
    setState(() {
      if (suggestion.tempo != null) {
        _tempo.text = '${suggestion.tempo}';
      }
      if (suggestion.timeSignature != null) {
        _timeSignature.text = suggestion.timeSignature!.label;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Sugerido: ${suggestion.tempo ?? '—'} BPM · ${suggestion.timeSignature?.label ?? '4/4'}',
        ),
      ),
    );
  }
}
