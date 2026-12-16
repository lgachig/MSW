import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/ai_trace_repository.dart';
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

  Color _decisionColor(AiDecision decision, ThemeData theme) =>
      switch (decision) {
        AiDecision.aceptada => Colors.green.shade100,
        AiDecision.editada => Colors.teal.shade100,
        AiDecision.descartada => Colors.orange.shade100,
        AiDecision.pendiente => Colors.amber.shade100,
        AiDecision.bloqueada => Colors.red.shade100,
        AiDecision.error => theme.colorScheme.errorContainer,
      };

  Color _decisionTextColor(AiDecision decision, ThemeData theme) =>
      switch (decision) {
        AiDecision.aceptada => Colors.green.shade900,
        AiDecision.editada => Colors.teal.shade900,
        AiDecision.descartada => Colors.orange.shade900,
        AiDecision.pendiente => Colors.amber.shade900,
        AiDecision.bloqueada => Colors.red.shade900,
        AiDecision.error => theme.colorScheme.onErrorContainer,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final limit = ref.watch(aiDailyLimitProvider);
    final entriesAsync = ref.watch(aiActivityStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Registro y límites de IA'),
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
              _AiActivityFilter.remoteOnly => e.isRemoteAi || e.decision == AiDecision.bloqueada,
              _AiActivityFilter.localOnly => !e.isRemoteAi && e.decision != AiDecision.bloqueada,
            };
          }).toList(growable: false);

          final ratio = limit <= 0
              ? 1.0
              : (usedToday / limit).clamp(0.0, 1.0);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                key: const Key('ai-daily-usage-card'),
                color: stats.isBlocked
                    ? Colors.red.shade50
                    : theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            stats.isBlocked
                                ? Icons.block
                                : Icons.shield_outlined,
                            color: stats.isBlocked
                                ? Colors.red.shade700
                                : theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Tope diario de IA en la nube',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Chip(
                            key: const Key('ai-daily-limit-badge'),
                            backgroundColor: stats.isBlocked
                                ? Colors.red.shade100
                                : Colors.green.shade100,
                            label: Text(
                              stats.isBlocked ? 'Bloqueado hoy' : 'Disponible',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: stats.isBlocked
                                    ? Colors.red.shade900
                                    : Colors.green.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Solicitudes hoy: $usedToday / $limit (restantes: ${stats.remainingToday})',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(value: ratio),
                      const SizedBox(height: 8),
                      Text(
                        'Al alcanzar $limit llamadas remotas en el día se bloquean nuevas subidas para controlar el costo (el OCR y los agentes locales siguen disponibles). Ante fallos transitorios se aplican hasta 2 reintentos con espera exponencial (1s → 2s).',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    key: const Key('filter-ai-all'),
                    label: Text('Todas (${entries.length})'),
                    selected: _filter == _AiActivityFilter.all,
                    onSelected: (_) =>
                        setState(() => _filter = _AiActivityFilter.all),
                  ),
                  ChoiceChip(
                    key: const Key('filter-ai-remote'),
                    label: const Text('IA nube'),
                    selected: _filter == _AiActivityFilter.remoteOnly,
                    onSelected: (_) =>
                        setState(() => _filter = _AiActivityFilter.remoteOnly),
                  ),
                  ChoiceChip(
                    key: const Key('filter-ai-local'),
                    label: const Text('Agentes locales'),
                    selected: _filter == _AiActivityFilter.localOnly,
                    onSelected: (_) =>
                        setState(() => _filter = _AiActivityFilter.localOnly),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Todavía no hay propuestas registradas en esta vista. Cuando digitalices una canción/medley o uses un agente aparecerá aquí con su entrada, propuesta y decisión.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                for (var i = 0; i < filtered.length; i++)
                  _buildTraceCard(i, filtered[i], theme),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTraceCard(int index, AiTraceEntry item, ThemeData theme) {
    return Card(
      key: Key('ai-trace-item-$index'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  item.isRemoteAi ? Icons.cloud_outlined : Icons.memory,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.agentName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                Chip(
                  key: Key('ai-trace-decision-$index'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: _decisionColor(item.decision, theme),
                  label: Text(
                    item.decision.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _decisionTextColor(item.decision, theme),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _formatDateTime(item.createdAt),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Entrada: ${item.inputSummary}',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              'Propuesta de salida: ${item.outputSummary}',
              style: const TextStyle(fontSize: 13),
            ),
            if (item.retryCount > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Reintentos con espera: ${item.retryCount}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.secondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (item.errorMessage != null && item.errorMessage!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Detalle: ${item.errorMessage}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
