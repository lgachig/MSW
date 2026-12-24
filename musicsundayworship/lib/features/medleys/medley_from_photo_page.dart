import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/ai_trace_repository.dart';
import '../../data/medley_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../capture/ai_guard_service.dart';
import '../capture/device_ocr_service.dart';
import '../capture/privacy_consent_dialog.dart';
import '../capture/privacy_settings_page.dart';
import '../capture/remote_digitize_service.dart';
import '../playlists/playlist_dialogs.dart';
import 'medley_editor_page.dart';
import 'medley_photo_importer.dart';

class MedleyFromPhotoPage extends ConsumerStatefulWidget {
  const MedleyFromPhotoPage({
    super.key,
    this.initialPhotoPaths = const [],
    this.initialOcrText = '',
  });

  final List<String> initialPhotoPaths;
  final String initialOcrText;

  @override
  ConsumerState<MedleyFromPhotoPage> createState() =>
      _MedleyFromPhotoPageState();
}

class _MedleyFromPhotoPageState extends ConsumerState<MedleyFromPhotoPage> {
  final _picker = ImagePicker();
  late final TextEditingController _medleyNameController;
  late final TextEditingController _ocrTextController;
  late List<String> _photoPaths;

  bool _processingOcr = false;
  bool _processingAi = false;
  bool _saving = false;
  String? _error;

  MedleyAgentProposal? _proposal;
  List<ReviewedMedleySong> _reviewItems = const [];
  int? _aiDigitizeTraceId;
  int? _medleyAgentTraceId;

  bool get _busy => _processingOcr || _processingAi || _saving;

  @override
  void initState() {
    super.initState();
    _medleyNameController = TextEditingController(text: 'Medley desde foto');
    _ocrTextController = TextEditingController(text: widget.initialOcrText);
    _photoPaths = List<String>.from(widget.initialPhotoPaths);
  }

  @override
  void dispose() {
    _medleyNameController.dispose();
    _ocrTextController.dispose();
    super.dispose();
  }

  bool _fileExists(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  Future<void> _pickFromCamera() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1800,
        maxHeight: 2400,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _photoPaths.add(picked.path);
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo abrir la cámara: $e');
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final picked = await _picker.pickMultiImage(
        maxWidth: 1800,
        maxHeight: 2400,
        imageQuality: 85,
      );
      if (picked.isEmpty || !mounted) return;
      setState(() {
        for (final file in picked) {
          _photoPaths.add(file.path);
        }
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'No se pudieron seleccionar fotos: $e');
    }
  }

  Future<void> _runAiMedleyAndAnalyze() async {
    if (_photoPaths.isEmpty) {
      setState(() => _error = 'Agrega al menos una foto para digitalizar.');
      return;
    }

    final consentOutcome = await ensureCloudAiConsent(context, ref);
    if (!mounted) return;
    if (consentOutcome != CloudAiConsentOutcome.accepted) {
      if (consentOutcome == CloudAiConsentOutcome.deviceOnly) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Modo "Solo en el dispositivo" activado. No se subieron las fotos; usa "Solo OCR en dispositivo".',
            ),
          ),
        );
      }
      return;
    }

    setState(() {
      _processingAi = true;
      _error = null;
      _aiDigitizeTraceId = null;
    });

    try {
      final guard = ref.read(aiGuardServiceProvider);
      final service = ref.read(medleyDigitizeServiceProvider);
      final guarded = await guard.runGuardedRemoteAi<DigitizedMedley>(
        agentName: 'Agente de Medleys (IA)',
        inputSummary:
            '${_photoPaths.length} ${_photoPaths.length == 1 ? 'foto' : 'fotos'} de medley',
        action: () => service.digitizeMedley(_photoPaths),
        summarizeOutput: (m) =>
            '${m.songs.length} canciones detectadas (${m.medleyName ?? 'sin título'})',
      );
      if (!mounted) return;
      final medley = guarded.result;
      _aiDigitizeTraceId = guarded.traceId;

      if (medley.medleyName != null &&
          medley.medleyName!.isNotEmpty &&
          _medleyNameController.text.trim() == 'Medley desde foto') {
        _medleyNameController.text = medley.medleyName!;
      }

      _ocrTextController.text = MedleyPhotoImporter.formatDigitizedMedleyPreview(
        medley,
      );

      final candidates = MedleyPhotoImporter.candidatesFromDigitizedMedley(
        medley,
      );
      await _applyCandidates(candidates);
    } on AiDailyLimitException catch (error) {
      if (!mounted) return;
      setState(() {
        _processingAi = false;
        _error = error.message;
      });
    } on CloudAiConsentException catch (error) {
      if (!mounted) return;
      setState(() {
        _processingAi = false;
        _error = error.message;
      });
    } on DigitizeException catch (error) {
      if (!mounted) return;
      setState(() {
        _processingAi = false;
        _error = error.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _processingAi = false;
        _error = 'Error al digitalizar el medley con IA: $e';
      });
    }
  }

  Future<void> _runMultiPhotoOcrAndAnalyze() async {
    if (_photoPaths.isEmpty) {
      setState(() => _error = 'Agrega al menos una foto para digitalizar.');
      return;
    }
    setState(() {
      _processingOcr = true;
      _error = null;
    });

    try {
      final ocrService = ref.read(deviceOcrServiceProvider);
      final pagesText = <String>[];
      for (final path in _photoPaths) {
        final doc = await ocrService.processImage(path);
        final pageLines = doc.lines.map((l) => l.text).join('\n').trim();
        if (pageLines.isNotEmpty) {
          pagesText.add(pageLines);
        }
      }
      if (!mounted) return;
      final combined = pagesText.join('\n');
      _ocrTextController.text = combined;
      await _analyzeCombinedText();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _processingOcr = false;
        _error = 'Error al digitalizar fotos: $e';
      });
    }
  }

  Future<void> _analyzeCombinedText() async {
    final raw = _ocrTextController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _processingOcr = false;
        _processingAi = false;
        _error = 'No hay texto OCR para analizar.';
      });
      return;
    }

    setState(() {
      _processingOcr = true;
      _error = null;
    });

    try {
      final candidates = MedleyAgent.parseCombinedText(raw);
      await _applyCandidates(candidates);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _processingOcr = false;
        _processingAi = false;
        _error = 'No se pudo analizar el medley: $e';
      });
    }
  }

  Future<void> _applyCandidates(List<MedleySongCandidate> candidates) async {
    final proposal = MedleyAgent.suggestProposal(
      candidates,
      medleyName: _medleyNameController.text.trim().isEmpty
          ? 'Medley desde foto'
          : _medleyNameController.text.trim(),
    );
    final librarySongs = await ref.read(songRepositoryProvider).readAll();
    final reviewItems = MedleyPhotoImporter.buildReviewItems(
      proposal,
      librarySongs,
    );

    if (!mounted) return;
    setState(() {
      _proposal = proposal;
      _reviewItems = reviewItems;
      _processingOcr = false;
      _processingAi = false;
      if (candidates.isEmpty) {
        _error =
            'No se detectaron canciones claras. Separa cada canción con "1.", "2." o "---".';
      }
    });

    if (candidates.isNotEmpty) {
      _medleyAgentTraceId = await ref
          .read(aiGuardServiceProvider)
          .recordLocalProposal(
            agentName: 'Agente de Medleys',
            inputSummary:
                '${candidates.length} canciones candidatas · ${proposal.suggestedName}',
            outputSummary:
                '${reviewItems.length} canciones (${reviewItems.where((i) => i.existsInLibrary).length} en biblioteca) · ${proposal.rationale}',
          );
    }
  }

  Future<void> _confirmAndSave() async {
    if (_reviewItems.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final result = await MedleyPhotoImporter.confirmAndSave(
        medleyName: _medleyNameController.text,
        items: _reviewItems,
        songRepository: ref.read(songRepositoryProvider),
        medleyRepository: ref.read(medleyRepositoryProvider),
      );

      final guard = ref.read(aiGuardServiceProvider);
      await guard.markDecision(
        _aiDigitizeTraceId,
        AiDecision.aceptada,
        outputSummary:
            'Medley guardado: ${result.medley.name} (${result.medley.segments.length} canciones)',
      );
      await guard.markDecision(
        _medleyAgentTraceId,
        AiDecision.aceptada,
        outputSummary:
            'Medley guardado: ${result.medley.name} (${result.medley.segments.length} canciones)',
      );

      if (!mounted) return;

      final newCount = result.createdSongs.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newCount > 0
                ? 'Medley creado y $newCount ${newCount == 1 ? 'canción nueva agregada' : 'canciones nuevas agregadas'} a la biblioteca'
                : 'Medley creado desde tus canciones en biblioteca',
          ),
        ),
      );

      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<MedleyPlan>(
          builder: (_) => MedleyEditorPage(initialMedley: result.medley),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final destructiveTones = AppTheme.statusTones(
      theme.brightness,
      Colors.red,
    );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cerrar',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: const Text('Importar medley'),
        actions: [
          IconButton(
            key: const Key('medley-photo-privacy-button'),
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
              'Digitaliza una hoja con varias canciones.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.subtleText,
              ),
            ),
            const SizedBox(height: MswSpacing.sm),
            MswSurfaceCard(
              padding: const EdgeInsets.all(MswSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '1. Fotos del medley (puedes agregar varias páginas)',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: MswSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: MswSecondaryButton(
                          key: const Key('medley-camera-button'),
                          icon: Icons.photo_camera_outlined,
                          label: 'Tomar foto',
                          onPressed: _busy ? null : _pickFromCamera,
                        ),
                      ),
                      const SizedBox(width: MswSpacing.xs),
                      Expanded(
                        child: MswSecondaryButton(
                          key: const Key('medley-gallery-button'),
                          icon: Icons.photo_library_outlined,
                          label: 'Galería (varias)',
                          onPressed: _busy ? null : _pickFromGallery,
                        ),
                      ),
                    ],
                  ),
                  if (_photoPaths.isNotEmpty) ...[
                    const SizedBox(height: MswSpacing.sm),
                    for (var i = 0; i < _photoPaths.length; i++) ...[
                      MswSurfaceCard(
                        key: Key('medley-photo-page-$i'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: MswSpacing.sm,
                          vertical: MswSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(MswRadius.sm),
                              child: _fileExists(_photoPaths[i])
                                  ? Image.file(
                                      File(_photoPaths[i]),
                                      width: 40,
                                      height: 40,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Icon(
                                        Icons.image_outlined,
                                        color: tokens.accentSoftForeground,
                                      ),
                                    )
                                  : Container(
                                      width: 40,
                                      height: 40,
                                      color: tokens.accentSoftBackground,
                                      child: Icon(
                                        Icons.image_outlined,
                                        color: tokens.accentSoftForeground,
                                      ),
                                    ),
                            ),
                            const SizedBox(width: MswSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Página ${i + 1}',
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  Text(
                                    _photoPaths[i].split('/').last,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: _busy
                                  ? null
                                  : () => setState(
                                      () => _photoPaths.removeAt(i),
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: MswSpacing.xs),
                    ],
                    const SizedBox(height: MswSpacing.xs),
                    MswPrimaryButton(
                      key: const Key('run-medley-ai-button'),
                      icon: Icons.auto_awesome,
                      label: _processingAi
                          ? 'Mejorando medley con IA…'
                          : 'Digitalizar / Mejorar con IA (${_photoPaths.length} ${_photoPaths.length == 1 ? 'foto' : 'fotos'})',
                      onPressed: _busy ? null : _runAiMedleyAndAnalyze,
                    ),
                    const SizedBox(height: MswSpacing.xs),
                    MswSecondaryButton(
                      key: const Key('run-medley-ocr-button'),
                      icon: Icons.document_scanner_outlined,
                      label: _processingOcr
                          ? 'Digitalizando con OCR…'
                          : 'Solo OCR en dispositivo (${_photoPaths.length} ${_photoPaths.length == 1 ? 'foto' : 'fotos'})',
                      onPressed: _busy ? null : _runMultiPhotoOcrAndAnalyze,
                    ),
                  ],
                  const SizedBox(height: MswSpacing.md),
                  TextField(
                    key: const Key('medley-ocr-text-input'),
                    controller: _ocrTextController,
                    minLines: 3,
                    maxLines: null,
                    style: AppTheme.monoStyle(context, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Texto combinado del medley (OCR / manual)',
                      hintText:
                          '1. Canción Uno (C)\nAutor: ...\n## Coro\nC   G\nLetra...',
                    ),
                  ),
                  const SizedBox(height: MswSpacing.xs),
                  MswSecondaryButton(
                    key: const Key('analyze-medley-text-button'),
                    icon: Icons.tune,
                    label: 'Analizar texto con Agente de Medleys',
                    onPressed: _busy ? null : _analyzeCombinedText,
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: MswSpacing.sm),
              MswSurfaceCard(
                backgroundColor: destructiveTones.background,
                borderColor: destructiveTones.foreground.withValues(alpha: 0.4),
                child: Text(
                  _error!,
                  style: TextStyle(color: destructiveTones.foreground),
                ),
              ),
            ],
            if (_proposal != null && _reviewItems.isNotEmpty) ...[
              const SizedBox(height: MswSpacing.md),
              MswSurfaceCard(
                key: const Key('medley-agent-proposal-card'),
                backgroundColor: tokens.accentSoftBackground,
                borderColor: tokens.action.withValues(alpha: 0.28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          size: 18,
                          color: tokens.accentSoftForeground,
                        ),
                        const SizedBox(width: MswSpacing.xs),
                        Expanded(
                          child: Text(
                            '2. Sugerencia del Agente (confirmación obligatoria)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: tokens.accentSoftForeground,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: MswSpacing.xs),
                    Text(_proposal!.rationale, style: theme.textTheme.bodySmall),
                    const SizedBox(height: MswSpacing.sm),
                    TextField(
                      key: const Key('medley-photo-name-input'),
                      controller: _medleyNameController,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del medley',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MswSpacing.sm),
              for (var i = 0; i < _reviewItems.length; i++)
                _buildReviewSongCard(i, _reviewItems[i]),
              const SizedBox(height: MswSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: MswSecondaryButton(
                      key: const Key('discard-medley-photo-button'),
                      label: 'Descartar',
                      onPressed: _saving
                          ? null
                          : () async {
                              final guard = ref.read(aiGuardServiceProvider);
                              await guard.markDecision(
                                _aiDigitizeTraceId,
                                AiDecision.descartada,
                              );
                              await guard.markDecision(
                                _medleyAgentTraceId,
                                AiDecision.descartada,
                              );
                              if (context.mounted) {
                                Navigator.of(context).pop();
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: MswSpacing.sm),
                  Expanded(
                    flex: 2,
                    child: MswPrimaryButton(
                      key: const Key('confirm-medley-photo-button'),
                      icon: Icons.check,
                      label: _saving
                          ? 'Guardando…'
                          : 'Confirmar y crear medley',
                      onPressed: _saving ? null : _confirmAndSave,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReviewSongCard(int index, ReviewedMedleySong item) {
    final inLibrary = item.existsInLibrary;
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final statusTones = AppTheme.chipTones(
      theme.brightness,
      inLibrary ? Colors.green : Colors.amber,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: MswSpacing.xs),
      child: MswSurfaceCard(
        key: Key('review-song-$index'),
        padding: const EdgeInsets.all(MswSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Checkbox(
                  key: Key('review-include-$index'),
                  value: item.includeInMedley,
                  onChanged: (v) => setState(
                    () => item.includeInMedley = v ?? true,
                  ),
                ),
                Expanded(
                  child: Text(
                    item.title,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Container(
                  key: Key('review-status-$index'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusTones.background,
                    borderRadius: BorderRadius.circular(MswRadius.sm),
                  ),
                  child: Text(
                    inLibrary ? 'En biblioteca' : 'Nueva → Biblioteca',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: statusTones.foreground,
                    ),
                  ),
                ),
              ],
            ),
            if (!inLibrary) ...[
              const SizedBox(height: MswSpacing.xs),
              TextFormField(
                key: Key('review-title-$index'),
                initialValue: item.title,
                decoration: const InputDecoration(
                  labelText: 'Título de la canción',
                  isDense: true,
                ),
                onChanged: (v) => item.title = v,
              ),
              const SizedBox(height: MswSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: Key('review-author-$index'),
                      initialValue: item.author,
                      decoration: const InputDecoration(
                        labelText: 'Autor',
                        hintText: 'Ej. Marcos Witt',
                        isDense: true,
                      ),
                      onChanged: (v) => item.author = v,
                    ),
                  ),
                  const SizedBox(width: MswSpacing.xs),
                  Expanded(
                    child: TextFormField(
                      key: Key('review-source-$index'),
                      initialValue: item.source,
                      decoration: const InputDecoration(
                        labelText: 'Fuente',
                        isDense: true,
                      ),
                      onChanged: (v) => item.source = v,
                    ),
                  ),
                ],
              ),
              if (item.candidate.sectionNames.isNotEmpty) ...[
                const SizedBox(height: MswSpacing.xs),
                Text(
                  'Secciones: ${item.candidate.sectionNames.join(' · ')}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              ExpansionTile(
                key: Key('review-structure-tile-$index'),
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Ver / editar estructura (letra y acordes)',
                  style: theme.textTheme.bodySmall,
                ),
                children: [
                  TextFormField(
                    key: Key('review-content-$index'),
                    initialValue: item.rawContent,
                    minLines: 3,
                    maxLines: 8,
                    style: AppTheme.monoStyle(context, fontSize: 12),
                    decoration: const InputDecoration(isDense: true),
                    onChanged: (v) => item.rawContent = v,
                  ),
                ],
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(
                  left: MswSpacing.sm,
                  bottom: MswSpacing.xxs,
                ),
                child: Text(
                  'Enlazada con biblioteca (${item.matchedLibrarySong?.author ?? 'Autor guardado'}) · Original: ${item.originalKey ?? '—'}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: MswSpacing.xs),
            Row(
              children: [
                Text('Tono en medley: ', style: theme.textTheme.bodySmall),
                const SizedBox(width: MswSpacing.xs),
                DropdownButton<String>(
                  key: Key('review-target-key-$index'),
                  value: playlistKeyOptions.contains(item.medleyTargetKey)
                      ? item.medleyTargetKey
                      : null,
                  hint: Text(item.medleyTargetKey ?? 'Original'),
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final k in playlistKeyOptions)
                      DropdownMenuItem(value: k, child: Text(k)),
                  ],
                  onChanged: (val) => setState(() {
                    item.medleyTargetKey = val;
                    if (index + 1 < _reviewItems.length) {
                      item.bridgeAfter = MedleyBridge.suggestTransition(
                        val,
                        _reviewItems[index + 1].medleyTargetKey,
                      );
                    }
                  }),
                ),
                const Spacer(),
                if (item.originalKey != null)
                  Text(
                    'Detectado: ${item.originalKey}',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
            if (index + 1 < _reviewItems.length && item.bridgeAfter != null)
              Padding(
                padding: const EdgeInsets.only(top: MswSpacing.xxs),
                child: Text(
                  'Puente siguiente: ${item.bridgeAfter!.label} (${item.bridgeAfter!.chords.join(' ')})',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.accentSoftForeground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
