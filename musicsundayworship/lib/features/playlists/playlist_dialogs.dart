import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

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

/// Shared modal dialog for creating, editing, or duplicating a playlist.
Future<PlaylistMetadataResult?> showPlaylistMetadataDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialName = '',
  DateTime? initialDate,
  String? initialNotes,
}) {
  return showDialog<PlaylistMetadataResult>(
    context: context,
    builder: (_) => _PlaylistMetadataDialog(
      title: title,
      confirmLabel: confirmLabel,
      initialName: initialName,
      initialDate: initialDate ?? nextSundayDate(),
      initialNotes: initialNotes,
    ),
  );
}

class _PlaylistMetadataDialog extends StatefulWidget {
  const _PlaylistMetadataDialog({
    required this.title,
    required this.confirmLabel,
    required this.initialName,
    required this.initialDate,
    this.initialNotes,
  });

  final String title;
  final String confirmLabel;
  final String initialName;
  final DateTime initialDate;
  final String? initialNotes;

  @override
  State<_PlaylistMetadataDialog> createState() =>
      _PlaylistMetadataDialogState();
}

class _PlaylistMetadataDialogState extends State<_PlaylistMetadataDialog> {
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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('playlist-name-input'),
              controller: _nameController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Nombre del servicio',
                hintText: 'Ej. Servicio Dominical AM',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('playlist-date-button'),
              onPressed: () async {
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
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text('Fecha: ${formatServiceDate(_selectedDate)}'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('playlist-notes-input'),
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notas (opcional)',
                hintText: 'Ej. Cena del Señor / Equipo A',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('playlist-confirm-button'),
          onPressed: () {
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
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
