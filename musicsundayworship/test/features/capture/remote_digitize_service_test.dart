import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musicsundayworship/features/capture/remote_digitize_service.dart';

class RecordingClient extends http.BaseClient {
  RecordingClient(this.onRequest);

  final Future<http.StreamedResponse> Function(
    http.BaseRequest request,
  ) onRequest;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      onRequest(request);
}

void main() {
  test('uploads image and maps structured song response', () async {
    final directory = await Directory.systemTemp.createTemp('msw-digitize-');
    addTearDown(() => directory.delete(recursive: true));
    final image = File('${directory.path}/song.jpg')
      ..writeAsBytesSync([1, 2, 3]);
    http.BaseRequest? sentRequest;
    final client = MockClient((request) async {
      sentRequest = request;
      return http.Response(
        jsonEncode({
          'title': 'Canto',
          'key': 'G',
          'sections': [
            {
              'name': 'Coro',
              'lines': [
                {
                  'text': 'Tu amor permanece',
                  'chords': [
                    {'chord': 'G', 'position': 0},
                    {'chord': 'C', 'position': 5},
                  ],
                },
              ],
            },
          ],
        }),
        200,
      );
    });
    final service = HttpRemoteDigitizeService(
      baseUrl: 'https://api.example.com',
      client: client,
    );

    final result = await service.digitize(image.path);

    expect(sentRequest?.url.path, '/digitize');
    expect(sentRequest?.method, 'POST');
    expect(result.title, 'Canto');
    expect(result.key, 'G');
    expect(result.chordOverLyricText, '## Coro\nG    C\nTu amor permanece');
    client.close();
  });

  test('declares the image MIME type in the multipart part', () async {
    final directory = await Directory.systemTemp.createTemp('msw-digitize-');
    addTearDown(() => directory.delete(recursive: true));
    final image = File('${directory.path}/song.heic')
      ..writeAsBytesSync([0, 1, 2]);
    List<int>? sentBody;
    final client = RecordingClient((request) async {
      sentBody = await request.finalize().toBytes();
      return http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode({
          'title': null,
          'key': null,
          'sections': [],
        }))),
        200,
      );
    });
    final service = HttpRemoteDigitizeService(
      baseUrl: 'https://api.example.com',
      client: client,
    );
    await service.digitize(image.path);
    await service.digitize(image.path);

    expect(
      utf8.decode(sentBody!),
      contains('content-type: image/heic'),
    );
    client.close();
  });

  test('reports missing service URL without sending a request', () async {
    final directory = await Directory.systemTemp.createTemp('msw-digitize-');
    addTearDown(() => directory.delete(recursive: true));
    final image = File('${directory.path}/song.jpg')..writeAsBytesSync([1]);
    final service = HttpRemoteDigitizeService(baseUrl: '');

    await expectLater(
      service.digitize(image.path),
      throwsA(isA<DigitizeException>()),
    );
  });

  test('turns invalid response JSON into a user-safe error', () async {
    final directory = await Directory.systemTemp.createTemp('msw-digitize-');
    addTearDown(() => directory.delete(recursive: true));
    final image = File('${directory.path}/song.jpg')..writeAsBytesSync([1]);
    final client = MockClient(
      (_) async => http.Response('{"title": "missing sections"}', 200),
    );
    final service = HttpRemoteDigitizeService(
      baseUrl: 'https://api.example.com',
      client: client,
    );

    await expectLater(
      service.digitize(image.path),
      throwsA(isA<DigitizeException>()),
    );
    client.close();
  });

  test(
    'marks invalid chords using the music engine and calculates validity',
    () {
      final song = DigitizedSong.fromJson({
        'title': 'Canto',
        'key': 'G',
        'sections': [
          {
            'name': 'Verso',
            'lines': [
              {
                'text': 'Tu amor permanece',
                'chords': [
                  {'chord': 'G', 'position': 0},
                  {'chord': 'Hx', 'position': 5},
                ],
              },
            ],
          },
        ],
      });

      expect(song.chordCount, 2);
      expect(song.validChordCount, 1);
      expect(song.validChordPercentage, 50);
      expect(song.chords.map((chord) => chord.isValid), [true, false]);
    },
  );

  test('reports zero valid percentage when no chords were detected', () {
    final song = DigitizedSong.fromJson({
      'title': null,
      'key': null,
      'sections': [
        {'name': 'Verso', 'lines': []},
      ],
    });

    expect(song.chordCount, 0);
    expect(song.validChordCount, 0);
    expect(song.validChordPercentage, 0);
  });

  test('uploads multiple medley images and maps separated songs with structure', () async {
    final directory = await Directory.systemTemp.createTemp('msw-medley-dig-');
    addTearDown(() => directory.delete(recursive: true));
    final page1 = File('${directory.path}/page1.jpg')..writeAsBytesSync([1, 2, 3]);
    final page2 = File('${directory.path}/page2.png')..writeAsBytesSync([4, 5, 6]);
    http.BaseRequest? sentRequest;
    int? uploadedFileCount;
    final client = RecordingClient((request) async {
      sentRequest = request;
      if (request is http.MultipartRequest) {
        uploadedFileCount = request.files.length;
      }
      await request.finalize().toBytes();
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'medley_name': 'Medley de Victoria',
              'songs': [
                {
                  'title': 'Alabaré',
                  'author': 'Tradicional',
                  'key': 'C',
                  'sections': [
                    {
                      'name': 'Coro',
                      'lines': [
                        {
                          'text': 'Alabaré a mi Señor',
                          'chords': [
                            {'chord': 'C', 'position': 0},
                            {'chord': 'G', 'position': 10},
                          ],
                        },
                      ],
                    },
                  ],
                },
                {
                  'title': 'Digno Es Él',
                  'author': 'Miel San Marcos',
                  'key': 'D',
                  'sections': [
                    {
                      'name': 'Puente',
                      'lines': [
                        {
                          'text': 'Santo eres Tú',
                          'chords': [
                            {'chord': 'D', 'position': 0},
                          ],
                        },
                      ],
                    },
                  ],
                },
              ],
            }),
          ),
        ),
        200,
      );
    });
    final service = HttpRemoteDigitizeService(
      baseUrl: 'https://api.example.com',
      client: client,
    );

    final medley = await service.digitizeMedley([page1.path, page2.path]);

    expect(sentRequest?.url.path, '/digitize-medley');
    expect(sentRequest?.method, 'POST');
    expect(uploadedFileCount, 2);
    expect(medley.medleyName, 'Medley de Victoria');
    expect(medley.songs.length, 2);
    expect(medley.songs[0].title, 'Alabaré');
    expect(medley.songs[0].author, 'Tradicional');
    expect(medley.songs[0].song.key, 'C');
    expect(medley.songs[0].song.chordOverLyricText, '## Coro\nC         G\nAlabaré a mi Señor');
    expect(medley.songs[1].title, 'Digno Es Él');
    expect(medley.songs[1].author, 'Miel San Marcos');
    expect(medley.songs[1].song.chordOverLyricText, '## Puente\nD\nSanto eres Tú');
    client.close();
  });

  test('reports HTTP status instead of invalid JSON on non-JSON error pages', () async {
    final directory = await Directory.systemTemp.createTemp('msw-err-');
    addTearDown(() => directory.delete(recursive: true));
    final page1 = File('${directory.path}/page1.jpg')..writeAsBytesSync([1, 2, 3]);
    final client = MockClient(
      (_) async => http.Response('<html><body>502 Bad Gateway</body></html>', 502),
    );
    final service = HttpRemoteDigitizeService(
      baseUrl: 'https://api.example.com',
      client: client,
    );

    await expectLater(
      service.digitizeMedley([page1.path]),
      throwsA(
        isA<DigitizeException>().having(
          (e) => e.message,
          'message',
          contains('HTTP 502'),
        ),
      ),
    );
    client.close();
  });

  test('surfaces FastAPI validation list detail cleanly', () async {
    final directory = await Directory.systemTemp.createTemp('msw-422-');
    addTearDown(() => directory.delete(recursive: true));
    final page1 = File('${directory.path}/page1.jpg')..writeAsBytesSync([1, 2, 3]);
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'detail': [
            {'msg': 'Field required'},
          ],
        }),
        422,
      ),
    );
    final service = HttpRemoteDigitizeService(
      baseUrl: 'https://api.example.com',
      client: client,
    );

    await expectLater(
      service.digitizeMedley([page1.path]),
      throwsA(
        isA<DigitizeException>().having(
          (e) => e.message,
          'message',
          allOf(contains('422'), contains('Field required')),
        ),
      ),
    );
    client.close();
  });

  test('uses dynamic resolveBaseUrl and checks /health', () async {
    var dynamicUrl = 'https://first.example.com';
    final seenUrls = <String>[];
    final client = MockClient((request) async {
      seenUrls.add(request.url.toString());
      return http.Response(jsonEncode({'status': 'ok'}), 200);
    });
    final service = HttpRemoteDigitizeService(
      baseUrl: '',
      resolveBaseUrl: () async => dynamicUrl,
      client: client,
    );

    await service.checkHealth();
    dynamicUrl = 'https://second.example.com/';
    await service.checkHealth();

    expect(seenUrls, [
      'https://first.example.com/health',
      'https://second.example.com/health',
    ]);
    client.close();
  });
}
