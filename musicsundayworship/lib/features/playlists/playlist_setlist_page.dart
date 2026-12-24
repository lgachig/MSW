import 'package:flutter/material.dart';

import '../../data/playlist_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../rehearsal/rehearsal_page.dart';
import '../structure/song_structure_editor_page.dart';
import 'playlist_dialogs.dart';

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
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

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
    final progressNumber = (_currentIndex + 1).toString().padLeft(2, '0');
    final totalNumber = entries.length.toString().padLeft(2, '0');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Setlist compacto'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: MswSpacing.md),
            child: Center(
              child: Text(
                '${_currentIndex + 1}/${entries.length}',
                style: AppTheme.monoStyle(
                  context,
                  fontSize: 13,
                  color: tokens.subtleText,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MswSpacing.md,
              0,
              MswSpacing.md,
              MswSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${widget.prepared.playlist.name} / ${formatServiceDate(widget.prepared.playlist.serviceDate)}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: MswSpacing.xs),
                MswSurfaceCard(
                  backgroundColor: tokens.accentSoftBackground,
                  borderColor: tokens.action.withValues(alpha: 0.28),
                  padding: const EdgeInsets.symmetric(
                    horizontal: MswSpacing.md,
                    vertical: MswSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$progressNumber / $totalNumber · Sonando',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: tokens.accentSoftForeground,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        song?.title ?? 'Canción #${current.item.songId}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                MswSurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MswSpacing.md,
                    vertical: MswSpacing.sm,
                  ),
                  child: Wrap(
                    spacing: MswSpacing.md,
                    runSpacing: MswSpacing.xs,
                    children: [
                      Text(
                        'Original: ${current.originalKey ?? '—'}',
                        key: const Key('setlist-original-key'),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: tokens.chord,
                        ),
                      ),
                      Text(
                        'Iglesia: ${current.churchKey ?? '—'}',
                        key: const Key('setlist-church-key'),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: (diff ?? 0) != 0
                              ? tokens.accentSoftForeground
                              : tokens.chord,
                        ),
                      ),
                      Text(
                        'Diferencia: $diffLabel',
                        key: const Key('setlist-semitone-diff'),
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: _NotationSegment(
                        label: 'Americana',
                        selected: _notation == NoteNotation.american,
                        onTap: () =>
                            setState(() => _notation = NoteNotation.american),
                      ),
                    ),
                    const SizedBox(width: MswSpacing.xs),
                    Expanded(
                      child: _NotationSegment(
                        label: 'Latina',
                        selected: _notation == NoteNotation.latin,
                        onTap: () =>
                            setState(() => _notation = NoteNotation.latin),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: MswSpacing.xs),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: entries.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: MswSpacing.xs),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final itemDiff = entry.semitoneDifference;
                      final suffix = itemDiff != null
                          ? ' (${entry.churchKey ?? '—'} · ${Transposer.formatSemitoneDifference(itemDiff, compact: true)})'
                          : (entry.churchKey != null
                                ? ' (${entry.churchKey})'
                                : '');
                      return ChoiceChip(
                        key: Key('setlist-chip-$index'),
                        label: Text(
                          '${index + 1}. ${entry.item.song?.title ?? 'Canción'}$suffix',
                        ),
                        selected: index == _currentIndex,
                        onSelected: (_) =>
                            setState(() => _currentIndex = index),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: song == null || song.sections.isEmpty
                ? Center(
                    child: Text(
                      'Esta canción aún no tiene secciones guardadas.',
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      MswSpacing.md,
                      MswSpacing.xs,
                      MswSpacing.md,
                      MswSpacing.md,
                    ),
                    itemCount: song.sections.length,
                    itemBuilder: (context, idx) {
                      final section = song.sections[idx];
                      final type = SectionType.fromString(section.name);
                      return Container(
                        margin: const EdgeInsets.only(bottom: MswSpacing.sm),
                        padding: const EdgeInsets.all(MswSpacing.sm),
                        decoration: BoxDecoration(
                          color: tokens.surface,
                          borderRadius: BorderRadius.circular(MswRadius.md),
                          border: Border.all(
                            color: SectionStyle.borderColor(type),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              section.name.toUpperCase(),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: SectionStyle.textColor(type),
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: MswSpacing.xs),
                            for (final line in section.lines) ...[
                              if (line.chords.isNotEmpty)
                                Text(
                                  _formatLineChords(line.chords),
                                  style: AppTheme.chordStyle(
                                    context,
                                    fontSize: 14,
                                  ),
                                ),
                              Text(
                                line.content,
                                style: AppTheme.monoStyle(context, fontSize: 15),
                              ),
                              const SizedBox(height: MswSpacing.xs),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
          if (song != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MswSpacing.md,
                MswSpacing.xs,
                MswSpacing.md,
                0,
              ),
              child: MswPrimaryButton(
                key: const Key('setlist-rehearsal-button'),
                icon: Icons.play_arrow_rounded,
                label: 'Modo Ensayo',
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
          child: Row(
            children: [
              Expanded(
                child: MswSecondaryButton(
                  key: const Key('setlist-prev-button'),
                  icon: Icons.arrow_back,
                  label: 'Anterior',
                  onPressed: _currentIndex > 0
                      ? () => setState(() => _currentIndex--)
                      : null,
                ),
              ),
              const SizedBox(width: MswSpacing.sm),
              Expanded(
                child: MswSecondaryButton(
                  key: const Key('setlist-next-button'),
                  icon: Icons.arrow_forward,
                  label: 'Siguiente',
                  onPressed: _currentIndex < entries.length - 1
                      ? () => setState(() => _currentIndex++)
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotationSegment extends StatelessWidget {
  const _NotationSegment({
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
      borderRadius: BorderRadius.circular(MswRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MswRadius.md),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MswRadius.md),
            border: Border.all(
              color: selected ? tokens.action : tokens.border,
            ),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: selected ? tokens.accentSoftForeground : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
