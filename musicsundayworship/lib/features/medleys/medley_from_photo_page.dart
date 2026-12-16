import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/ai_trace_repository.dart';
import '../../data/medley_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Medley desde fotos (IA)'),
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '1. Fotos del medley (puedes agregar varias páginas)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('medley-camera-button'),
                        onPressed: _busy ? null : _pickFromCamera,
                        icon: const Icon(Icons.photo_camera, size: 18),
                        label: const Text('Tomar foto'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('medley-gallery-button'),
                        onPressed: _busy ? null : _pickFromGallery,
                        icon: const Icon(Icons.photo_library, size: 18),
                        label: const Text('Galería (varias)'),
                      ),
                    ],
                  ),
                  if (_photoPaths.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    for (var i = 0; i < _photoPaths.length; i++)
                      ListTile(
                        dense: true,
                        key: Key('medley-photo-page-$i'),
                        leading: _fileExists(_photoPaths[i])
                            ? Image.file(
                                File(_photoPaths[i]),
                                width: 36,
                                height: 36,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.image),
                              )
                            : const Icon(Icons.image),
                        title: Text('Página ${i + 1}'),
                        subtitle: Text(
                          _photoPaths[i].split('/').last,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: _busy
                              ? null
                              : () => setState(() => _photoPaths.removeAt(i)),
                        ),
                      ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const Key('run-medley-ai-button'),
                      onPressed: _busy ? null : _runAiMedleyAndAnalyze,
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(
                        _processingAi
                            ? 'Mejorando medley con IA…'
                            : 'Digitalizar / Mejorar con IA (${_photoPaths.length} ${_photoPaths.length == 1 ? 'foto' : 'fotos'})',
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      key: const Key('run-medley-ocr-button'),
                      onPressed: _busy ? null : _runMultiPhotoOcrAndAnalyze,
                      icon: const Icon(Icons.document_scanner),
                      label: Text(
                        _processingOcr
                            ? 'Digitalizando con OCR…'
                            : 'Solo OCR en dispositivo (${_photoPaths.length} ${_photoPaths.length == 1 ? 'foto' : 'fotos'})',
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('medley-ocr-text-input'),
                    controller: _ocrTextController,
                    minLines: 3,
                    maxLines: null,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Texto combinado del medley (OCR / manual)',
                      hintText:
                          '1. Canción Uno (C)\nAutor: ...\n## Coro\nC   G\nLetra...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('analyze-medley-text-button'),
                    onPressed: _busy ? null : _analyzeCombinedText,
                    icon: const Icon(Icons.tune),
                    label: const Text('Analizar texto con Agente de Medleys'),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ),
          ],
          if (_proposal != null && _reviewItems.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              key: const Key('medley-agent-proposal-card'),
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_awesome),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '2. Sugerencia del Agente (confirmación obligatoria)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(_proposal!.rationale),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('medley-photo-name-input'),
                      controller: _medleyNameController,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del medley',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < _reviewItems.length; i++)
              _buildReviewSongCard(i, _reviewItems[i]),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('discard-medley-photo-button'),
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
                    child: const Text('Descartar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: const Key('confirm-medley-photo-button'),
                    onPressed: _saving ? null : _confirmAndSave,
                    icon: const Icon(Icons.check),
                    label: Text(
                      _saving
                          ? 'Guardando…'
                          : 'Confirmar y crear medley',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReviewSongCard(int index, ReviewedMedleySong item) {
    final inLibrary = item.existsInLibrary;
    final statusTones = AppTheme.chipTones(
      Theme.of(context).brightness,
      inLibrary ? Colors.green : Colors.amber,
    );

    return Card(
      key: Key('review-song-$index'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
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
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                Chip(
                  key: Key('review-status-$index'),
                  backgroundColor: statusTones.background,
                  label: Text(
                    inLibrary ? 'En biblioteca' : 'Nueva → Biblioteca',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: statusTones.foreground,
                    ),
                  ),
                ),
              ],
            ),
            if (!inLibrary) ...[
              const SizedBox(height: 8),
              TextFormField(
                key: Key('review-title-$index'),
                initialValue: item.title,
                decoration: const InputDecoration(
                  labelText: 'Título de la canción',
                  isDense: true,
                ),
                onChanged: (v) => item.title = v,
              ),
              const SizedBox(height: 8),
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
                  const SizedBox(width: 8),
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
                const SizedBox(height: 6),
                Text(
                  'Secciones: ${item.candidate.sectionNames.join(' · ')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              ExpansionTile(
                key: Key('review-structure-tile-$index'),
                tilePadding: EdgeInsets.zero,
                title: const Text(
                  'Ver / editar estructura (letra y acordes)',
                  style: TextStyle(fontSize: 13),
                ),
                children: [
                  TextFormField(
                    key: Key('review-content-$index'),
                    initialValue: item.rawContent,
                    minLines: 3,
                    maxLines: 8,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => item.rawContent = v,
                  ),
                ],
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 4),
                child: Text(
                  'Enlazada con biblioteca (${item.matchedLibrarySong?.author ?? 'Autor guardado'}) · Original: ${item.originalKey ?? '—'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Tono en medley: '),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  key: Key('review-target-key-$index'),
                  value: playlistKeyOptions.contains(item.medleyTargetKey)
                      ? item.medleyTargetKey
                      : null,
                  hint: Text(item.medleyTargetKey ?? 'Original'),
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
                  Text('Detectado: ${item.originalKey}'),
              ],
            ),
            if (index + 1 < _reviewItems.length && item.bridgeAfter != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Puente siguiente: ${item.bridgeAfter!.label} (${item.bridgeAfter!.chords.join(' ')})',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
