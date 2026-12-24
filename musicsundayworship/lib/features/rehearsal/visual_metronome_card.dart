import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai_trace_repository.dart';
import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../capture/ai_guard_service.dart';

/// Tarjeta de pulso visual y metrónomo de baja latencia sin audio.
class VisualMetronomeCard extends ConsumerStatefulWidget {
  const VisualMetronomeCard({
    super.key,
    required this.song,
    this.onSaved,
    this.compact = false,
  });

  final SongDocument song;
  final void Function(int tempo, String timeSignature)? onSaved;
  final bool compact;

  @override
  ConsumerState<VisualMetronomeCard> createState() =>
      _VisualMetronomeCardState();
}

class _VisualMetronomeCardState extends ConsumerState<VisualMetronomeCard> {
  late VisualMetronome _metronome;
  late TapTempoTracker _tapTracker;
  StreamSubscription<MetronomeTick>? _tickSubscription;

  late int _bpm;
  late TimeSignature _timeSignature;
  int _activeBeat = 0;
  bool _isFirstBeat = false;
  bool _isFlashing = false;
  bool _isPlaying = false;
  Timer? _flashResetTimer;
  String? _tapFeedback;
  Timer? _tapFeedbackTimer;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _bpm = (widget.song.tempo ?? 120).clamp(
      VisualMetronome.minBpm,
      VisualMetronome.maxBpm,
    );
    _timeSignature =
        TimeSignature.tryParse(widget.song.timeSignature) ??
        TimeSignature.fourFour;

    _metronome = VisualMetronome(
      initialBpm: _bpm,
      initialTimeSignature: _timeSignature,
    );
    _tapTracker = TapTempoTracker();

    _tickSubscription = _metronome.ticks.listen(_onTick);
  }

  @override
  void didUpdateWidget(covariant VisualMetronomeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.song.id != oldWidget.song.id) {
      final newBpm = (widget.song.tempo ?? 120).clamp(
        VisualMetronome.minBpm,
        VisualMetronome.maxBpm,
      );
      final newSig =
          TimeSignature.tryParse(widget.song.timeSignature) ??
          TimeSignature.fourFour;
      setState(() {
        _bpm = newBpm;
        _timeSignature = newSig;
      });
      _metronome.setBpm(newBpm);
      _metronome.setTimeSignature(newSig);
    }
  }

  @override
  void dispose() {
    _flashResetTimer?.cancel();
    _tapFeedbackTimer?.cancel();
    _tickSubscription?.cancel();
    _metronome.dispose();
    super.dispose();
  }

  void _onTick(MetronomeTick tick) {
    if (!mounted) return;

    _flashResetTimer?.cancel();
    final flashMs = (_metronome.intervalMicroseconds ~/ 2500).clamp(70, 180);

    setState(() {
      _activeBeat = tick.beat;
      _isFirstBeat = tick.isFirstBeat;
      _isFlashing = true;
    });

    _flashResetTimer = Timer(Duration(milliseconds: flashMs), () {
      if (mounted) {
        setState(() {
          _isFlashing = false;
        });
      }
    });
  }

  void _togglePlay() {
    setState(() {
      if (_isPlaying) {
        _metronome.stop();
        _isPlaying = false;
        _activeBeat = 0;
        _isFlashing = false;
      } else {
        _metronome.start();
        _isPlaying = true;
      }
    });
  }

  void _onTapTempo() {
    final computedBpm = _tapTracker.recordTap();
    if (computedBpm != null) {
      _setBpm(computedBpm);
      setState(() {
        _tapFeedback = '$computedBpm BPM';
      });
    } else {
      setState(() {
        _tapFeedback = 'Toca...';
      });
    }

    _tapFeedbackTimer?.cancel();
    _tapFeedbackTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _tapFeedback = null);
      }
    });
  }

  void _setBpm(int value) {
    final clamped = value.clamp(VisualMetronome.minBpm, VisualMetronome.maxBpm);
    setState(() {
      _bpm = clamped;
    });
    _metronome.setBpm(clamped);
  }

  void _setTimeSignature(TimeSignature signature) {
    setState(() {
      _timeSignature = signature;
      if (_activeBeat > signature.beatsPerBar) {
        _activeBeat = signature.beatsPerBar;
      }
    });
    _metronome.setTimeSignature(signature);
  }

  Future<void> _suggestFromAi() async {
    final buffer = StringBuffer();
    for (final sec in widget.song.sections) {
      buffer.writeln(sec.name);
      for (final line in sec.lines) {
        if (line.chords.isNotEmpty) {
          buffer.writeln(line.chords.map((c) => c.chord).join(' '));
        }
        buffer.writeln(line.content);
      }
    }

    final suggestion = TempoSuggester.suggest(
      title: widget.song.title,
      text: buffer.toString(),
    );

    if (!mounted) return;

    final dialogTheme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final confidenceTones = AppTheme.chipTones(
      dialogTheme.brightness,
      suggestion.confidence >= 0.8
          ? Colors.green
          : (suggestion.confidence >= 0.5 ? Colors.amber : Colors.grey),
    );

    final accepted = await showMswBottomSheet<bool>(
      context: context,
      title: 'Sugerencia de tempo e IA',
      subtitle: 'Una referencia para empezar el ensayo.',
      builder: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MswSurfaceCard(
            child: Column(
              children: [
                Text(
                  'Tempo sugerido: ${suggestion.tempo ?? _bpm} BPM',
                  style: AppTheme.monoStyle(
                    sheetCtx,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: tokens.chord,
                  ),
                ),
                const SizedBox(height: MswSpacing.xs),
                Text(
                  'Compás sugerido: ${suggestion.timeSignature?.label ?? _timeSignature.label}',
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.sm),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: MswSpacing.xs,
            children: [
              const Text(
                'Confianza:',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  suggestion.confidenceLabel,
                  style: TextStyle(color: confidenceTones.foreground),
                ),
                backgroundColor: confidenceTones.background,
              ),
            ],
          ),
          const SizedBox(height: MswSpacing.xs),
          Text(
            'Motivo: ${suggestion.reason}',
            style: Theme.of(sheetCtx).textTheme.bodySmall,
          ),
          const SizedBox(height: MswSpacing.md),
          MswPrimaryButton(
            key: const Key('apply-suggestion-button'),
            label: 'Aplicar sugerencia',
            onPressed: () => Navigator.of(sheetCtx).pop(true),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswSecondaryButton(
            key: const Key('discard-suggestion-button'),
            label: 'Descartar',
            onPressed: () => Navigator.of(sheetCtx).pop(false),
          ),
        ],
      ),
    );

    if (!mounted) return;

    if (accepted == true) {
      if (suggestion.tempo != null) {
        _setBpm(suggestion.tempo!);
      }
      if (suggestion.timeSignature != null) {
        _setTimeSignature(suggestion.timeSignature!);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sugerencia aplicada: $_bpm BPM, ${_timeSignature.label}',
          ),
        ),
      );
    }

    await ref
        .read(aiGuardServiceProvider)
        .recordLocalProposal(
          agentName: 'Agente de Tempo',
          inputSummary:
              '${widget.song.title} (${widget.song.sections.length} secciones)',
          outputSummary:
              '${suggestion.tempo ?? _bpm} BPM · ${suggestion.timeSignature?.label ?? _timeSignature.label} (${suggestion.reason})',
          decision: accepted == true
              ? AiDecision.aceptada
              : AiDecision.descartada,
        );
  }

  Future<void> _saveToSong() async {
    final songId = widget.song.id;
    if (songId == null) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(songRepositoryProvider)
          .updateTempoAndSignature(
            songId,
            tempo: _bpm,
            timeSignature: _timeSignature.label,
          );
      widget.onSaved?.call(_bpm, _timeSignature.label);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Tempo guardado: $_bpm BPM, ${_timeSignature.label}'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error al guardar tempo: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _openTapTempoSheet() async {
    final tracker = TapTempoTracker();
    int? measuredBpm;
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
                  '${measuredBpm ?? _bpm} BPM',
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
                final computed = tracker.recordTap();
                if (computed != null) {
                  setSheetState(() => measuredBpm = computed);
                }
              },
            ),
            const SizedBox(height: MswSpacing.md),
            MswPrimaryButton(
              label: 'Usar BPM',
              onPressed: () {
                if (measuredBpm != null) {
                  _setBpm(measuredBpm!);
                }
                Navigator.of(sheetCtx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openTimeSignatureSheet() async {
    var selected = _timeSignature;
    await showMswBottomSheet<void>(
      context: context,
      title: 'Compás',
      subtitle: 'Define los pulsos por compás.',
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final tokens = AppTheme.tokensOf(sheetCtx);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: MswSpacing.xs,
                runSpacing: MswSpacing.xs,
                children: [
                  for (final sig in TimeSignature.commonSignatures)
                    SizedBox(
                      width: 96,
                      child: Material(
                        color: selected == sig
                            ? tokens.accentSoftBackground
                            : tokens.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(MswRadius.md),
                          side: BorderSide(
                            color: selected == sig
                                ? tokens.action
                                : tokens.border,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => setSheetState(() => selected = sig),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: MswSpacing.minTouchTarget,
                            ),
                            child: Center(
                              child: Text(
                                sig.label,
                                style: Theme.of(sheetCtx).textTheme.titleMedium
                                    ?.copyWith(
                                      color: selected == sig
                                          ? tokens.accentSoftForeground
                                          : Theme.of(
                                              sheetCtx,
                                            ).colorScheme.onSurface,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: MswSpacing.md),
              MswPrimaryButton(
                label: 'Aplicar compás',
                onPressed: () {
                  _setTimeSignature(selected);
                  Navigator.of(sheetCtx).pop();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openMetronomeSettingsSheet() async {
    await showMswBottomSheet<void>(
      context: context,
      title: 'Ajustes del metrónomo',
      subtitle: 'Tempo y compás de la canción.',
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final tokens = AppTheme.tokensOf(sheetCtx);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MswSurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: MswSpacing.md,
                  vertical: MswSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('BPM', style: Theme.of(sheetCtx).textTheme.bodySmall),
                    const SizedBox(height: 2),
                    Text(
                      '$_bpm',
                      style: AppTheme.monoStyle(
                        sheetCtx,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              Row(
                children: [
                  for (final delta in [-5, -1, 1, 5])
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: delta == 5 ? 0 : 6),
                        child: MswSecondaryButton(
                          label: delta > 0 ? '+$delta' : '$delta',
                          onPressed: () {
                            _setBpm(_bpm + delta);
                            setSheetState(() {});
                          },
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: MswSpacing.xs),
              MswSurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: MswSpacing.sm,
                  vertical: MswSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Slider(
                      min: VisualMetronome.minBpm.toDouble(),
                      max: VisualMetronome.maxBpm.toDouble(),
                      divisions:
                          VisualMetronome.maxBpm - VisualMetronome.minBpm,
                      value: _bpm.toDouble(),
                      label: '$_bpm BPM',
                      onChanged: (val) {
                        _setBpm(val.round());
                        setSheetState(() {});
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: MswSpacing.xs,
                      ),
                      child: Text(
                        '${VisualMetronome.minBpm}–${VisualMetronome.maxBpm} BPM',
                        style: Theme.of(sheetCtx).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MswSpacing.xs),
              MswActionTileCard(
                title: 'Compás',
                subtitle: _timeSignature.label,
                trailing: Icon(
                  Icons.chevron_right,
                  color: tokens.accentSoftForeground,
                ),
                onTap: () async {
                  await _openTimeSignatureSheet();
                  if (context.mounted) setSheetState(() {});
                },
              ),
              const SizedBox(height: MswSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: MswSecondaryButton(
                      label: 'Tap Tempo',
                      onPressed: () async {
                        await _openTapTempoSheet();
                        if (context.mounted) setSheetState(() {});
                      },
                    ),
                  ),
                  const SizedBox(width: MswSpacing.xs),
                  Expanded(
                    child: MswSecondaryButton(
                      label: 'Sugerir con IA',
                      onPressed: () async {
                        await _suggestFromAi();
                        if (context.mounted) setSheetState(() {});
                      },
                    ),
                  ),
                ],
              ),
              if (widget.song.id != null) ...[
                const SizedBox(height: MswSpacing.md),
                MswPrimaryButton(
                  label: _isSaving ? 'Guardando…' : 'Guardar tempo',
                  onPressed: _isSaving
                      ? null
                      : () async {
                          await _saveToSong();
                          if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                        },
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildCompactCard(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final beatOneColor = tokens.chord;
    final secondaryColor = tokens.action;

    return MswSurfaceCard(
      key: const Key('visual-metronome-card'),
      padding: const EdgeInsets.all(MswSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: MswSpacing.minTouchTarget,
            height: MswSpacing.minTouchTarget,
            child: Material(
              color: _isPlaying
                  ? tokens.destructive
                  : tokens.accentSoftBackground,
              borderRadius: BorderRadius.circular(MswRadius.md),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('play-metronome-button'),
                onTap: _togglePlay,
                child: Tooltip(
                  message: _isPlaying ? 'Detener pulso' : 'Iniciar pulso',
                  child: Icon(
                    _isPlaying ? Icons.stop : Icons.play_arrow_outlined,
                    color: _isPlaying
                        ? (Theme.of(context).brightness == Brightness.dark
                              ? tokens.onAction
                              : Colors.white)
                        : tokens.accentSoftForeground,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: MswSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Metrónomo visual',
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '$_bpm BPM',
                  key: const Key('bpm-value'),
                  style: AppTheme.monoStyle(
                    context,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(_timeSignature.beatsPerBar, (index) {
              final beatNumber = index + 1;
              final isCurrent =
                  _isPlaying && _isFlashing && _activeBeat == beatNumber;
              final isBeat1 = beatNumber == 1;
              final color = isBeat1 ? beatOneColor : secondaryColor;
              return Container(
                key: Key('beat-indicator-$beatNumber'),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: isBeat1 ? 8 : 7,
                height: isCurrent ? 22 : (isBeat1 ? 16 : 12),
                decoration: BoxDecoration(
                  color: isCurrent
                      ? color
                      : (isBeat1
                            ? beatOneColor.withValues(alpha: 0.75)
                            : tokens.border),
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),
          const SizedBox(width: MswSpacing.xs),
          IconButton(
            key: const Key('tap-tempo-button'),
            tooltip: _tapFeedback ?? 'Tap Tempo',
            icon: const Icon(Icons.touch_app_outlined),
            onPressed: _onTapTempo,
          ),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MswRadius.md),
              border: Border.all(color: tokens.border),
            ),
            child: IconButton(
              key: const Key('metronome-settings-button'),
              tooltip: 'Ajustes del metrónomo',
              icon: const Icon(Icons.settings_outlined),
              onPressed: _openMetronomeSettingsSheet,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return _buildCompactCard(context);
    }

    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final isBeatOneActive = _isPlaying && _isFlashing && _isFirstBeat;
    final isSecondaryActive = _isPlaying && _isFlashing && !_isFirstBeat;

    final beatOneColor = tokens.chord;
    final otherBeatColor = tokens.action;

    return MswSurfaceCard(
      key: const Key('visual-metronome-card'),
      padding: const EdgeInsets.all(MswSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.speed, color: tokens.accentSoftForeground, size: 22),
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pulso visual y compás',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      '$_bpm BPM • ${_timeSignature.label}',
                      key: const Key('metronome-status-summary'),
                      style: AppTheme.monoStyle(
                        context,
                        fontSize: 12,
                        color: tokens.subtleText,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('suggest-tempo-button'),
                tooltip: 'Detectar / sugerir con IA',
                icon: Icon(
                  Icons.auto_awesome,
                  color: tokens.accentSoftForeground,
                ),
                onPressed: _suggestFromAi,
              ),
              if (widget.song.id != null)
                IconButton(
                  key: const Key('save-tempo-button'),
                  tooltip: 'Guardar tempo en la canción',
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  onPressed: _isSaving ? null : _saveToSong,
                ),
            ],
          ),
          const SizedBox(height: MswSpacing.sm),
          Container(
            key: const Key('visual-pulse-display'),
            padding: const EdgeInsets.symmetric(
              vertical: MswSpacing.sm,
              horizontal: MswSpacing.md,
            ),
            decoration: BoxDecoration(
              color: isBeatOneActive
                  ? beatOneColor.withValues(alpha: 0.16)
                  : (isSecondaryActive
                        ? otherBeatColor.withValues(alpha: 0.12)
                        : tokens.background),
              borderRadius: BorderRadius.circular(MswRadius.md),
              border: Border.all(
                color: isBeatOneActive
                    ? beatOneColor
                    : (isSecondaryActive ? otherBeatColor : tokens.border),
                width: isBeatOneActive ? 2 : 1,
              ),
            ),
            child: Column(
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 70),
                  style: AppTheme.monoStyle(
                    context,
                    fontSize: isBeatOneActive
                        ? 42
                        : (isSecondaryActive ? 36 : 30),
                    fontWeight: FontWeight.w700,
                    color: isBeatOneActive
                        ? beatOneColor
                        : (isSecondaryActive
                              ? otherBeatColor
                              : tokens.subtleText),
                  ),
                  child: Text(
                    _isPlaying ? '$_activeBeat' : '—',
                    key: const Key('active-beat-text'),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isPlaying
                      ? (_isFirstBeat
                            ? '¡Tiempo 1 (Acento fuerte)!'
                            : 'Tiempo $_activeBeat')
                      : 'Pulso en pausa',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: isBeatOneActive
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: isBeatOneActive
                        ? beatOneColor
                        : (_isPlaying ? otherBeatColor : tokens.subtleText),
                  ),
                ),
                const SizedBox(height: MswSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_timeSignature.beatsPerBar, (index) {
                    final beatNumber = index + 1;
                    final isCurrent =
                        _isPlaying && _isFlashing && _activeBeat == beatNumber;
                    final isBeat1 = beatNumber == 1;

                    return Container(
                      key: Key('beat-indicator-$beatNumber'),
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      width: isBeat1
                          ? (isCurrent ? 28 : 22)
                          : (isCurrent ? 24 : 18),
                      height: isBeat1
                          ? (isCurrent ? 28 : 22)
                          : (isCurrent ? 24 : 18),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isCurrent
                            ? (isBeat1 ? beatOneColor : otherBeatColor)
                            : (isBeat1
                                  ? beatOneColor.withValues(alpha: 0.22)
                                  : tokens.surface),
                        border: Border.all(
                          color: isBeat1
                              ? beatOneColor
                              : (isCurrent ? otherBeatColor : tokens.border),
                          width: isBeat1 ? 2.0 : 1.2,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          '$beatNumber',
                          style: AppTheme.monoStyle(
                            context,
                            fontSize: isBeat1 ? 12 : 10,
                            fontWeight: FontWeight.w700,
                            color: isCurrent
                                ? tokens.onAction
                                : (isBeat1 ? beatOneColor : tokens.subtleText),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.sm),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  key: const Key('play-metronome-button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _isPlaying
                        ? tokens.destructive
                        : tokens.action,
                    foregroundColor: _isPlaying
                        ? (Theme.of(context).brightness == Brightness.dark
                              ? tokens.onAction
                              : Colors.white)
                        : tokens.onAction,
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                  ),
                  onPressed: _togglePlay,
                  icon: Icon(_isPlaying ? Icons.stop : Icons.play_arrow),
                  label: Text(_isPlaying ? 'Detener' : 'Iniciar pulso'),
                ),
              ),
              const SizedBox(width: MswSpacing.xs),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  key: const Key('tap-tempo-button'),
                  onPressed: _onTapTempo,
                  icon: const Icon(Icons.touch_app_outlined, size: 18),
                  label: Text(_tapFeedback ?? 'Tap Tempo'),
                ),
              ),
            ],
          ),
          const SizedBox(height: MswSpacing.sm),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 6,
            children: [
              IconButton.filledTonal(
                key: const Key('bpm-decrement-fast'),
                tooltip: 'Bajar 5 BPM',
                onPressed: _bpm > VisualMetronome.minBpm
                    ? () => _setBpm(_bpm - 5)
                    : null,
                icon: const Icon(Icons.fast_rewind, size: 18),
              ),
              IconButton.filledTonal(
                key: const Key('bpm-decrement'),
                tooltip: 'Bajar 1 BPM',
                onPressed: _bpm > VisualMetronome.minBpm
                    ? () => _setBpm(_bpm - 1)
                    : null,
                icon: const Icon(Icons.remove, size: 18),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: MswSpacing.sm),
                child: Semantics(
                  label: 'Tempo seleccionado $_bpm BPM',
                  child: Text(
                    '$_bpm BPM',
                    key: const Key('bpm-value'),
                    style: AppTheme.monoStyle(
                      context,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              IconButton.filledTonal(
                key: const Key('bpm-increment'),
                tooltip: 'Subir 1 BPM',
                onPressed: _bpm < VisualMetronome.maxBpm
                    ? () => _setBpm(_bpm + 1)
                    : null,
                icon: const Icon(Icons.add, size: 18),
              ),
              IconButton.filledTonal(
                key: const Key('bpm-increment-fast'),
                tooltip: 'Subir 5 BPM',
                onPressed: _bpm < VisualMetronome.maxBpm
                    ? () => _setBpm(_bpm + 5)
                    : null,
                icon: const Icon(Icons.fast_forward, size: 18),
              ),
            ],
          ),
          Slider(
            key: const Key('bpm-slider'),
            min: VisualMetronome.minBpm.toDouble(),
            max: VisualMetronome.maxBpm.toDouble(),
            divisions: VisualMetronome.maxBpm - VisualMetronome.minBpm,
            value: _bpm.toDouble(),
            label: '$_bpm BPM',
            onChanged: (val) => _setBpm(val.round()),
          ),
          const SizedBox(height: MswSpacing.xs),
          Text('Compás:', style: theme.textTheme.titleSmall),
          const SizedBox(height: MswSpacing.xs),
          SegmentedButton<TimeSignature>(
            key: const Key('time-signature-selector'),
            segments: [
              for (final sig in TimeSignature.commonSignatures)
                ButtonSegment<TimeSignature>(value: sig, label: Text(sig.label)),
            ],
            selected: {_timeSignature},
            onSelectionChanged: (selected) {
              if (selected.isNotEmpty) {
                _setTimeSignature(selected.first);
              }
            },
          ),
        ],
      ),
    );
  }
}
