import 'package:sqlite_table/sqlite_table.dart';
import 'package:test/test.dart';

UploadedEntity _uploaded({
  required String name,
  required String expirationTime,
  String state = 'ACTIVE',
  String? error,
}) => UploadedEntity(
  name: name,
  displayName: 'Example file',
  mimeType: 'text/plain',
  sizeBytes: 12,
  createTime: '2026-01-01T00:00:00.000Z',
  updateTime: '2026-01-01T00:00:00.000Z',
  expirationTime: expirationTime,
  sha256Hash: 'YWJj',
  uri: 'https://example.test/files/$name',
  downloadUri: null,
  state: state,
  source: 'UPLOADED',
  error: error,
  videoMetadata: null,
  localUri: 'file:///tmp/$name.txt',
  localKind: 'trialonly',
);

void main() {
  late DbHandler dbh;
  late UploadedRepository repository;

  setUp(() {
    dbh = DbHandler.inMemory();
    dbh.initData(initSqls: initSqls);
    repository = UploadedRepository(dbh);
  });

  tearDown(() {
    repository.dispose();
    dbh.close();
  });

  test('maps all uploaded fields through the TableRepository', () {
    final entity = _uploaded(
      name: 'files/example',
      expirationTime: '2026-01-03T00:00:00.000Z',
    );

    expect(repository.save(entity), equals(1));
    final result = repository.findById(entity.name);

    expect(result?.toMap(), equals(entity.toMap()));
  });

  test('finds and deletes records at or before the expiration cutoff', () {
    repository.save(
      _uploaded(
        name: 'files/expired',
        expirationTime: '2026-01-01T00:00:00.000Z',
      ),
    );
    repository.save(
      _uploaded(
        name: 'files/current',
        expirationTime: '2026-01-02T00:00:00.000Z',
      ),
    );
    repository.save(
      _uploaded(
        name: 'files/future',
        expirationTime: '2026-01-03T00:00:00.000Z',
      ),
    );

    final expired = repository.findExpired(
      before: DateTime.parse('2026-01-02T00:00:00Z'),
    );
    expect(
      expired.map((entity) => entity.name),
      orderedEquals(['files/expired', 'files/current']),
    );
    expect(
      repository.deleteExpired(before: DateTime.parse('2026-01-02T00:00:00Z')),
      equals(2),
    );
    expect(repository.findById('files/future'), isNotNull);
  });

  test('finds and deletes FAILED or explicitly errored records', () {
    repository.save(
      _uploaded(
        name: 'files/failed',
        expirationTime: '2026-01-03T00:00:00.000Z',
        state: 'FAILED',
      ),
    );
    repository.save(
      _uploaded(
        name: 'files/error',
        expirationTime: '2026-01-03T00:00:00.000Z',
        error: '{"code":500}',
      ),
    );
    repository.save(
      _uploaded(
        name: 'files/active',
        expirationTime: '2026-01-03T00:00:00.000Z',
      ),
    );

    expect(
      repository.findErrors().map((entity) => entity.name),
      containsAll(['files/failed', 'files/error']),
    );
    expect(repository.findErrors(), hasLength(2));
    expect(repository.deleteErrors(), equals(2));
    expect(repository.findById('files/active'), isNotNull);
  });
}
