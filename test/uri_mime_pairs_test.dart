import 'package:sqlite_table/sqlite_table.dart';
import 'package:test/test.dart';

void main() {
  group('UriMimePairs Tests', () {
    test('create, addPair and iterate records', () {
      final pairs = UriMimePairs.empty();
      pairs.addPair('file:///tmp/a.png', 'image/png');
      pairs.add(('https://example.com/b.pdf', 'application/pdf'));

      expect(pairs.length, 2);
      expect(pairs[0].$1, 'file:///tmp/a.png');
      expect(pairs[0].$2, 'image/png');

      final (uri, mime) = pairs[1];
      expect(uri, 'https://example.com/b.pdf');
      expect(mime, 'application/pdf');
    });

    test('toJsonString and fromJsonString with Map format', () {
      final pairs = UriMimePairs.empty();
      pairs.addPair('file:///tmp/a.png', 'image/png');
      pairs.addPair('file:///tmp/b.txt', 'text/plain');

      final jsonStr = pairs.toJsonString();
      final restored = UriMimePairs.fromJsonString(jsonStr);

      expect(restored.length, 2);
      expect(restored[0], ('file:///tmp/a.png', 'image/png'));
      expect(restored[1], ('file:///tmp/b.txt', 'text/plain'));
    });

    test('fromJsonString compatibility with List tuple format', () {
      const listJson = '[["file:///a.png", "image/png"], ["http://b.pdf", "application/pdf"]]';
      final restored = UriMimePairs.fromJsonString(listJson);

      expect(restored.length, 2);
      expect(restored[0], ('file:///a.png', 'image/png'));
      expect(restored[1], ('http://b.pdf', 'application/pdf'));
    });

    test('fromJsonString handles null or invalid safely', () {
      expect(UriMimePairs.fromJsonString(null).isEmpty, isTrue);
      expect(UriMimePairs.fromJsonString('').isEmpty, isTrue);
      expect(UriMimePairs.fromJsonString('   ').isEmpty, isTrue);
      expect(UriMimePairs.fromJsonString('invalid json {').isEmpty, isTrue);
    });

    test('interop with TalkingEntity fields', () {
      final pairs = UriMimePairs.empty();
      pairs.addPair('file:///image.jpg', 'image/jpeg');

      final entity = TalkingEntity(
        reqId: 'test_req',
        reqAt: '2026-10-17T12:00:00Z',
        reqDat: '{}',
        reqFiles: pairs.toJsonString(),
      );

      final decodedReqFiles = UriMimePairs.fromJsonString(entity.reqFiles);
      expect(decodedReqFiles.length, 1);
      expect(decodedReqFiles.first, ('file:///image.jpg', 'image/jpeg'));

      final rspPairs = UriMimePairs.empty();
      rspPairs.addPair('file:///resp.pdf', 'application/pdf');
      entity.rspFiles = rspPairs.toJsonString();

      final decodedRspFiles = UriMimePairs.fromJsonString(entity.rspFiles);
      expect(decodedRspFiles.length, 1);
      expect(decodedRspFiles.first, ('file:///resp.pdf', 'application/pdf'));
    });
  });
}
