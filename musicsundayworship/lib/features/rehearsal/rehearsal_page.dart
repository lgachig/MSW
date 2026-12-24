import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/song_repository.dart';
import '../../music_engine/music_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import '../structure/song_structure_editor_page.dart';

/// Servicio de canal nativo para mantener la pantalla encendida durante el ensayo.
class KeepAwakeService {
  static const _channel = MethodChannel('com.musicsundayworship/keep_awake');

  static Future<bool> setKeepAwake(bool enable) async {
    try {
      final res = await _channel.invokeMethod<bool>(
        enable ? 'enable' : 'disable',
      );
      return res ?? enable;
    } catch (_) {
      return enable;
    }
  }
}

/// Página de Modo Ensayo con desplazamiento vertical continuo, controles de escenario y pulso visual.
class RehearsalPage extends StatefulWidget {
  const RehearsalPage({
    super.key,
    required this.song,
    this.structure,
    this.controller,
    this.plan,
  });

  final SongDocument song;
  final SongStructure? structure;
  final RehearsalFlowController? controller;
  final RehearsalSongPlan? plan;

  @override
  State<RehearsalPage> createState() => _RehearsalPageState();
}

class _RehearsalPageState extends State<RehearsalPage> {
  late final RehearsalFlowController _controller;
  late final bool _ownsController;
  StreamSubscription<RehearsalState>? _stateSubscription;
  late RehearsalState _state;

  final ScrollController _scrollController = ScrollController();
  final List<GlobalKey> _sectionKeys = [];

  bool _keepAwake = true;
  int _lastScrolledSection = -1;
  int _semitones = 0;
  double _fontScale = 1.0;
  double _scrollSpeedMultiplier = 1.0;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      final plan =
          widget.plan ??
          RehearsalSongPlan.fromSong(
            song: widget.song,
            structure: widget.structure,
          );
      _controller = RehearsalFlowController(plan: plan);
      _ownsController = true;
    }

    _state = _controller.currentState;

    for (int i = 0; i < _controller.plan.sections.length; i++) {
      _sectionKeys.add(GlobalKey());
    }

    KeepAwakeService.setKeepAwake(true);

    _stateSubscription = _controller.stateStream.listen((state) {
      if (!mounted) return;
      setState(() => _state = state);

      if (state.sectionIndex != _lastScrolledSection) {
        _lastScrolledSection = state.sectionIndex;
        _scrollToSection(state.sectionIndex);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToSection(0);
    });
  }

  @override
  void dispose() {
    KeepAwakeService.setKeepAwake(false);
    _stateSubscription?.cancel();
    _scrollController.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _scrollToSection(int index) {
    if (index < 0 || index >= _sectionKeys.length) return;
    final keyContext = _sectionKeys[index].currentContext;
    if (keyContext != null) {
      final ms = (650 / _scrollSpeedMultiplier).round().clamp(250, 1200);
      Scrollable.ensureVisible(
        keyContext,
        duration: Duration(milliseconds: ms),
        curve: Curves.easeInOutCubic,
        alignment: 0.12,
      );
    }
  }

  void _togglePlayPause() {
    _controller.togglePlayPause();
  }

  Future<void> _toggleKeepAwake() async {
    final nextVal = !_keepAwake;
    await KeepAwakeService.setKeepAwake(nextVal);
    if (!mounted) return;
    setState(() => _keepAwake = nextVal);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          _keepAwake
              ? 'Pantalla siempre encendida: Activado'
              : 'Pantalla siempre encendida: Desactivado',
        ),
      ),
    );
  }

  String _renderChord(String rawChord) {
    if (_semitones == 0) return rawChord;
    final parsed = Chord.parse(rawChord);
    if (parsed == null) return rawChord;
    return Transposer.transpose(parsed, _semitones).toString();
  }

  String get _effectiveKeyLabel {
    final original = widget.song.originalKey;
    if (original == null || original.trim().isEmpty) return '—';
    return _renderChord(original.trim());
  }

  Future<void> _openJumpToSectionSheet() async {
    final sections = _controller.plan.sections;
    if (sections.isEmpty) return;

    await showMswBottomSheet<void>(
      context: context,
      title: 'Saltar a sección',
      subtitle: widget.song.title,
      builder: (sheetCtx) {
        final tokens = AppTheme.tokensOf(sheetCtx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < sections.length; index++) ...[
              if (index > 0) const SizedBox(height: MswSpacing.xs),
              MswActionTileCard(
                key: Key('jump-sheet-section-$index'),
                title: sections[index].displayTitle,
                subtitle: '${sections[index].bars} compases',
                trailing: index == _state.sectionIndex
                    ? Icon(Icons.check, color: tokens.accentSoftForeground)
                    : Icon(Icons.chevron_right, color: tokens.subtleText),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _controller.jumpToSection(index);
                  _scrollToSection(index);
                },
              ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _openRehearsalControlsSheet() async {
    await showMswBottomSheet<void>(
      context: context,
      title: 'Controles de ensayo',
      subtitle: 'Personaliza la lectura sin salir del ensayo.',
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final tokens = AppTheme.tokensOf(sheetCtx);
          final scrollSpeedLabel =
              '${_scrollSpeedMultiplier.toStringAsFixed(1).replaceAll('.', ',')}×';
          final fontPercent = '${(_fontScale * 100).round()}%';

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StepperControlCard(
                label: 'Ajustar BPM',
                valueText: '${_state.bpm} BPM',
                decrementKey: const Key('sheet-bpm-dec'),
                incrementKey: const Key('sheet-bpm-inc'),
                onDecrement: () {
                  _controller.setBpm(_state.bpm - 1);
                  setSheetState(() {});
                },
                onIncrement: () {
                  _controller.setBpm(_state.bpm + 1);
                  setSheetState(() {});
                },
              ),
              const SizedBox(height: MswSpacing.xs),
              _StepperControlCard(
                label: 'Velocidad auto-scroll',
                valueText: scrollSpeedLabel,
                decrementKey: const Key('sheet-scroll-dec'),
                incrementKey: const Key('sheet-scroll-inc'),
                onDecrement: () {
                  setState(() {
                    _scrollSpeedMultiplier = (_scrollSpeedMultiplier - 0.1)
                        .clamp(0.6, 1.5);
                  });
                  setSheetState(() {});
                },
                onIncrement: () {
                  setState(() {
                    _scrollSpeedMultiplier = (_scrollSpeedMultiplier + 0.1)
                        .clamp(0.6, 1.5);
                  });
                  setSheetState(() {});
                },
              ),
              const SizedBox(height: MswSpacing.xs),
              _StepperControlCard(
                label: 'Transposición rápida',
                valueText: _effectiveKeyLabel,
                valueColor: tokens.chord,
                decrementKey: const Key('sheet-transpose-dec'),
                incrementKey: const Key('sheet-transpose-inc'),
                onDecrement: () {
                  setState(() => _semitones = (_semitones - 1) % 12);
                  setSheetState(() {});
                },
                onIncrement: () {
                  setState(() => _semitones = (_semitones + 1) % 12);
                  setSheetState(() {});
                },
              ),
              const SizedBox(height: MswSpacing.xs),
              _StepperControlCard(
                label: 'Tamaño de letra',
                valueText: fontPercent,
                decrementKey: const Key('sheet-font-dec'),
                incrementKey: const Key('sheet-font-inc'),
                onDecrement: () {
                  setState(() {
                    _fontScale = (_fontScale - 0.08).clamp(0.84, 1.40);
                  });
                  setSheetState(() {});
                },
                onIncrement: () {
                  setState(() {
                    _fontScale = (_fontScale + 0.08).clamp(0.84, 1.40);
                  });
                  setSheetState(() {});
                },
              ),
              const SizedBox(height: MswSpacing.xs),
              MswActionTileCard(
                title: 'Salto rápido de sección',
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _openJumpToSectionSheet();
                },
              ),
              const SizedBox(height: MswSpacing.xs),
              MswActionTileCard(
                title: 'Mantener pantalla encendida',
                subtitle: _keepAwake
                    ? 'Activado durante el Modo Ensayo'
                    : 'Desactivado',
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _keepAwake
                        ? tokens.accentSoftBackground
                        : tokens.background,
                    borderRadius: BorderRadius.circular(MswRadius.sm),
                    border: Border.all(
                      color: _keepAwake ? tokens.action : tokens.border,
                    ),
                  ),
                  child: Text(
                    _keepAwake ? 'Sí' : 'No',
                    style: Theme.of(sheetCtx).textTheme.labelMedium?.copyWith(
                      color: _keepAwake
                          ? tokens.accentSoftForeground
                          : tokens.subtleText,
                    ),
                  ),
                ),
                onTap: () async {
                  await _toggleKeepAwake();
                  if (sheetCtx.mounted) setSheetState(() {});
                },
              ),
              const SizedBox(height: MswSpacing.md),
              MswPrimaryButton(
                label: 'Volver al ensayo',
                onPressed: () => Navigator.of(sheetCtx).pop(),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final sections = _controller.plan.sections;
    final isBeatOne = _state.isFirstBeat && _state.isPlaying;
    final sectionPos = sections.isEmpty
        ? '00 de 00'
        : '${(_state.sectionIndex + 1).toString().padLeft(2, '0')} de ${sections.length.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: _state.isPlaying ? tokens.chord : tokens.action,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'ESCENARIO',
              style: theme.textTheme.labelSmall?.copyWith(
                color: tokens.accentSoftForeground,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
        actions: [
          Semantics(
            button: true,
            toggled: _keepAwake,
            label: _keepAwake
                ? 'Mantener pantalla encendida activado'
                : 'Mantener pantalla encendida desactivado',
            child: InkWell(
              key: const Key('keep-awake-button'),
              onTap: _toggleKeepAwake,
              borderRadius: BorderRadius.circular(MswRadius.sm),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: MswSpacing.xs,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _keepAwake
                          ? Icons.wb_sunny_outlined
                          : Icons.stay_current_portrait,
                      size: 16,
                      color: _keepAwake
                          ? tokens.chord
                          : tokens.subtleText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _keepAwake ? 'Pantalla encendida' : 'Pantalla normal',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: _keepAwake
                            ? tokens.accentSoftForeground
                            : tokens.subtleText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('rehearsal-controls-button'),
            tooltip: 'Controles de ensayo',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openRehearsalControlsSheet,
          ),
          IconButton(
            key: const Key('close-rehearsal-button'),
            tooltip: 'Salir del ensayo',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            key: const Key('song-progress-bar'),
            value: _state.songProgress,
            backgroundColor: tokens.border,
            valueColor: AlwaysStoppedAnimation<Color>(tokens.action),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MswSpacing.md,
                MswSpacing.xs,
                MswSpacing.md,
                MswSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.song.title,
                    style: theme.textTheme.headlineSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'MODO ENSAYO / $sectionPos · Tono: $_effectiveKeyLabel • ${_state.bpm} BPM • ${_state.timeSignature.label}',
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: MswSpacing.xs),
                  Wrap(
                    spacing: MswSpacing.xs,
                    runSpacing: MswSpacing.xs,
                    children: [
                      MswMetaBadge(
                        label: _effectiveKeyLabel,
                        isChordOrPulse: true,
                      ),
                      MswMetaBadge(label: '${_state.bpm} BPM'),
                      MswMetaBadge(label: _state.timeSignature.label),
                    ],
                  ),
                ],
              ),
            ),
            _buildBeatBar(theme, isBeatOne),
            _buildSectionRoadmap(theme),
            Expanded(
              child: sections.isEmpty
                  ? Center(
                      child: Text(
                        'Sin secciones para ensayar',
                        style: theme.textTheme.headlineSmall,
                      ),
                    )
                  : ListView.builder(
                      key: const Key('rehearsal-continuous-list'),
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(
                        MswSpacing.md,
                        MswSpacing.xs,
                        MswSpacing.md,
                        MswSpacing.xl,
                      ),
                      itemCount: sections.length + 1,
                      itemBuilder: (context, index) {
                        if (index == sections.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: MswSpacing.xs),
                            child: MswActionTileCard(
                              key: const Key('quick-jump-sheet-button'),
                              title: 'Salto rápido de sección',
                              onTap: _openJumpToSectionSheet,
                            ),
                          );
                        }
                        final section = sections[index];
                        final isActive = index == _state.sectionIndex;
                        final isPast = index < _state.sectionIndex;

                        return Container(
                          key: _sectionKeys[index],
                          child: _buildContinuousSectionCard(
                            theme: theme,
                            section: section,
                            index: index,
                            isActive: isActive,
                            isPast: isPast,
                          ),
                        );
                      },
                    ),
            ),
            _buildControlBar(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildBeatBar(ThemeData theme, bool isBeatOne) {
    final tokens = AppTheme.tokensOf(context);
    final beatOneColor = tokens.chord;
    final otherBeatColor = tokens.action;
    final activeChordLabel = _state.activeChord != null
        ? ', acorde activo ${_renderChord(_state.activeChord!)}'
        : '';

    return Semantics(
      container: true,
      label:
          'Compás ${_state.currentBar} de ${_state.totalBarsInSection}$activeChordLabel',
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MswSpacing.md,
          vertical: MswSpacing.xxs,
        ),
        child: MswSurfaceCard(
          key: const Key('rehearsal-beat-bar'),
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.sm,
            vertical: MswSpacing.xs,
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: MswSpacing.xs,
            runSpacing: MswSpacing.xxs,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: MswSpacing.xs,
                runSpacing: MswSpacing.xxs,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accentSoftBackground,
                      borderRadius: BorderRadius.circular(MswRadius.sm),
                    ),
                    child: Text(
                      'Compás ${_state.currentBar} de ${_state.totalBarsInSection}',
                      key: const Key('bar-counter-text'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: tokens.accentSoftForeground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_state.activeChord != null)
                    Container(
                      key: const Key('active-chord-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(MswRadius.sm),
                        border: Border.all(color: tokens.chord),
                      ),
                      child: Text(
                        'Acorde: ${_renderChord(_state.activeChord!)}',
                        style: AppTheme.chordStyle(context, fontSize: 13),
                      ),
                    ),
                ],
              ),
              ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(_state.beatsPerBar, (index) {
                    final beatNumber = index + 1;
                    final isCurrent =
                        _state.isPlaying && _state.currentBeat == beatNumber;
                    final isB1 = beatNumber == 1;

                    return Container(
                      key: Key('rehearsal-beat-dot-$beatNumber'),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: isB1 ? 8 : 7,
                      height: isCurrent ? 22 : (isB1 ? 16 : 12),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? (isB1 ? beatOneColor : otherBeatColor)
                            : (isB1
                                  ? beatOneColor.withValues(alpha: 0.7)
                                  : tokens.border),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionRoadmap(ThemeData theme) {
    final sections = _controller.plan.sections;
    if (sections.isEmpty) return const SizedBox.shrink();
    final tokens = AppTheme.tokensOf(context);

    return Semantics(
      label: 'Mapa de secciones para saltar',
      child: SingleChildScrollView(
        key: const Key('section-roadmap-list'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: MswSpacing.md,
          vertical: MswSpacing.xxs,
        ),
        child: Row(
          children: [
            for (var index = 0; index < sections.length; index++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Builder(
                  builder: (context) {
                    final s = sections[index];
                    final isActive = index == _state.sectionIndex;
                    return Semantics(
                      button: true,
                      selected: isActive,
                      label: isActive
                          ? '${s.displayTitle}, sección actual'
                          : 'Saltar a ${s.displayTitle}',
                      child: ActionChip(
                        key: Key('roadmap-chip-$index'),
                        visualDensity: VisualDensity.compact,
                        label: Text(s.displayTitle),
                        backgroundColor: isActive
                            ? tokens.accentSoftBackground
                            : tokens.surface,
                        side: BorderSide(
                          color: isActive ? tokens.action : tokens.border,
                          width: isActive ? 1.5 : 1.0,
                        ),
                        labelStyle: theme.textTheme.labelMedium?.copyWith(
                          fontWeight:
                              isActive ? FontWeight.w700 : FontWeight.w500,
                          color: isActive
                              ? tokens.accentSoftForeground
                              : theme.colorScheme.onSurface,
                        ),
                        onPressed: () {
                          _controller.jumpToSection(index);
                          _scrollToSection(index);
                        },
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildContinuousSectionCard({
    required ThemeData theme,
    required RehearsalSection section,
    required int index,
    required bool isActive,
    required bool isPast,
  }) {
    final tokens = AppTheme.tokensOf(context);
    final type = section.type;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: isActive ? 1.0 : (isPast ? 0.65 : 0.92),
      child: Padding(
        key: isActive
            ? const Key('current-section-card')
            : Key('section-card-$index'),
        padding: const EdgeInsets.only(bottom: MswSpacing.sm),
        child: MswSurfaceCard(
          borderColor: isActive ? tokens.action : tokens.border,
          padding: const EdgeInsets.all(MswSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    SectionStyle.icon(type),
                    color: isActive
                        ? tokens.accentSoftForeground
                        : tokens.subtleText,
                    size: 16,
                  ),
                  const SizedBox(width: MswSpacing.xs),
                  Expanded(
                    child: Text(
                      section.displayTitle,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: isActive
                            ? tokens.accentSoftForeground
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? tokens.accentSoftBackground
                          : tokens.background,
                      borderRadius: BorderRadius.circular(MswRadius.sm),
                      border: Border.all(
                        color: isActive ? tokens.action : tokens.border,
                      ),
                    ),
                    child: Text(
                      isActive
                          ? 'En curso (${section.bars} comp.)'
                          : '${section.bars} comp.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isActive
                            ? tokens.accentSoftForeground
                            : tokens.subtleText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MswSpacing.sm),
              for (final line in section.lines) ...[
                _buildLineWithChords(line, theme, isActive),
                const SizedBox(height: MswSpacing.sm),
              ],
              if (section.lines.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: MswSpacing.xs),
                  child: Text(
                    'Instrumental (${section.bars} compases)',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontStyle: FontStyle.italic,
                      color: tokens.subtleText,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLineWithChords(
    SongLine line,
    ThemeData theme,
    bool isSectionActive,
  ) {
    final tokens = AppTheme.tokensOf(context);
    final chords = line.chords;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chords.isNotEmpty)
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: chords.map((c) {
              final rendered = _renderChord(c.chord);
              final isThisChordActive =
                  isSectionActive &&
                  _state.isPlaying &&
                  _state.activeChord == c.chord;

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: isThisChordActive
                      ? tokens.chord.withValues(alpha: 0.22)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: isThisChordActive
                      ? Border.all(color: tokens.chord)
                      : null,
                ),
                child: Text(
                  rendered,
                  style: AppTheme.chordStyle(
                    context,
                    fontSize: 16 * _fontScale,
                  ),
                ),
              );
            }).toList(),
          ),
        const SizedBox(height: 2),
        Text(
          line.content,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontSize: 17 * _fontScale,
            fontWeight: FontWeight.w500,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _buildControlBar(ThemeData theme) {
    final tokens = AppTheme.tokensOf(context);
    return Container(
      key: const Key('rehearsal-control-bar'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        MswSpacing.md,
        MswSpacing.xs,
        MswSpacing.md,
        MswSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border(top: BorderSide(color: tokens.border)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: MswSpacing.xs,
        runSpacing: MswSpacing.xs,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const Key('prev-section-button'),
                tooltip: 'Sección anterior',
                icon: const Icon(Icons.skip_previous),
                onPressed: () {
                  _controller.goToPreviousSection();
                  _scrollToSection(_controller.sectionIndex);
                },
              ),
              Semantics(
                button: true,
                label: _state.isPlaying
                    ? 'Pausar ensayo'
                    : (_state.isPaused ? 'Reanudar ensayo' : 'Iniciar ensayo'),
                child: FilledButton.icon(
                  key: const Key('rehearsal-play-pause-button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _state.isPlaying
                        ? tokens.destructive
                        : tokens.action,
                    foregroundColor: _state.isPlaying
                        ? (theme.brightness == Brightness.dark
                              ? tokens.onAction
                              : Colors.white)
                        : tokens.onAction,
                  ),
                  onPressed: _togglePlayPause,
                  icon: Icon(
                    _state.isPlaying ? Icons.pause : Icons.play_arrow,
                  ),
                  label: Text(
                    _state.isPlaying
                        ? 'Pausar'
                        : (_state.isPaused ? 'Reanudar' : 'Iniciar ensayo'),
                  ),
                ),
              ),
              IconButton(
                key: const Key('next-section-button'),
                tooltip: 'Siguiente sección',
                icon: const Icon(Icons.skip_next),
                onPressed: () {
                  _controller.goToNextSection();
                  _scrollToSection(_controller.sectionIndex);
                },
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const Key('rehearsal-bpm-dec'),
                tooltip: 'Bajar tempo 2 BPM',
                icon: const Icon(Icons.remove),
                onPressed: () => _controller.setBpm(_state.bpm - 2),
              ),
              Semantics(
                label: 'Tempo actual ${_state.bpm} BPM',
                child: Text(
                  '${_state.bpm}',
                  key: const Key('rehearsal-bpm-text'),
                  style: AppTheme.monoStyle(
                    context,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: const Key('rehearsal-bpm-inc'),
                tooltip: 'Subir tempo 2 BPM',
                icon: const Icon(Icons.add),
                onPressed: () => _controller.setBpm(_state.bpm + 2),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepperControlCard extends StatelessWidget {
  const _StepperControlCard({
    required this.label,
    required this.valueText,
    required this.decrementKey,
    required this.incrementKey,
    required this.onDecrement,
    required this.onIncrement,
    this.valueColor,
  });

  final String label;
  final String valueText;
  final Key decrementKey;
  final Key incrementKey;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MswSurfaceCard(
      padding: const EdgeInsets.symmetric(
        horizontal: MswSpacing.md,
        vertical: MswSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: theme.textTheme.titleSmall),
          ),
          IconButton(
            key: decrementKey,
            onPressed: onDecrement,
            icon: const Icon(Icons.remove),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MswSpacing.xs),
            child: Text(
              valueText,
              style: AppTheme.monoStyle(
                context,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: valueColor ?? theme.colorScheme.onSurface,
              ),
            ),
          ),
          IconButton(
            key: incrementKey,
            onPressed: onIncrement,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
