import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../music_engine/music_key_detector.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../capture/ai_guard_service.dart';
import '../capture/device_ocr_service.dart';
import '../capture/ocr_models.dart';
import '../capture/offline_photo_queue.dart';
import '../capture/offline_queue_page.dart';
import '../capture/privacy_consent_dialog.dart';
import '../capture/privacy_settings_page.dart';
import '../capture/remote_digitize_service.dart';
import 'song_editor_page.dart';
import 'song_review_correction_page.dart';

class SongPhotoPage extends ConsumerStatefulWidget {
  const SongPhotoPage({
    super.key,
    required this.songTitle,
    this.songId,
    this.initialCroppedPath,
    this.onImageCropped,
    this.onDocumentExtracted,
  });

  final int? songId;
  final String songTitle;
  final String? initialCroppedPath;
  final ValueChanged<String>? onImageCropped;
  final ValueChanged<OcrDocument>? onDocumentExtracted;

  @override
  ConsumerState<SongPhotoPage> createState() => _SongPhotoPageState();
}

class _SongPhotoPageState extends ConsumerState<SongPhotoPage> {
  final _picker = ImagePicker();
  String? _croppedPath;
  bool _loading = false;
  bool _ocrProcessing = false;
  bool _aiProcessing = false;
  String? _error;
  OcrDocument? _ocrDocument;
  DigitizedSong? _digitizedSong;
  int? _aiTraceId;

  @override
  void initState() {
    super.initState();
    _croppedPath = widget.initialCroppedPath;
  }

  bool _fileExists(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final errorTones = AppTheme.statusTones(theme.brightness, Colors.red);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cerrar',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: const Text('Escanear canción'),
        actions: [
          IconButton(
            key: const Key('song-photo-privacy-button'),
            tooltip: 'Privacidad e IA',
            icon: const Icon(Icons.privacy_tip_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const PrivacySettingsPage(),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MswSpacing.md,
            MswSpacing.xs,
            MswSpacing.md,
            MswSpacing.lg,
          ),
          children: [
            Text(
              widget.songTitle,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Digitalizar desde foto',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.subtleText,
              ),
            ),
            const SizedBox(height: MswSpacing.sm),
            MswSurfaceCard(
              child: Text(
                'Toma una foto o elígela de la galería y recorta la sección con letra y acordes. '
                'El OCR en el dispositivo funciona sin conexión. El análisis con IA requiere internet '
                'y envía la foto recortada al servidor y al proveedor de IA configurado.',
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: MswSpacing.md),
            if (_croppedPath != null) ...[
              if (_fileExists(_croppedPath!)) ...[
                MswSurfaceCard(
                  padding: const EdgeInsets.all(MswSpacing.xs),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(MswRadius.sm),
                    child: Image.file(
                      File(_croppedPath!),
                      key: const Key('song-photo-preview'),
                      fit: BoxFit.contain,
                      height: 260,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
                const SizedBox(height: MswSpacing.sm),
              ],
              if (!_ocrProcessing && _ocrDocument == null) ...[
                MswPrimaryButton(
                  key: const Key('digitize-ocr'),
                  icon: Icons.document_scanner_outlined,
                  label: 'Digitalizar con OCR (en el dispositivo)',
                  onPressed: _loading || _aiProcessing ? null : _processOcr,
                ),
                const SizedBox(height: MswSpacing.xs),
              ],
              if (!_aiProcessing) ...[
                MswSecondaryButton(
                  key: const Key('digitize-ai'),
                  icon: Icons.auto_awesome,
                  label: 'Analizar foto con IA (requiere internet)',
                  onPressed: _loading || _ocrProcessing ? null : _digitizeWithAi,
                ),
                const SizedBox(height: MswSpacing.xs),
              ],
              if (!_aiProcessing && !_ocrProcessing)
                MswSecondaryButton(
                  key: const Key('enqueue-offline'),
                  icon: Icons.cloud_upload_outlined,
                  label: 'Guardar en cola para cuando haya internet',
                  onPressed: _loading
                      ? null
                      : () => _enqueueOffline(
                          _croppedPath!,
                          customMessage:
                              'Foto guardada en la cola sin conexión. Se procesará al reconectar.',
                        ),
                ),
              if (_ocrProcessing)
                const Padding(
                  padding: EdgeInsets.all(MswSpacing.md),
                  child: Center(
                    child: Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: MswSpacing.sm),
                        Text('Extrayendo texto y acordes sin internet...'),
                      ],
                    ),
                  ),
                ),
              if (_aiProcessing)
                const Padding(
                  padding: EdgeInsets.all(MswSpacing.md),
                  child: Center(
                    child: Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: MswSpacing.sm),
                        Text('Analizando la foto con IA...'),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: MswSpacing.md),
            ],
            if (_ocrDocument != null) ...[
              Builder(
                builder: (context) {
                  final ocrTones = AppTheme.statusTones(
                    theme.brightness,
                    Colors.green,
                  );
                  return MswSurfaceCard(
                    backgroundColor: ocrTones.background,
                    borderColor: ocrTones.border,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.check_circle, color: ocrTones.foreground),
                            const SizedBox(width: MswSpacing.xs),
                            Expanded(
                              child: Text(
                                'OCR completado (${_ocrDocument!.lines.length} líneas detectadas)',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: ocrTones.foreground,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: MswSpacing.xs),
                        Text(
                          'Líneas con acordes: ${_ocrDocument!.processedLines.where((l) => l.isChordLine).length}',
                          style: TextStyle(color: ocrTones.foreground),
                        ),
                        const SizedBox(height: MswSpacing.sm),
                        MswSurfaceCard(
                          padding: const EdgeInsets.all(MswSpacing.sm),
                          child: Text(
                            _ocrDocument!.toChordOverLyricText(),
                            style: AppTheme.monoStyle(context, fontSize: 13),
                          ),
                        ),
                        const SizedBox(height: MswSpacing.sm),
                        MswPrimaryButton(
                          key: const Key('open-in-editor'),
                          icon: Icons.edit_note,
                          label: 'Abrir en el editor de canción',
                          onPressed: _openInEditor,
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: MswSpacing.md),
            ],
            if (_digitizedSong != null) ...[
              MswSurfaceCard(
                key: const Key('ai-result'),
                backgroundColor: tokens.accentSoftBackground,
                borderColor: tokens.action.withValues(alpha: 0.28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Resultado de IA${_digitizedSong!.title == null ? '' : ': ${_digitizedSong!.title}'}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: tokens.accentSoftForeground,
                      ),
                    ),
                    if (_digitizedSong!.key != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Tono detectado: ${_digitizedSong!.key}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: MswSpacing.xs),
                    DigitizedSongChordReview(song: _digitizedSong!),
                    const SizedBox(height: MswSpacing.sm),
                    SelectableText(
                      _digitizedSong!.chordOverLyricText,
                      style: AppTheme.monoStyle(context, fontSize: 13),
                    ),
                    const SizedBox(height: MswSpacing.sm),
                    MswPrimaryButton(
                      key: const Key('open-ai-result-in-editor'),
                      icon: Icons.edit_note,
                      label: 'Revisar y editar resultado',
                      onPressed: _openAiResultInEditor,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MswSpacing.md),
            ],
            Row(
              children: [
                Expanded(
                  child: MswSecondaryButton(
                    key: const Key('take-photo'),
                    icon: Icons.camera_alt_outlined,
                    label: 'Tomar foto',
                    onPressed: _loading || _ocrProcessing || _aiProcessing
                        ? null
                        : () => _select(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: MswSpacing.xs),
                Expanded(
                  child: MswSecondaryButton(
                    key: const Key('pick-from-gallery'),
                    icon: Icons.photo_library_outlined,
                    label: 'Elegir de galería',
                    onPressed: _loading || _ocrProcessing || _aiProcessing
                        ? null
                        : () => _select(ImageSource.gallery),
                  ),
                ),
              ],
            ),
            const SizedBox(height: MswSpacing.sm),
            MswActionTileCard(
              key: const Key('view-offline-queue-button'),
              title: 'Ver cola offline',
              subtitle: 'Consulta o sincroniza fotos guardadas sin internet.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const OfflineQueuePage(),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: MswSpacing.sm),
              MswSurfaceCard(
                backgroundColor: errorTones.background,
                borderColor: errorTones.border,
                child: Text(
                  _error!,
                  style: TextStyle(color: errorTones.foreground),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _select(ImageSource source) async {
    setState(() {
      _error = null;
      _ocrDocument = null;
      _digitizedSong = null;
      _aiTraceId = null;
    });
    try {
      final selected = await _picker.pickImage(source: source);
      if (selected == null) return;

      final cropped = await ImageCropper().cropImage(
        sourcePath: selected.path,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 95,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Recortar canción',
            lockAspectRatio: false,
          ),
          IOSUiSettings(title: 'Recortar canción'),
        ],
      );
      if (cropped == null) return;

      if (!mounted) return;
      setState(() {
        _croppedPath = cropped.path;
        _loading = false;
      });

      widget.onImageCropped?.call(cropped.path);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto recortada correctamente')),
      );
    } on PlatformException catch (e) {
      if (e.code.toLowerCase().contains('denied') ||
          e.code.toLowerCase().contains('permission')) {
        _showPermissionHelp(source);
      } else {
        _setError('No se pudo abrir la cámara o fotos: ${e.message}');
      }
    } on UnimplementedError {
      _setError('La captura de fotos está disponible en iOS y Android.');
    } on Exception catch (error) {
      _setError('No se pudo obtener la foto: $error');
    }
  }

  Future<void> _processOcr() async {
    final path = _croppedPath;
    if (path == null) return;

    setState(() {
      _ocrProcessing = true;
      _error = null;
    });

    try {
      final ocrService = ref.read(deviceOcrServiceProvider);
      final document = await ocrService.processImage(path);
      if (!mounted) return;

      setState(() {
        _ocrDocument = document;
        _ocrProcessing = false;
      });

      widget.onDocumentExtracted?.call(document);
    } on Exception catch (e) {
      _setError('Error al procesar la imagen con OCR: $e');
    }
  }

  Future<void> _enqueueOffline(String path, {String? customMessage}) async {
    setState(() {
      _aiProcessing = false;
      _error = null;
    });
    try {
      final queue = ref.read(photoQueueRepositoryProvider);
      await queue.enqueue(
        filePath: path,
        songTitle:
            widget.songTitle.isEmpty || widget.songTitle == 'Nueva canción'
            ? null
            : widget.songTitle,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            customMessage ??
                'Foto guardada en la cola sin internet. Se procesará al recuperar conexión.',
          ),
          backgroundColor: Colors.amber.shade800,
        ),
      );
    } catch (e) {
      _setError('No se pudo guardar en la cola: $e');
    }
  }

  Future<void> _digitizeWithAi() async {
    final path = _croppedPath;
    if (path == null) return;

    final consentOutcome = await ensureCloudAiConsent(context, ref);
    if (!mounted) return;
    if (consentOutcome != CloudAiConsentOutcome.accepted) {
      if (consentOutcome == CloudAiConsentOutcome.deviceOnly) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Modo "Solo en el dispositivo" activado. No se envió la foto a la nube; usa OCR local.',
            ),
          ),
        );
      }
      return;
    }

    setState(() {
      _aiProcessing = true;
      _error = null;
      _digitizedSong = null;
      _aiTraceId = null;
    });
    try {
      final guard = ref.read(aiGuardServiceProvider);
      final service = ref.read(remoteDigitizeServiceProvider);
      final fileName = path.split('/').last;
      final guarded = await guard.runGuardedRemoteAi<DigitizedSong>(
        agentName: 'Agente de Digitalización (IA)',
        inputSummary:
            'Foto: ${fileName.isEmpty ? 'captura' : fileName} · Canción: ${widget.songTitle}',
        action: () async {
          final song = await service.digitize(path);
          if (song.sections.isEmpty || song.chordOverLyricText.trim().isEmpty) {
            throw const DigitizeException(
              'La IA no detectó letra o acordes en la foto.',
            );
          }
          return song;
        },
        summarizeOutput: (song) =>
            'Título: ${song.title ?? widget.songTitle} · Tono: ${song.key ?? 'auto'} · ${song.sections.length} secciones',
      );
      if (!mounted) return;
      setState(() {
        _digitizedSong = guarded.result;
        _aiTraceId = guarded.traceId;
        _aiProcessing = false;
      });
    } on AiDailyLimitException catch (error) {
      _setError(error.message);
    } on CloudAiConsentException catch (error) {
      _setError(error.message);
    } on DigitizeException catch (error) {
      if (PhotoQueueProcessor.isNetworkError(error)) {
        await _enqueueOffline(
          path,
          customMessage:
              'Sin conexión a internet. Foto agregada a la cola para digitalizar al reconectar.',
        );
      } else {
        _setError(error.message);
      }
    } on Exception catch (error) {
      if (PhotoQueueProcessor.isNetworkError(error)) {
        await _enqueueOffline(
          path,
          customMessage:
              'Sin conexión a internet. Foto agregada a la cola para digitalizar al reconectar.',
        );
      } else {
        _setError('No se pudo analizar la foto: $error');
      }
    }
  }

  Future<void> _openAiResultInEditor() async {
    final song = _digitizedSong;
    if (song == null) return;
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => SongReviewCorrectionPage(
          imagePath: _croppedPath ?? '',
          digitizedSong: song,
          songId: widget.songId,
          aiTraceId: _aiTraceId,
          initialSongTitle:
              song.title ??
              (widget.songTitle.isEmpty || widget.songTitle == 'Nueva canción'
                  ? null
                  : widget.songTitle),
        ),
      ),
    );
    if (mounted && result != null) Navigator.of(context).pop(result);
  }

  Future<void> _openInEditor() async {
    final doc = _ocrDocument;
    if (doc == null) return;

    final allChords = doc.processedLines
        .where((line) => line.isChordLine)
        .expand((line) => line.chords.map((c) => c.text));
    final detectedKey = MusicKeyDetector.detectKey(allChords);

    final formattedLyrics = doc.toChordOverLyricText();
    if (formattedLyrics.trim().isEmpty) {
      _setError('No se detectó texto para enviar al editor.');
      return;
    }

    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => SongEditorPage(
          songId: widget.songId,
          initialTitle:
              widget.songTitle.isEmpty || widget.songTitle == 'Nueva canción'
              ? null
              : widget.songTitle,
          initialKey: detectedKey,
          initialLyrics: formattedLyrics,
        ),
      ),
    );

    if (mounted && result != null) {
      Navigator.of(context).pop(result);
    }
  }

  void _showPermissionHelp(ImageSource source) {
    final permission = source == ImageSource.camera ? 'cámara' : 'fotos';
    _setError(
      'No se concedió permiso para $permission. Puedes permitirlo en Ajustes '
      'o elegir la otra opción.',
    );
  }

  void _setError(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _ocrProcessing = false;
      _aiProcessing = false;
      _error = message;
    });
  }
}

class DigitizedSongChordReview extends StatelessWidget {
  const DigitizedSongChordReview({super.key, required this.song});

  final DigitizedSong song;

  @override
  Widget build(BuildContext context) {
    if (song.chordCount == 0) {
      return const Text(
        'No se detectaron acordes para validar.',
        key: Key('chord-validity-summary'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Acordes válidos: ${song.validChordCount}/${song.chordCount} '
          '(${song.validChordPercentage.toStringAsFixed(0)}%)',
          key: const Key('chord-validity-summary'),
        ),
        const SizedBox(height: MswSpacing.xxs),
        Wrap(
          key: const Key('chord-review-list'),
          spacing: 4,
          runSpacing: 0,
          children: [
            for (final (index, chord) in song.chords.indexed)
              _buildChordReviewChip(context, chord, index),
          ],
        ),
      ],
    );
  }

  Widget _buildChordReviewChip(
    BuildContext context,
    DigitizedChord chord,
    int index,
  ) {
    final isValid = chord.isValid;
    final tones = AppTheme.chipTones(
      Theme.of(context).brightness,
      isValid ? Colors.green : Colors.red,
    );
    return Chip(
      key: Key('chord-review-$index'),
      avatar: Icon(
        isValid ? Icons.check_circle : Icons.warning_amber_rounded,
        color: tones.foreground,
        size: 18,
      ),
      backgroundColor: tones.background,
      label: Text(
        isValid ? chord.chord : '${chord.chord} · revisar',
        style: TextStyle(color: tones.foreground),
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}
