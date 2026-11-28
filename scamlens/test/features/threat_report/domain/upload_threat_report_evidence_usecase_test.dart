import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamlens/features/threat_report/domain/repositories/threat_report_evidence_repository.dart';
import 'package:scamlens/features/threat_report/domain/usecases/upload_threat_report_evidence_usecase.dart';

const _jpeg = [0xff, 0xd8, 0xff, 0xe0];
const _png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

// Complete 1x1 images.
const _jpegImage =
    '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoM'
    'DAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsN'
    'FBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAAR'
    'CAABAAEDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAA'
    'AgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkK'
    'FhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWG'
    'h4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl'
    '5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREA'
    'AgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYk'
    'NOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOE'
    'hYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk'
    '5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD8qqKKKAP/2Q==';
const _pngImage =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAAXNSR0IArs4c6QAAAARnQU1B'
    'AACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAALSURBVBhXY2AAAgAABQABqtXIUQAA'
    'AABJRU5ErkJggg==';

void main() {
  late _FakeRepository repository;
  late UploadThreatReportEvidenceUseCase upload;

  setUp(() {
    repository = _FakeRepository();
    upload = UploadThreatReportEvidenceUseCase(repository: repository);
  });

  for (final (mimeType, image) in [
    ('image/jpeg', _jpegImage),
    ('image/png', _pngImage),
  ]) {
    test('accepts a valid $mimeType and returns the repository path', () async {
      final bytes = base64Decode(image);

      expect(
        await upload(bytes: bytes, mimeType: mimeType),
        _FakeRepository.path,
      );
      expect(repository.uploads.single, (bytes, mimeType));
    });
  }

  test('accepts exactly 5 MiB', () async {
    final bytes = Uint8List(5242880)..setAll(0, _jpeg);

    await upload(bytes: bytes, mimeType: 'image/jpeg');

    expect(repository.uploads.single, (bytes, 'image/jpeg'));
  });

  for (final (name, makeBytes, mimeType, argument)
      in <(String, Uint8List Function(), String, String)>[
        ('an empty file', () => Uint8List(0), 'image/jpeg', 'bytes'),
        (
          'a file over 5 MiB',
          () => Uint8List(5242881)..setAll(0, _jpeg),
          'image/jpeg',
          'bytes',
        ),
        (
          'an unsupported MIME type',
          () => Uint8List.fromList(_jpeg),
          'image/gif',
          'mimeType',
        ),
        (
          'a mismatched signature',
          () => Uint8List.fromList(_png),
          'image/jpeg',
          'bytes',
        ),
        (
          'a truncated signature',
          () => Uint8List.fromList(_png.sublist(0, 7)),
          'image/png',
          'bytes',
        ),
        (
          'a mismatched PNG signature',
          () => Uint8List.fromList([..._png.take(7), 0]),
          'image/png',
          'bytes',
        ),
      ]) {
    test('rejects $name before calling the repository', () async {
      await expectLater(
        upload(bytes: makeBytes(), mimeType: mimeType),
        throwsA(
          isA<ArgumentError>().having((error) => error.name, 'name', argument),
        ),
      );
      expect(repository.uploads, isEmpty);
    });
  }
}

class _FakeRepository implements ThreatReportEvidenceRepository {
  static const path =
      '1d471627-7c96-45f0-a55b-20f25974f442/865caff3-5f53-403c-abac-a9fa26ca0583.jpg';
  final uploads = <(Uint8List, String)>[];

  @override
  Future<String> upload({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    uploads.add((bytes, mimeType));
    return path;
  }
}
