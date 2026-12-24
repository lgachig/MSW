import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/msw_components.dart';

/// Standard 12 musical keys aligned with [SongDetailPage] transposition targets.
const List<String> playlistKeyOptions = [
  'C',
  'Db',
  'D',
  'Eb',
  'E',
  'F',
  'Gb',
  'G',
  'Ab',
  'A',
  'Bb',
  'B',
];

const _weekdaysEs = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

/// Formats a service date in Spanish (e.g., `Dom 06/12/2026`).
String formatServiceDate(DateTime date) {
  final dayName = _weekdaysEs[(date.weekday - 1).clamp(0, 6)];
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$dayName $day/$month/${date.year}';
}

/// Returns the upcoming Sunday date at noon local time.
DateTime nextSundayDate([DateTime? from]) {
  final base = from ?? clock.now();
  final daysUntil = (DateTime.sunday - base.weekday) % 7;
  final delta = daysUntil == 0 ? 7 : daysUntil;
  final target = base.add(Duration(days: delta));
  return DateTime(target.year, target.month, target.day, 12);
}

class PlaylistMetadataResult {
  const PlaylistMetadataResult({
    required this.name,
    required this.serviceDate,
    this.notes,
  });

  final String name;
  final DateTime serviceDate;
  final String? notes;
}

/// Shared modal sheet for creating, editing, or duplicating a playlist.
Future<PlaylistMetadataResult?> showPlaylistMetadataDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialName = '',
  DateTime? initialDate,
  String? initialNotes,
}) {
  final lowerTitle = title.toLowerCase();
  final subtitle = lowerTitle.contains('duplicar')
      ? 'Se conservará el orden del repertorio original.'
      : lowerTitle.contains('editar')
      ? 'Actualiza el nombre, fecha o notas del servicio.'
      : 'Crea un repertorio para un servicio o ensayo.';

  return showMswBottomSheet<PlaylistMetadataResult>(
    context: context,
    title: title,
    subtitle: subtitle,
    builder: (_) => _PlaylistMetadataForm(
      confirmLabel: confirmLabel,
      initialName: initialName,
      initialDate: initialDate ?? nextSundayDate(),
      initialNotes: initialNotes,
    ),
  );
}

class _PlaylistMetadataForm extends StatefulWidget {
  const _PlaylistMetadataForm({
    required this.confirmLabel,
    required this.initialName,
    required this.initialDate,
    this.initialNotes,
  });

  final String confirmLabel;
  final String initialName;
  final DateTime initialDate;
  final String? initialNotes;

  @override
  State<_PlaylistMetadataForm> createState() => _PlaylistMetadataFormState();
}

class _PlaylistMetadataFormState extends State<_PlaylistMetadataForm> {
  late final TextEditingController _nameController;
  late final TextEditingController _notesController;
  late DateTime _selectedDate;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _notesController = TextEditingController(text: widget.initialNotes ?? '');
    _selectedDate = widget.initialDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _errorText = 'Ingresa un nombre para la playlist';
      });
      return;
    }
    final notes = _notesController.text.trim();
    Navigator.of(context).pop(
      PlaylistMetadataResult(
        name: trimmed,
        serviceDate: _selectedDate,
        notes: notes.isEmpty ? null : notes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('playlist-name-input'),
          controller: _nameController,
          autofocus: true,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Nombre del servicio',
            hintText: 'Ej. Servicio Dominical AM',
            errorText: _errorText,
          ),
          onChanged: (_) {
            if (_errorText != null) {
              setState(() => _errorText = null);
            }
          },
        ),
        const SizedBox(height: MswSpacing.sm),
        MswSurfaceCard(
          padding: EdgeInsets.zero,
          child: InkWell(
            key: const Key('playlist-date-button'),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null && mounted) {
                setState(() {
                  _selectedDate = DateTime(
                    picked.year,
                    picked.month,
                    picked.day,
                    12,
                  );
                });
              }
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: MswSpacing.md,
                  vertical: MswSpacing.sm,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 18,
                      color: tokens.accentSoftForeground,
                    ),
                    const SizedBox(width: MswSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Fecha', style: theme.textTheme.bodySmall),
                          Text(
                            'Fecha: ${formatServiceDate(_selectedDate)}',
                            style: theme.textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: tokens.subtleText),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: MswSpacing.sm),
        TextField(
          key: const Key('playlist-notes-input'),
          controller: _notesController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Notas (opcional)',
            hintText: 'Ej. Cena del Señor / Equipo A',
          ),
        ),
        const SizedBox(height: MswSpacing.md),
        MswSecondaryButton(
          label: 'Cancelar',
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: MswSpacing.xs),
        MswPrimaryButton(
          key: const Key('playlist-confirm-button'),
          label: widget.confirmLabel,
          onPressed: _submit,
        ),
      ],
    );
  }
}
