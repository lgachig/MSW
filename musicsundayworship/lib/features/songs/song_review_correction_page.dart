import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai_trace_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_key_detector.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../capture/ai_guard_service.dart';
import '../capture/offline_photo_queue.dart';
import '../capture/remote_digitize_service.dart';
import 'song_editor_page.dart';
import 'song_photo_page.dart';

enum ReviewViewMode { split, photoOnly, textOnly }

class SongReviewCorrectionPage extends ConsumerStatefulWidget {
  const SongReviewCorrectionPage({
    super.key,
    required this.imagePath,
    required this.digitizedSong,
    this.songId,
    this.initialSongTitle,
    this.initialAuthor,
    this.initialSource,
    this.queueItemId,
    this.aiTraceId,
    this.onSongSaved,
  });

  final String imagePath;
  final DigitizedSong digitizedSong;
  final int? songId;
  final String? initialSongTitle;
  final String? initialAuthor;
  final String? initialSource;
  final int? queueItemId;
  final int? aiTraceId;
  final ValueChanged<SongDocument>? onSongSaved;

  @override
  ConsumerState<SongReviewCorrectionPage> createState() =>
      _SongReviewCorrectionPageState();
}

class _SongReviewCorrectionPageState
    extends ConsumerState<SongReviewCorrectionPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late final TextEditingController _sourceController;
  late final TextEditingController _keyController;
  late final TextEditingController _lyricsController;

  late final String _initialTitle;
  late final String _initialKey;
  late final String _initialLyrics;

  ReviewViewMode _viewMode = ReviewViewMode.split;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final song = widget.digitizedSong;

    final title = (song.title?.isNotEmpty ?? false)
        ? song.title!
        : (widget.initialSongTitle?.isNotEmpty ?? false)
            ? widget.initialSongTitle!
            : 'Canción sin título';

    final initialChords = song.chords.map((c) => c.chord).toList();
    final detectedKey = MusicKeyDetector.detectKey(initialChords);
    final key = (song.key?.trim().isNotEmpty ?? false)
        ? song.key!.trim()
        : (detectedKey ?? 'G');

    _initialTitle = title;
    _initialKey = key;
    _initialLyrics = song.chordOverLyricText;

    _titleController = TextEditingController(text: title);
    _authorController = TextEditingController(text: widget.initialAuthor ?? '');
    _sourceController = TextEditingController(
      text: widget.initialSource ?? 'Foto digitalizada',
    );
    _keyController = TextEditingController(text: key);
    _lyricsController = TextEditingController(text: song.chordOverLyricText);

    _keyController.addListener(_onKeyOrLyricsChanged);
    _lyricsController.addListener(_onKeyOrLyricsChanged);
  }

  void _onKeyOrLyricsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _keyController.removeListener(_onKeyOrLyricsChanged);
    _lyricsController.removeListener(_onKeyOrLyricsChanged);
    _titleController.dispose();
    _authorController.dispose();
    _sourceController.dispose();
    _keyController.dispose();
    _lyricsController.dispose();
    super.dispose();
  }

  bool _isLocalFile(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  Future<void> _confirmAndSave() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final confirmed = await showMswBottomSheet<bool>(
      context: context,
      title: '¿Confirmar y guardar canción?',
      subtitle:
          '¿Deseas guardar "${_titleController.text.trim()}" en tu biblioteca con las correcciones realizadas?',
      builder: (sheetCtx) => Column(
        key: const Key('confirm-save-dialog'),
        mainAxisSize: MainAxisSize.min,
        children: [
          MswSecondaryButton(
            key: const Key('cancel-confirm-save'),
            label: 'Cancelar',
            onPressed: () => Navigator.of(sheetCtx).pop(false),
          ),
          const SizedBox(height: MswSpacing.sm),
          MswPrimaryButton(
            key: const Key('confirm-save-button'),
            label: 'Guardar',
            onPressed: () => Navigator.of(sheetCtx).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      final repository = ref.read(songRepositoryProvider);
      final sections = SongTextParser.parseWithAutoSections(
        _lyricsController.text,
      );

      final document = SongDocument(
        id: widget.songId,
        title: _titleController.text.trim(),
        author: _authorController.text.trim().isEmpty
            ? null
            : _authorController.text.trim(),
        source: _sourceController.text.trim().isEmpty
            ? null
            : _sourceController.text.trim(),
        originalKey: _keyController.text.trim().isEmpty
            ? null
            : _keyController.text.trim(),
        sections: sections,
      );

      final saved = widget.songId != null
          ? await repository.update(document)
          : await repository.create(document);

      if (widget.queueItemId != null) {
        await ref
            .read(photoQueueRepositoryProvider)
            .delete(widget.queueItemId!);
      }

      final wasEdited =
          _titleController.text.trim() != _initialTitle ||
          _keyController.text.trim() != _initialKey ||
          _lyricsController.text != _initialLyrics;
      await ref.read(aiGuardServiceProvider).markDecision(
            widget.aiTraceId,
            wasEdited ? AiDecision.editada : AiDecision.aceptada,
            outputSummary:
                'Guardada: ${saved.title} (${saved.originalKey ?? 'sin tono'})',
          );

      widget.onSongSaved?.call(saved);

      if (!mounted) return;
      setState(() => _saving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Canción "${saved.title}" guardada exitosamente'),
          backgroundColor: Colors.green.shade800,
        ),
      );

      Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'Error al guardar canción: $e';
      });
    }
  }

  Future<void> _confirmDiscard() async {
    final confirmed = await showMswBottomSheet<bool>(
      context: context,
      title: '¿Descartar correcciones?',
      subtitle:
          'Se descartarán los cambios y no se guardará nada en la biblioteca.',
      builder: (sheetCtx) => Column(
        key: const Key('confirm-discard-dialog'),
        mainAxisSize: MainAxisSize.min,
        children: [
          MswSecondaryButton(
            key: const Key('cancel-discard-button'),
            label: 'Seguir editando',
            onPressed: () => Navigator.of(sheetCtx).pop(false),
          ),
          const SizedBox(height: MswSpacing.sm),
          MswDestructiveButton(
            key: const Key('confirm-discard-button'),
            label: 'Descartar',
            onPressed: () => Navigator.of(sheetCtx).pop(true),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await ref.read(aiGuardServiceProvider).markDecision(
            widget.aiTraceId,
            AiDecision.descartada,
          );
      if (mounted) {
        Navigator.of(context).pop(null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaWidth = MediaQuery.of(context).size.width;
    final isWide = mediaWidth >= 720;
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Revisión y corrección')),
      body: SafeArea(
        child: isWide
            ? Row(
                children: [
                  Expanded(flex: 5, child: _buildPhotoPanel()),
                  VerticalDivider(width: 1, color: tokens.border),
                  Expanded(flex: 6, child: _buildEditorPanel()),
                ],
              )
            : _buildMobileLayout(),
      ),
      bottomNavigationBar: _buildBottomActions(),
    );
  }

  Widget _buildMobileLayout() {
    final tokens = AppTheme.tokensOf(context);
    Widget content;
    switch (_viewMode) {
      case ReviewViewMode.photoOnly:
        content = Expanded(child: _buildPhotoPanel());
      case ReviewViewMode.textOnly:
        content = Expanded(child: _buildEditorPanel());
      case ReviewViewMode.split:
        content = Expanded(
          child: Column(
            children: [
              Expanded(flex: 4, child: _buildPhotoPanel()),
              Divider(height: 1, color: tokens.border),
              Expanded(flex: 6, child: _buildEditorPanel()),
            ],
          ),
        );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.md,
            vertical: MswSpacing.xs,
          ),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<ReviewViewMode>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
              ),
              segments: const [
                ButtonSegment(
                  value: ReviewViewMode.split,
                  icon: Icon(Icons.vertical_split, size: 16),
                  label: Text('Lado a lado'),
                ),
                ButtonSegment(
                  value: ReviewViewMode.photoOnly,
                  icon: Icon(Icons.image, size: 16),
                  label: Text('Foto'),
                ),
                ButtonSegment(
                  value: ReviewViewMode.textOnly,
                  icon: Icon(Icons.edit_note, size: 16),
                  label: Text('Texto'),
                ),
              ],
              selected: {_viewMode},
              onSelectionChanged: (set) {
                setState(() => _viewMode = set.first);
              },
            ),
          ),
        ),
        Divider(height: 1, color: tokens.border),
        content,
      ],
    );
  }

  Widget _buildPhotoPanel() {
    final exists = _isLocalFile(widget.imagePath);
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Container(
      color: tokens.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: MswSpacing.sm,
              vertical: MswSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: tokens.surface,
              border: Border(bottom: BorderSide(color: tokens.border)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.image_outlined,
                  size: 18,
                  color: tokens.accentSoftForeground,
                ),
                const SizedBox(width: MswSpacing.xs),
                Expanded(
                  child: Text(
                    'Foto original (usa zoom para comparar)',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const MswMetaBadge(label: 'Foto fuente', monospace: false),
              ],
            ),
          ),
          Expanded(
            child: exists
                ? InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4.0,
                    child: Center(
                      child: Image.file(
                        File(widget.imagePath),
                        key: const Key('review-original-photo'),
                        fit: BoxFit.contain,
                      ),
                    ),
                  )
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.photo,
                          size: 56,
                          color: tokens.subtleText,
                        ),
                        const SizedBox(height: MswSpacing.xs),
                        Text(
                          'Vista previa de foto: ${widget.imagePath}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  List<String> _extractCurrentChords() {
    final parsed = SongTextParser.parse(_lyricsController.text);
    final chords = <String>[];
    for (final s in parsed) {
      for (final l in s.lines) {
        for (final c in l.chords) {
          chords.add(c.chord);
        }
      }
    }
    if (chords.isEmpty) {
      return widget.digitizedSong.chords.map((c) => c.chord).toList();
    }
    return chords;
  }

  Widget _buildTonalitySection() {
    final chords = _extractCurrentChords();
    final verification = MusicKeyDetector.verifyKey(
      _keyController.text.trim(),
      chords,
    );

    final isMatching = verification.matchesCurrentKey;
    const primaryKeys = [
      'C',
      'D',
      'E',
      'F',
      'G',
      'A',
      'B',
      'Am',
      'Em',
      'Bm',
      'Dm',
      'F#m',
    ];

    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final keyChipTones = AppTheme.chipTones(
      brightness,
      isMatching ? Colors.green : Colors.blue,
    );
    final tonalityBannerTones = AppTheme.statusTones(
      brightness,
      isMatching ? Colors.green : Colors.amber,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: MswSpacing.xs,
          runSpacing: MswSpacing.xxs,
          children: [
            Text('Tono *', style: theme.textTheme.titleSmall),
            Chip(
              key: const Key('ai-badge-key'),
              avatar: Icon(
                isMatching ? Icons.check_circle : Icons.auto_awesome,
                size: 14,
                color: keyChipTones.foreground,
              ),
              label: Text(
                isMatching ? 'Armonía verificada' : 'IA / Armonía',
                style: TextStyle(color: keyChipTones.foreground, fontSize: 12),
              ),
              visualDensity: VisualDensity.compact,
              backgroundColor: keyChipTones.background,
            ),
          ],
        ),
        const SizedBox(height: MswSpacing.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: TextFormField(
                key: const Key('review-key-field'),
                controller: _keyController,
                decoration: const InputDecoration(
                  hintText: 'Ej. G, Am, C#',
                  prefixIcon: Icon(Icons.music_note, size: 20),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Ingresa el tono' : null,
              ),
            ),
            if (!isMatching) ...[
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                flex: 4,
                child: MswSecondaryButton(
                  key: const Key('apply-detected-key-button'),
                  icon: Icons.auto_fix_high,
                  label: 'Usar ${verification.detectedKey}',
                  onPressed: () {
                    _keyController.text = verification.detectedKey;
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: MswSpacing.xs),
        MswSurfaceCard(
          key: Key(
            isMatching ? 'tonality-verified-badge' : 'tonality-warning-badge',
          ),
          backgroundColor: tonalityBannerTones.background,
          borderColor: tonalityBannerTones.border,
          padding: const EdgeInsets.all(MswSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isMatching ? Icons.check_circle : Icons.warning_amber_rounded,
                color: tonalityBannerTones.foreground,
                size: 20,
              ),
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isMatching
                          ? 'Tonalidad armónica: ${_keyController.text.trim()}'
                          : 'Tonalidad sugerida: ${verification.detectedKey}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: tonalityBannerTones.foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      verification.explanation,
                      style: TextStyle(
                        fontSize: 12,
                        color: tonalityBannerTones.foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: MswSpacing.sm),
        Text('Tonos rápidos', style: theme.textTheme.bodySmall),
        const SizedBox(height: MswSpacing.xxs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final k in primaryKeys)
                Padding(
                  padding: const EdgeInsets.only(right: MswSpacing.xxs),
                  child: ChoiceChip(
                    key: Key('quick-key-chip-$k'),
                    label: Text(k),
                    selected:
                        _keyController.text.trim().toUpperCase() ==
                        k.toUpperCase(),
                    onSelected: (selected) {
                      if (selected) {
                        _keyController.text = k;
                      }
                    },
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEditorPanel() {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final brightness = theme.brightness;
    final badgeTones = AppTheme.chipTones(brightness, Colors.blue);

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(MswSpacing.md),
        children: [
          MswSurfaceCard(
            key: const Key('ai-suggestion-banner'),
            backgroundColor: tokens.accentSoftBackground,
            borderColor: tokens.action.withValues(alpha: 0.28),
            padding: const EdgeInsets.all(MswSpacing.sm),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: tokens.accentSoftForeground),
                const SizedBox(width: MswSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Resultado sugerido por IA',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: tokens.accentSoftForeground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Compara contra la foto, corrige cualquier letra o acorde y confirma para guardar.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.md),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: MswSpacing.xs,
            runSpacing: MswSpacing.xxs,
            children: [
              Text('Título *', style: theme.textTheme.titleSmall),
              Chip(
                key: const Key('ai-badge-title'),
                avatar: Icon(
                  Icons.auto_awesome,
                  size: 14,
                  color: badgeTones.foreground,
                ),
                label: Text(
                  'Sugerido por IA',
                  style: TextStyle(color: badgeTones.foreground),
                ),
                visualDensity: VisualDensity.compact,
                backgroundColor: badgeTones.background,
              ),
            ],
          ),
          const SizedBox(height: MswSpacing.xxs),
          TextFormField(
            key: const Key('review-title-field'),
            controller: _titleController,
            decoration: const InputDecoration(
              hintText: 'Ingresa el título de la canción',
            ),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Ingresa el título' : null,
          ),
          const SizedBox(height: MswSpacing.md),
          _buildTonalitySection(),
          const SizedBox(height: MswSpacing.md),
          Text('Autor', style: theme.textTheme.titleSmall),
          const SizedBox(height: MswSpacing.xxs),
          TextFormField(
            key: const Key('review-author-field'),
            controller: _authorController,
            decoration: const InputDecoration(hintText: 'Ej. Marcos Witt'),
          ),
          const SizedBox(height: MswSpacing.md),
          Text('Fuente', style: theme.textTheme.titleSmall),
          const SizedBox(height: MswSpacing.xxs),
          TextFormField(
            key: const Key('review-source-field'),
            controller: _sourceController,
            decoration: const InputDecoration(
              hintText: 'Ej. Himnario, Álbum',
            ),
          ),
          const SizedBox(height: MswSpacing.md),
          MswSurfaceCard(
            padding: const EdgeInsets.all(MswSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.music_note,
                      size: 18,
                      color: tokens.accentSoftForeground,
                    ),
                    const SizedBox(width: MswSpacing.xs),
                    Expanded(
                      child: Text(
                        'Acordes sugeridos por IA',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    Chip(
                      key: const Key('ai-chords-badge'),
                      label: Text(
                        '${widget.digitizedSong.chordCount} acordes',
                        style: TextStyle(color: badgeTones.foreground),
                      ),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: badgeTones.background,
                    ),
                  ],
                ),
                const SizedBox(height: MswSpacing.xs),
                DigitizedSongChordReview(song: widget.digitizedSong),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Letra y acordes (editable)',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Chip(
                key: const Key('ai-badge-lyrics'),
                avatar: Icon(
                  Icons.auto_awesome,
                  size: 14,
                  color: badgeTones.foreground,
                ),
                label: Text(
                  'Texto IA',
                  style: TextStyle(color: badgeTones.foreground),
                ),
                visualDensity: VisualDensity.compact,
                backgroundColor: badgeTones.background,
              ),
            ],
          ),
          const SizedBox(height: MswSpacing.xxs),
          TextFormField(
            key: const Key('review-lyrics-field'),
            controller: _lyricsController,
            minLines: 12,
            maxLines: 24,
            style: AppTheme.monoStyle(context, fontSize: 14),
            decoration: const InputDecoration(alignLabelWithHint: true),
          ),
          if (_saveError != null) ...[
            const SizedBox(height: MswSpacing.sm),
            Text(_saveError!, style: TextStyle(color: tokens.destructive)),
          ],
          const SizedBox(height: MswSpacing.lg),
        ],
      ),
    );
  }

  Widget _buildBottomActions() {
    final tokens = AppTheme.tokensOf(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        MswSpacing.md,
        MswSpacing.xs,
        MswSpacing.md,
        MswSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.background,
        border: Border(top: BorderSide(color: tokens.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: MswDestructiveButton(
                key: const Key('discard-button'),
                label: 'Descartar',
                onPressed: _saving ? null : _confirmDiscard,
              ),
            ),
            const SizedBox(width: MswSpacing.xs),
            Expanded(
              flex: 2,
              child: MswPrimaryButton(
                key: const Key('save-button'),
                icon: Icons.check,
                label: _saving ? 'Guardando...' : 'Aceptar y Guardar',
                onPressed: _saving ? null : _confirmAndSave,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
