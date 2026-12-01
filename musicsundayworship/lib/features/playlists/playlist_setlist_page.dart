import 'package:flutter/material.dart';

import '../../data/playlist_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../rehearsal/rehearsal_page.dart';
import '../structure/song_structure_editor_page.dart';

/// Displays all songs of a service playlist pre-transposed to their church keys.
class PlaylistSetlistPage extends StatefulWidget {
  const PlaylistSetlistPage({
    super.key,
    required this.prepared,
    this.initialIndex = 0,
  });

  final PreparedServicePlaylist prepared;
  final int initialIndex;

  @override
  State<PlaylistSetlistPage> createState() => _PlaylistSetlistPageState();
}

class _PlaylistSetlistPageState extends State<PlaylistSetlistPage> {
  late int _currentIndex;
  NoteNotation _notation = NoteNotation.american;

  @override
  void initState() {
    super.initState();
    final maxIdx = widget.prepared.entries.isEmpty
        ? 0
        : widget.prepared.entries.length - 1;
    _currentIndex = widget.initialIndex.clamp(0, maxIdx);
  }

  String _renderChord(String rawChord) {
    final parsed = Chord.parse(rawChord);
    if (parsed == null) return rawChord;
    final formatted = _notation == NoteNotation.latin
        ? parsed.toLatin()
        : parsed.toAmerican();
    return formatted.toString();
  }

  String _formatLineChords(List<ChordPlacementData> chords) {
    final buffer = StringBuffer();
    for (final placement in chords) {
      final rendered = _renderChord(placement.chord);
      if (buffer.length < placement.position) {
        buffer.write(' ' * (placement.position - buffer.length));
      }
      if (buffer.length > placement.position) {
        buffer.write(' ');
      }
      buffer.write(rendered);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.prepared.entries;
    if (entries.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.prepared.playlist.name)),
        body: const Center(
          child: Text('No hay canciones en esta playlist.'),
        ),
      );
    }

    final current = entries[_currentIndex];
    final song = current.transposedSong;
    final diff = current.semitoneDifference;
    final diffLabel = diff == null
        ? '—'
        : Transposer.formatSemitoneDifference(diff);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.prepared.playlist.name} (${_currentIndex + 1}/${entries.length})',
        ),
        actions: [
          if (song != null)
            IconButton(
              key: const Key('setlist-rehearsal-button'),
              tooltip: 'Modo Ensayo',
              icon: const Icon(Icons.play_circle_filled, color: Colors.green),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RehearsalPage(
                    song: song.copyWith(
                      originalKey: current.churchKey ?? song.originalKey,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final entry = entries[index];
                final itemDiff = entry.semitoneDifference;
                final suffix = itemDiff != null
                    ? ' (${entry.churchKey ?? '—'} · ${Transposer.formatSemitoneDifference(itemDiff, compact: true)})'
                    : (entry.churchKey != null ? ' (${entry.churchKey})' : '');
                return ChoiceChip(
                  key: Key('setlist-chip-$index'),
                  label: Text('${index + 1}. ${entry.item.song?.title ?? 'Canción'}$suffix'),
                  selected: index == _currentIndex,
                  onSelected: (_) => setState(() => _currentIndex = index),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      song?.title ?? 'Canción #${current.item.songId}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Chip(
                          key: const Key('setlist-original-key'),
                          label: Text(
                            'Original: ${current.originalKey ?? '—'}',
                          ),
                        ),
                        Chip(
                          key: const Key('setlist-church-key'),
                          backgroundColor: (diff ?? 0) != 0
                              ? Theme.of(context).colorScheme.primaryContainer
                              : null,
                          label: Text(
                            'Iglesia: ${current.churchKey ?? '—'}',
                          ),
                        ),
                        Chip(
                          key: const Key('setlist-semitone-diff'),
                          label: Text('Diferencia: $diffLabel'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<NoteNotation>(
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
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: song == null || song.sections.isEmpty
                ? const Center(
                    child: Text('Esta canción aún no tiene secciones guardadas.'),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: song.sections.length,
                    itemBuilder: (context, idx) {
                      final section = song.sections[idx];
                      final type = SectionType.fromString(section.name);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: SectionStyle.backgroundColor(
                            type,
                          ).withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: SectionStyle.borderColor(type),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              section.name,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: SectionStyle.textColor(type),
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final line in section.lines) ...[
                              if (line.chords.isNotEmpty)
                                Text(
                                  _formatLineChords(line.chords),
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              Text(
                                line.content,
                                style: const TextStyle(fontFamily: 'monospace'),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('setlist-prev-button'),
                  onPressed: _currentIndex > 0
                      ? () => setState(() => _currentIndex--)
                      : null,
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Anterior'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('setlist-next-button'),
                  onPressed: _currentIndex < entries.length - 1
                      ? () => setState(() => _currentIndex++)
                      : null,
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Siguiente'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
