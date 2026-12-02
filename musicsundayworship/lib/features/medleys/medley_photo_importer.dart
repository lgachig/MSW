import '../../data/medley_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../capture/remote_digitize_service.dart';
import '../songs/song_editor_page.dart';

/// Editable candidate representing a song detected in medley photos,
/// matched against the local song library.
class ReviewedMedleySong {
  ReviewedMedleySong({
    required this.candidate,
    this.matchedLibrarySong,
    this.includeInMedley = true,
    this.createInLibraryIfMissing = true,
    required this.title,
    this.author = '',
    this.source = 'Foto de medley',
    this.originalKey,
    this.medleyTargetKey,
    required this.rawContent,
    this.bridgeAfter,
  });

  final MedleySongCandidate candidate;
  SongDocument? matchedLibrarySong;
  bool includeInMedley;
  bool createInLibraryIfMissing;
  String title;
  String author;
  String source;
  String? originalKey;
  String? medleyTargetKey;
  String rawContent;
  MedleyBridge? bridgeAfter;

  bool get existsInLibrary => matchedLibrarySong != null;
}

class MedleyPhotoImporter {
  const MedleyPhotoImporter._();

  /// Converts an AI-digitized multi-song medley into [MedleySongCandidate] items
  /// preserving each song's structured sections and chord-over-lyric alignment.
  static List<MedleySongCandidate> candidatesFromDigitizedMedley(
    DigitizedMedley medley,
  ) {
    return [
      for (final item in medley.songs)
        MedleySongCandidate(
          title: item.title,
          author: item.author,
          source: 'Medley digitalizado con IA',
          detectedKey: item.song.key,
          rawContent: item.song.chordOverLyricText,
          sectionNames: [
            for (final sec in item.song.sections)
              if (sec.name.trim().isNotEmpty) sec.name.trim(),
          ],
        ),
    ];
  }

  /// Renders an AI-digitized medley into readable multi-song text for inspection.
  static String formatDigitizedMedleyPreview(DigitizedMedley medley) {
    final blocks = <String>[];
    for (var i = 0; i < medley.songs.length; i++) {
      final item = medley.songs[i];
      final keyPart =
          (item.song.key != null && item.song.key!.isNotEmpty)
              ? ' (${item.song.key})'
              : '';
      final lines = <String>['${i + 1}. ${item.title}$keyPart'];
      if (item.author != null && item.author!.isNotEmpty) {
        lines.add('Autor: ${item.author}');
      }
      final body = item.song.chordOverLyricText.trim();
      if (body.isNotEmpty) {
        lines.add(body);
      }
      blocks.add(lines.join('\n'));
    }
    return blocks.join('\n\n---\n\n');
  }

  static String _normalizeTitle(String raw) {
    return raw
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Matches every song candidate in [proposal] against [librarySongs].
  /// Does not write anything to storage.
  static List<ReviewedMedleySong> buildReviewItems(
    MedleyAgentProposal proposal,
    List<SongDocument> librarySongs,
  ) {
    final normalizedLibrary = [
      for (final song in librarySongs)
        (song: song, norm: _normalizeTitle(song.title)),
    ];

    final items = <ReviewedMedleySong>[];
    for (var i = 0; i < proposal.candidates.length; i++) {
      final candidate = proposal.candidates[i];
      final targetNorm = _normalizeTitle(candidate.title);
      SongDocument? matched;

      if (targetNorm.isNotEmpty) {
        for (final entry in normalizedLibrary) {
          if (entry.norm == targetNorm) {
            matched = entry.song;
            break;
          }
        }
        if (matched == null && targetNorm.length >= 4) {
          for (final entry in normalizedLibrary) {
            if (entry.norm.contains(targetNorm) ||
                targetNorm.contains(entry.norm)) {
              matched = entry.song;
              break;
            }
          }
        }
      }

      final bridge = i < proposal.bridges.length ? proposal.bridges[i] : null;
      items.add(
        ReviewedMedleySong(
          candidate: candidate,
          matchedLibrarySong: matched,
          title: matched?.title ?? candidate.title,
          author: matched?.author ?? candidate.author ?? '',
          source: matched?.source ?? candidate.source ?? 'Foto de medley',
          originalKey: matched?.originalKey ?? candidate.detectedKey,
          medleyTargetKey:
              candidate.suggestedTargetKey ??
              matched?.originalKey ??
              candidate.detectedKey,
          rawContent: candidate.rawContent,
          bridgeAfter: bridge,
        ),
      );
    }
    return items;
  }

  static String _normalizeForSongTextParser(String raw) {
    final lines = raw.replaceAll('\r\n', '\n').split('\n');
    final out = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      final header = LyricsStructureSuggester.matchHeader(trimmed);
      if (header != null && !trimmed.startsWith('## ')) {
        if (out.isNotEmpty && out.last.trim().isNotEmpty) {
          out.add('');
        }
        out.add('## ${header.rawName}');
      } else {
        out.add(line);
      }
    }
    return out.join('\n');
  }

  /// Creates any missing songs in [songRepository] (when confirmed) and saves
  /// the resulting [MedleyPlan] in [medleyRepository].
  static Future<({MedleyPlan medley, List<SongDocument> createdSongs})>
  confirmAndSave({
    required String medleyName,
    required List<ReviewedMedleySong> items,
    required SongRepository songRepository,
    required MedleyRepository medleyRepository,
    int tempo = 120,
    String timeSignature = '4/4',
  }) async {
    final included = items.where((item) => item.includeInMedley).toList();
    if (included.isEmpty) {
      throw StateError('Selecciona al menos una canción para crear el medley.');
    }

    final createdSongs = <SongDocument>[];
    final segments = <MedleySegment>[];

    for (var i = 0; i < included.length; i++) {
      final item = included[i];
      SongDocument resolvedSong;

      if (item.matchedLibrarySong != null &&
          item.matchedLibrarySong!.id != null) {
        resolvedSong = item.matchedLibrarySong!;
      } else {
        final normalizedContent = _normalizeForSongTextParser(item.rawContent);
        final parsedSections = normalizedContent.trim().isEmpty
            ? const <SongSection>[]
            : SongTextParser.parse(normalizedContent);

        final created = await songRepository.create(
          SongDocument(
            title: item.title.trim().isEmpty ? 'Canción ${i + 1}' : item.title.trim(),
            author: item.author.trim().isEmpty ? 'Desconocido' : item.author.trim(),
            source: item.source.trim().isEmpty ? 'Foto de medley' : item.source.trim(),
            originalKey: item.originalKey ?? item.medleyTargetKey ?? 'C',
            tempo: tempo,
            timeSignature: timeSignature,
            sections: parsedSections,
          ),
        );
        createdSongs.add(created);
        resolvedSong = created;
      }

      final steps = [
        for (final sec in resolvedSong.sections)
          MedleySectionStep(name: sec.name, repeatCount: 1),
      ];
      final hasNext = i + 1 < included.length;

      segments.add(
        MedleySegment(
          id: 'photo_seg_${i + 1}',
          songId: resolvedSong.id!,
          songTitle: resolvedSong.title,
          originalKey: resolvedSong.originalKey ?? item.originalKey,
          targetKey: item.medleyTargetKey ?? resolvedSong.originalKey,
          selectedSectionNames: steps.map((s) => s.name).toList(),
          sectionSteps: steps,
          bridgeAfter: hasNext ? item.bridgeAfter : null,
        ),
      );
    }

    final medley = await medleyRepository.create(
      MedleyPlan(
        name: medleyName.trim().isEmpty ? 'Medley desde foto' : medleyName.trim(),
        tempo: tempo.clamp(40, 220),
        timeSignature: timeSignature,
        segments: segments,
      ),
    );

    return (medley: medley, createdSongs: createdSongs);
  }
}
