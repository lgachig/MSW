import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../data/ai_server_repository.dart';
import '../../music_engine/chord.dart';
import '../../music_engine/music_key_detector.dart';

class DigitizeException implements Exception {
  const DigitizeException(this.message);
  final String message;

  @override
  String toString() => message;
}

class DigitizedChord {
  const DigitizedChord({required this.chord, required this.position});

  final String chord;
  final int position;

  bool get isValid => Chord.parse(chord) != null;

  Map<String, dynamic> toJson() => {
    'chord': chord,
    'position': position,
  };

  factory DigitizedChord.fromJson(Map<String, dynamic> json) => DigitizedChord(
    chord: json['chord'] as String,
    position: json['position'] as int,
  );
}

class DigitizedLine {
  const DigitizedLine({required this.text, required this.chords});

  final String text;
  final List<DigitizedChord> chords;

  Map<String, dynamic> toJson() => {
    'text': text,
    'chords': chords.map((c) => c.toJson()).toList(),
  };

  factory DigitizedLine.fromJson(Map<String, dynamic> json) => DigitizedLine(
    text: json['text'] as String,
    chords: (json['chords'] as List<dynamic>)
        .map((item) => DigitizedChord.fromJson(item as Map<String, dynamic>))
        .toList(growable: false),
  );
}

class DigitizedSection {
  const DigitizedSection({required this.name, required this.lines});

  final String name;
  final List<DigitizedLine> lines;

  Map<String, dynamic> toJson() => {
    'name': name,
    'lines': lines.map((l) => l.toJson()).toList(),
  };

  factory DigitizedSection.fromJson(Map<String, dynamic> json) =>
      DigitizedSection(
        name: json['name'] as String,
        lines: (json['lines'] as List<dynamic>)
            .map((item) => DigitizedLine.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
      );
}

class DigitizedSong {
  const DigitizedSong({
    required this.title,
    required this.key,
    required this.sections,
  });

  final String? title;
  final String? key;
  final List<DigitizedSection> sections;

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title,
    if (key != null) 'key': key,
    'sections': sections.map((s) => s.toJson()).toList(),
  };

  Iterable<DigitizedChord> get chords =>
      sections.expand((section) => section.lines.expand((line) => line.chords));

  int get chordCount => chords.length;

  int get validChordCount => chords.where((chord) => chord.isValid).length;

  double get validChordPercentage =>
      chordCount == 0 ? 0 : validChordCount * 100 / chordCount;

  factory DigitizedSong.fromJson(Map<String, dynamic> json) {
    final sections = (json['sections'] as List<dynamic>)
        .map((item) => DigitizedSection.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
    final rawKey = json['key'] as String?;
    final chords = sections
        .expand((s) => s.lines.expand((l) => l.chords.map((c) => c.chord)));
    final detectedFallback = MusicKeyDetector.detectKey(chords);
    final key = (rawKey != null && rawKey.trim().isNotEmpty)
        ? rawKey.trim()
        : detectedFallback;

    return DigitizedSong(
      title: json['title'] as String?,
      key: key,
      sections: sections,
    );
  }

  String get chordOverLyricText => sections
      .map(
        (section) => [
          '## ${section.name}',
          for (final line in section.lines) ...[
            if (line.chords.isNotEmpty) _formatChordLine(line.chords),
            line.text,
          ],
        ].join('\n'),
      )
      .join('\n\n');

  static String _formatChordLine(List<DigitizedChord> chords) {
    final sorted = [...chords]
      ..sort((a, b) => a.position.compareTo(b.position));
    final buffer = StringBuffer();
    for (final item in sorted) {
      final position = item.position.clamp(0, 1000);
      if (buffer.length < position) {
        buffer.write(' ' * (position - buffer.length));
      }
      if (buffer.length > position) {
        buffer.write(' ');
      }
      buffer.write(item.chord);
    }
    return buffer.toString();
  }
}

class DigitizedMedleySong {
  const DigitizedMedleySong({
    required this.title,
    this.author,
    required this.song,
  });

  final String title;
  final String? author;
  final DigitizedSong song;

  factory DigitizedMedleySong.fromJson(Map<String, dynamic> json) {
    final parsedSong = DigitizedSong.fromJson(json);
    final rawTitle = (json['title'] as String?)?.trim();
    final rawAuthor = (json['author'] as String?)?.trim();
    return DigitizedMedleySong(
      title: (rawTitle == null || rawTitle.isEmpty) ? 'Canción' : rawTitle,
      author: (rawAuthor == null || rawAuthor.isEmpty) ? null : rawAuthor,
      song: parsedSong,
    );
  }
}

class DigitizedMedley {
  const DigitizedMedley({
    this.medleyName,
    required this.songs,
  });

  final String? medleyName;
  final List<DigitizedMedleySong> songs;

  factory DigitizedMedley.fromJson(Map<String, dynamic> json) {
    final rawName = (json['medley_name'] as String?)?.trim();
    final rawSongs = (json['songs'] as List<dynamic>)
        .map((item) => DigitizedMedleySong.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
    return DigitizedMedley(
      medleyName: (rawName == null || rawName.isEmpty) ? null : rawName,
      songs: rawSongs,
    );
  }
}

abstract interface class RemoteDigitizeService {
  Future<DigitizedSong> digitize(String imagePath);
}

abstract interface class MedleyDigitizeService {
  Future<DigitizedMedley> digitizeMedley(List<String> imagePaths);
}

class HttpRemoteDigitizeService
    implements RemoteDigitizeService, MedleyDigitizeService {
  HttpRemoteDigitizeService({
    required this.baseUrl,
    this.resolveBaseUrl,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final FutureOr<String> Function()? resolveBaseUrl;
  final http.Client _client;

  Future<Uri> _validatedBaseUri() async {
    final resolved = resolveBaseUrl == null ? baseUrl : await resolveBaseUrl!();
    final configuredUrl = resolved.trim();
    if (configuredUrl.isEmpty) {
      throw const DigitizeException(
        'Configura la URL del servidor IA en Ajustes y privacidad para habilitar la digitalización con IA.',
      );
    }

    final uri = Uri.tryParse(configuredUrl);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const DigitizeException(
        'La URL del servicio de digitalización no es válida.',
      );
    }
    return uri;
  }

  /// Verifica conectividad con `GET /health` del servidor configurado.
  Future<void> checkHealth({
    String? overrideUrl,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final raw = (overrideUrl ?? (resolveBaseUrl == null ? baseUrl : await resolveBaseUrl!()))
        .trim();
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const DigitizeException(
        'Ingresa una URL válida (por ejemplo https://...devtunnels.ms).',
      );
    }
    try {
      final response = await _client.get(uri.resolve('/health')).timeout(timeout);
      if (response.statusCode != 200) {
        throw DigitizeException(
          'El servidor respondió HTTP ${response.statusCode}. Verifica que uvicorn esté encendido.',
        );
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! Map<String, dynamic> || body['status'] != 'ok') {
        throw const DigitizeException(
          'La URL no corresponde al backend de MSW (/health inválido).',
        );
      }
    } on DigitizeException {
      rethrow;
    } on TimeoutException {
      throw const DigitizeException(
        'Tiempo agotado al conectar con el servidor IA.',
      );
    } on FormatException {
      throw const DigitizeException(
        'El servidor respondió algo inesperado (revisa que el puerto sea público).',
      );
    } on Exception {
      throw const DigitizeException(
        'No se pudo conectar con el servidor. Verifica que esté encendido y con túnel activo.',
      );
    }
  }

  Future<http.MultipartFile> _multipartFile(
    String fieldName,
    String imagePath,
  ) async {
    final extension = _extension(imagePath);
    final mimeType = _mimeTypeForExtension(extension);
    if (mimeType == null) {
      throw const DigitizeException(
        'El formato de la imagen no es compatible. Usa JPEG, PNG, WebP, HEIC o HEIF.',
      );
    }
    return http.MultipartFile.fromPath(
      fieldName,
      imagePath,
      contentType: MediaType.parse(mimeType),
    );
  }

  Future<T> _sendMultipart<T>(
    http.MultipartRequest request,
    T Function(Map<String, dynamic> json) parse, {
    Duration timeout = const Duration(seconds: 120),
  }) async {
    try {
      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      final rawText = utf8.decode(response.bodyBytes, allowMalformed: true).trim();

      dynamic body;
      var decodedJson = false;
      if (rawText.isNotEmpty) {
        try {
          body = jsonDecode(rawText);
          decodedJson = true;
        } on FormatException {
          decodedJson = false;
        }
      }

      if (response.statusCode != 200) {
        if (decodedJson && body is Map<String, dynamic>) {
          final detail = body['detail'];
          if (detail is String && detail.trim().isNotEmpty) {
            throw DigitizeException(detail);
          }
          if (detail is List && detail.isNotEmpty) {
            final first = detail.first;
            if (first is Map && first['msg'] is String) {
              throw DigitizeException(
                'Solicitud inválida (${response.statusCode}): ${first['msg']}',
              );
            }
          }
        }
        if (response.statusCode == 404) {
          throw const DigitizeException(
            'El servidor no tiene disponible /digitize-medley (HTTP 404). Verifica que el backend esté actualizado.',
          );
        }
        throw DigitizeException(
          'El servicio respondió con error HTTP ${response.statusCode}.',
        );
      }

      if (!decodedJson) {
        throw const DigitizeException(
          'El servicio no devolvió un JSON válido (verifica la URL MSW_DIGITIZE_API_URL).',
        );
      }
      if (body is! Map<String, dynamic>) {
        throw const DigitizeException(
          'El servicio devolvió un resultado inválido.',
        );
      }
      try {
        return parse(body);
      } on FormatException {
        throw const DigitizeException(
          'El servicio devolvió un resultado incompleto.',
        );
      } on TypeError {
        throw const DigitizeException(
          'El servicio devolvió un resultado incompleto.',
        );
      }
    } on DigitizeException {
      rethrow;
    } on TimeoutException {
      throw const DigitizeException(
        'La digitalización con IA tardó demasiado en responder. Intenta con menos páginas a la vez o usa OCR en dispositivo.',
      );
    } on FormatException {
      throw const DigitizeException('El servicio devolvió un JSON inválido.');
    } on Exception {
      throw const DigitizeException(
        'No se pudo conectar con el servicio. Revisa internet e inténtalo de nuevo.',
      );
    }
  }

  @override
  Future<DigitizedSong> digitize(String imagePath) async {
    final uri = await _validatedBaseUri();
    final request = http.MultipartRequest('POST', uri.resolve('/digitize'));
    request.files.add(await _multipartFile('image', imagePath));
    return _sendMultipart(request, DigitizedSong.fromJson);
  }

  @override
  Future<DigitizedMedley> digitizeMedley(List<String> imagePaths) async {
    if (imagePaths.isEmpty) {
      throw const DigitizeException(
        'Agrega al menos una foto para digitalizar el medley.',
      );
    }
    final uri = await _validatedBaseUri();
    final request = http.MultipartRequest(
      'POST',
      uri.resolve('/digitize-medley'),
    );
    for (final path in imagePaths) {
      request.files.add(await _multipartFile('images', path));
    }
    return _sendMultipart(
      request,
      DigitizedMedley.fromJson,
      timeout: const Duration(seconds: 260),
    );
  }

  static String _extension(String path) {
    final fileName = path.split(Platform.pathSeparator).last.toLowerCase();
    final dot = fileName.lastIndexOf('.');
    return dot == -1 ? '' : fileName.substring(dot + 1);
  }

  static String? _mimeTypeForExtension(String extension) => switch (extension) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'heif' => 'image/heif',
    _ => null,
  };
}

final remoteDigitizeServiceProvider = Provider<RemoteDigitizeService>((ref) {
  final repo = ref.watch(aiServerRepositoryProvider);
  return HttpRemoteDigitizeService(
    baseUrl: AiServerRepository.compileTimeDefaultUrl,
    resolveBaseUrl: repo.readBaseUrl,
  );
});

final medleyDigitizeServiceProvider = Provider<MedleyDigitizeService>((ref) {
  final base = ref.watch(remoteDigitizeServiceProvider);
  if (base is MedleyDigitizeService) {
    return base as MedleyDigitizeService;
  }
  final repo = ref.watch(aiServerRepositoryProvider);
  return HttpRemoteDigitizeService(
    baseUrl: AiServerRepository.compileTimeDefaultUrl,
    resolveBaseUrl: repo.readBaseUrl,
  );
});
