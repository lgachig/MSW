import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai_trace_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';
import 'privacy_settings_page.dart';

enum _AiActivityFilter { all, remoteOnly, localOnly }

class AiActivityPage extends ConsumerStatefulWidget {
  const AiActivityPage({super.key});

  @override
  ConsumerState<AiActivityPage> createState() => _AiActivityPageState();
}

class _AiActivityPageState extends ConsumerState<AiActivityPage> {
  _AiActivityFilter _filter = _AiActivityFilter.all;

  String _formatDateTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm ${dt.year} $hh:$min';
  }

  ({Color background, Color foreground}) _decisionTones(
    AiDecision decision,
    ThemeData theme,
  ) {
    final b = theme.brightness;
    return switch (decision) {
      AiDecision.aceptada => AppTheme.chipTones(b, Colors.green),
      AiDecision.editada => AppTheme.chipTones(b, Colors.teal),
      AiDecision.descartada => AppTheme.chipTones(b, Colors.orange),
      AiDecision.pendiente => AppTheme.chipTones(b, Colors.amber),
      AiDecision.bloqueada => AppTheme.chipTones(b, Colors.red),
      AiDecision.error => (
        background: theme.colorScheme.errorContainer,
        foreground: theme.colorScheme.onErrorContainer,
      ),
    };
  }

  Future<void> _showTraceDetail(AiTraceEntry item) async {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final tones = _decisionTones(item.decision, theme);

    await showMswBottomSheet<void>(
      context: context,
      title: 'Detalle de actividad',
      subtitle: _formatDateTime(item.createdAt),
      builder: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MswSurfaceCard(
            backgroundColor: tones.background,
            borderColor: tones.foreground.withValues(alpha: 0.25),
            padding: const EdgeInsets.all(MswSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.decision.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tones.foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(item.agentName, style: theme.textTheme.titleMedium),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswSurfaceCard(
            padding: const EdgeInsets.all(MswSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Motor',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: tokens.subtleText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.isRemoteAi ? 'IA en la nube' : 'OCR / Agente local',
                  style: theme.textTheme.titleSmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswSurfaceCard(
            padding: const EdgeInsets.all(MswSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Entrada',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: tokens.subtleText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(item.inputSummary, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.xs),
          MswSurfaceCard(
            padding: const EdgeInsets.all(MswSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Resultado',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: tokens.subtleText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(item.outputSummary, style: theme.textTheme.bodyMedium),
                if (item.errorMessage != null &&
                    item.errorMessage!.isNotEmpty) ...[
                  const SizedBox(height: MswSpacing.xs),
                  Text(
                    item.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.destructive,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: MswSpacing.md),
          MswPrimaryButton(
            label: 'Cerrar',
            onPressed: () => Navigator.of(sheetCtx).pop(),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClearHistory() async {
    final confirmed = await showMswConfirmSheet(
      context: context,
      title: '¿Limpiar historial?',
      message: 'Se borrarán todos los registros de actividad local y en la nube.',
      confirmLabel: 'Limpiar historial',
    );
    if (!confirmed || !mounted) return;
    await ref.read(aiTraceRepositoryProvider).clearAll();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final limit = ref.watch(aiDailyLimitProvider);
    final entriesAsync = ref.watch(aiActivityStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Actividad IA'),
        actions: [
          IconButton(
            key: const Key('ai-activity-privacy-button'),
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
      body: entriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) =>
            Center(child: Text('Error al cargar el registro de IA: $err')),
        data: (entries) {
          final now = DateTime.now();
          final dayStart = DateTime(now.year, now.month, now.day);
          final dayEnd = dayStart.add(const Duration(days: 1));
          final usedToday = entries.where((e) {
            if (!e.isRemoteAi || e.decision == AiDecision.bloqueada) {
              return false;
            }
            return !e.createdAt.isBefore(dayStart) &&
                e.createdAt.isBefore(dayEnd);
          }).length;
          final stats = AiUsageStats(
            usedToday: usedToday,
            dailyLimit: limit,
            totalProposals: entries.length,
          );

          final filtered = entries.where((e) {
            return switch (_filter) {
              _AiActivityFilter.all => true,
              _AiActivityFilter.remoteOnly =>
                e.isRemoteAi || e.decision == AiDecision.bloqueada,
              _AiActivityFilter.localOnly =>
                !e.isRemoteAi && e.decision != AiDecision.bloqueada,
            };
          }).toList(growable: false);

          final ratio = limit <= 0 ? 1.0 : (usedToday / limit).clamp(0.0, 1.0);
          final blockedTones = AppTheme.statusTones(
            theme.brightness,
            Colors.red,
          );
          final badgeTones = AppTheme.chipTones(
            theme.brightness,
            stats.isBlocked ? Colors.red : Colors.green,
          );

          return SafeArea(
            top: false,
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      MswSpacing.md,
                      MswSpacing.xs,
                      MswSpacing.md,
                      MswSpacing.md,
                    ),
                    children: [
                      Text(
                        'Registro en este dispositivo',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: tokens.subtleText,
                        ),
                      ),
                      const SizedBox(height: MswSpacing.xs),
                      MswSurfaceCard(
                        key: const Key('ai-daily-usage-card'),
                        padding: const EdgeInsets.all(MswSpacing.sm),
                        backgroundColor: stats.isBlocked
                            ? blockedTones.background
                            : tokens.surface,
                        borderColor: stats.isBlocked
                            ? blockedTones.border
                            : tokens.border,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: MswSpacing.xs,
                              runSpacing: MswSpacing.xxs,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Icon(
                                  stats.isBlocked
                                      ? Icons.block
                                      : Icons.shield_outlined,
                                  size: 18,
                                  color: stats.isBlocked
                                      ? blockedTones.foreground
                                      : tokens.accentSoftForeground,
                                ),
                                Text(
                                  'Tope diario de IA en la nube',
                                  style: theme.textTheme.titleSmall,
                                ),
                                Chip(
                                  key: const Key('ai-daily-limit-badge'),
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: badgeTones.background,
                                  label: Text(
                                    stats.isBlocked
                                        ? 'Bloqueado hoy'
                                        : 'Disponible',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: badgeTones.foreground,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: MswSpacing.xxs),
                            Text(
                              'Solicitudes hoy: $usedToday / $limit (restantes: ${stats.remainingToday})',
                              style: theme.textTheme.titleSmall,
                            ),
                            const SizedBox(height: MswSpacing.xxs),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(value: ratio),
                            ),
                            const SizedBox(height: MswSpacing.xxs),
                            Text(
                              'Al alcanzar $limit llamadas remotas en el día se bloquean nuevas subidas (OCR y agentes locales siguen disponibles).',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: MswSpacing.sm),
                      Wrap(
                        spacing: MswSpacing.xs,
                        children: [
                          ChoiceChip(
                            key: const Key('filter-ai-all'),
                            label: Text('Todas (${entries.length})'),
                            selected: _filter == _AiActivityFilter.all,
                            onSelected: (_) => setState(
                              () => _filter = _AiActivityFilter.all,
                            ),
                          ),
                          ChoiceChip(
                            key: const Key('filter-ai-remote'),
                            label: const Text('IA nube'),
                            selected: _filter == _AiActivityFilter.remoteOnly,
                            onSelected: (_) => setState(
                              () => _filter = _AiActivityFilter.remoteOnly,
                            ),
                          ),
                          ChoiceChip(
                            key: const Key('filter-ai-local'),
                            label: const Text('Agentes locales'),
                            selected: _filter == _AiActivityFilter.localOnly,
                            onSelected: (_) => setState(
                              () => _filter = _AiActivityFilter.localOnly,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: MswSpacing.sm),
                      if (filtered.isEmpty)
                        MswSurfaceCard(
                          padding: const EdgeInsets.all(MswSpacing.lg),
                          child: Text(
                            'Todavía no hay propuestas registradas en esta vista. Cuando digitalices una canción/medley o uses un agente aparecerá aquí con su entrada, propuesta y decisión.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        )
                      else
                        for (var i = 0; i < filtered.length; i++)
                          _buildTraceCard(i, filtered[i], theme, tokens),
                    ],
                  ),
                ),
                if (entries.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      MswSpacing.md,
                      MswSpacing.xs,
                      MswSpacing.md,
                      MswSpacing.sm,
                    ),
                    child: MswDestructiveButton(
                      key: const Key('clear-ai-history-button'),
                      label: 'Limpiar historial',
                      onPressed: _confirmClearHistory,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTraceCard(
    int index,
    AiTraceEntry item,
    ThemeData theme,
    MswThemeTokens tokens,
  ) {
    final tones = _decisionTones(item.decision, theme);
    return Padding(
      padding: const EdgeInsets.only(bottom: MswSpacing.xs),
      child: MswSurfaceCard(
        key: Key('ai-trace-item-$index'),
        onTap: () => _showTraceDetail(item),
        padding: const EdgeInsets.all(MswSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: MswSpacing.xs,
              runSpacing: MswSpacing.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  item.isRemoteAi ? Icons.cloud_outlined : Icons.memory,
                  size: 18,
                  color: tokens.accentSoftForeground,
                ),
                Text(item.agentName, style: theme.textTheme.titleSmall),
                Chip(
                  key: Key('ai-trace-decision-$index'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: tones.background,
                  label: Text(
                    item.decision.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: tones.foreground,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: MswSpacing.xxs),
            Text(
              _formatDateTime(item.createdAt),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: MswSpacing.xs),
            Text(
              'Entrada: ${item.inputSummary}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Propuesta de salida: ${item.outputSummary}',
              style: theme.textTheme.bodySmall,
            ),
            if (item.retryCount > 0) ...[
              const SizedBox(height: MswSpacing.xxs),
              Text(
                'Reintentos con espera: ${item.retryCount}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: tokens.accentSoftForeground,
                ),
              ),
            ],
            if (item.errorMessage != null && item.errorMessage!.isNotEmpty) ...[
              const SizedBox(height: MswSpacing.xxs),
              Text(
                'Detalle: ${item.errorMessage}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.destructive,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
