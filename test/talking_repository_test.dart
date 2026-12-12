import 'package:sqlite_table/sqlite_table.dart';
import 'package:test/test.dart';

void main() {
  late DbHandler dbh;
  late TalkingRepository repository;

  void save(
    String id,
    String reqAt, {
    String? reqDatId,
    String? rspDat,
    String? rspDatId,
    String? rspAt,
    String? rspTask,
  }) {
    repository.save(
      TalkingEntity(
        reqId: id,
        reqAt: reqAt,
        reqDat: '{}',
        reqDatId: reqDatId,
        rspDat: rspDat,
        rspDatId: rspDatId,
        rspAt: rspAt,
        rspTask: rspTask,
      ),
    );
  }

  List<String> ids(List<TalkingEntity> records) =>
      records.map((record) => record.reqId).toList();

  setUp(() {
    dbh = DbHandler.inMemory();
    final (success, message) = dbh.initData(initSqls: initSqls);
    if (!success) throw StateError(message);
    repository = TalkingRepository(dbh);
  });

  tearDown(() {
    repository.dispose();
    dbh.close();
  });

  test('matches existing root and preset queries, including overlap', () {
    save('manual', '2026-01-05T00:00:00', rspDat: '{}', rspAt: 'x');
    save(
      'scheduled',
      '2026-01-04T00:00:00',
      reqDatId: '',
      rspDat: '{}',
      rspAt: 'x',
      rspTask: 'task',
    );
    save('overlap', '2026-01-03T00:00:00', rspAt: 'x');
    save('preset', '2026-01-02T00:00:00', reqDatId: 'previous');
    save(
      'child',
      '2026-01-01T00:00:00',
      reqDatId: 'previous',
      rspDat: '{}',
      rspAt: 'x',
    );

    expect(
      ids(repository.findTopLevelRecords(recordType: TalkingRecordType.dialog)),
      ['manual', 'scheduled', 'overlap'],
    );
    expect(
      ids(
        repository.findTopLevelRecords(
          recordType: TalkingRecordType.dialog,
          sourceType: TalkingSourceType.manual,
        ),
      ),
      ['manual', 'overlap'],
    );
    expect(
      ids(
        repository.findTopLevelRecords(
          recordType: TalkingRecordType.dialog,
          sourceType: TalkingSourceType.scheduled,
        ),
      ),
      ['scheduled'],
    );
    expect(
      ids(
        repository.findTopLevelRecords(
          recordType: TalkingRecordType.preset,
          sourceType: TalkingSourceType.scheduled,
        ),
      ),
      ['overlap', 'preset'],
    );
    expect(
      ids(
        repository.findTopLevelRecords(sourceType: TalkingSourceType.scheduled),
      ),
      ['scheduled', 'overlap', 'preset'],
    );
    expect(ids(repository.findTopLevelRecords(limit: 1)), ['manual']);
    expect(repository.findTopLevelRecords(limit: 0), isEmpty);
    expect(
      () => repository.findTopLevelRecords(limit: -1),
      throwsArgumentError,
    );
  });

  test('time filters compare instants and apply limit after filtering', () {
    final cutoff = DateTime.utc(2026, 1, 2, 12);
    final localCutoff = cutoff.toLocal().toIso8601String();
    save('local', localCutoff, rspDat: '{}', rspAt: 'x');
    save('offset', '2026-01-02T14:00:00+02:00', rspDat: '{}', rspAt: 'x');
    save('old', '2026-01-02T11:59:59Z', rspDat: '{}', rspAt: 'x');
    save('new', '2026-01-02T12:00:01Z', rspDat: '{}', rspAt: 'x');
    save(
      'lexically-late-old',
      '2026-01-02T20:00:00+10:00',
      rspDat: '{}',
      rspAt: 'x',
    );

    final since = ids(
      repository.findTopLevelRecords(
        recordType: TalkingRecordType.dialog,
        timeFilter: TalkingTimeFilter.since(cutoff),
      ),
    );
    expect(since, containsAll(['local', 'offset', 'new']));
    expect(since, isNot(contains('old')));
    expect(since, isNot(contains('lexically-late-old')));
    expect(
      ids(
        repository.findTopLevelRecords(
          recordType: TalkingRecordType.dialog,
          timeFilter: TalkingTimeFilter.before(cutoff),
        ),
      ),
      containsAll(['old', 'lexically-late-old']),
    );
    expect(
      ids(
        repository.findTopLevelRecords(
          recordType: TalkingRecordType.dialog,
          timeFilter: TalkingTimeFilter.since(cutoff),
          limit: 1,
        ),
      ),
      [since.first],
    );
  });

  test('invalid timestamps fail explicitly for time-filtered queries', () {
    save('bad', 'not-a-date', rspDat: '{}', rspAt: 'x');
    expect(
      () => repository.findTopLevelRecords(
        timeFilter: TalkingTimeFilter.before(DateTime.now()),
      ),
      throwsFormatException,
    );
    expect(repository.findTopLevelRecords(), hasLength(1));
  });

  test('deletes only requested chains and supports an outer transaction', () {
    save('old-root', '2026-01-01', rspDat: '{}', rspDatId: 'r1', rspAt: 'x');
    save('old-child', '2026-01-02', reqDatId: 'r1', rspDat: '{}', rspAt: 'x');
    save('other-root', '2026-01-03', rspDat: '{}', rspAt: 'x');
    save('preset', '2026-01-04');

    dbh.transaction(() {
      repository.deleteChains(['old-root', 'missing', 'old-root']);
      expect(repository.findById('old-root'), isNull);
      expect(repository.findById('old-child'), isNull);
    });
    expect(repository.findById('other-root'), isNotNull);
    expect(repository.findById('preset'), isNotNull);
    repository.deleteChains([]);
  });

  test('expired roots delete entire chains while preserving recent roots', () {
    final cutoff = DateTime.utc(2026, 1, 2);
    save(
      'expired-root',
      '2026-01-01T00:00:00Z',
      rspDat: '{}',
      rspDatId: 'old-response',
      rspAt: 'x',
    );
    save(
      'recent-child',
      '2026-01-03T00:00:00Z',
      reqDatId: 'old-response',
      rspDat: '{}',
      rspAt: 'x',
    );
    save('boundary-root', '2026-01-02T00:00:00Z', rspDat: '{}', rspAt: 'x');
    save('preset', '2026-01-01T00:00:00Z');

    final expired = repository.findTopLevelRecords(
      recordType: TalkingRecordType.dialog,
      timeFilter: TalkingTimeFilter.before(cutoff),
    );
    expect(ids(expired), ['expired-root']);
    repository.deleteChains(expired.map((record) => record.reqId));

    expect(repository.findById('expired-root'), isNull);
    expect(repository.findById('recent-child'), isNull);
    expect(repository.findById('boundary-root'), isNotNull);
    expect(repository.findById('preset'), isNotNull);
  });

  test('rolls back the entire batch if a chain deletion fails', () {
    save('first', '2026-01-01', rspDat: '{}', rspAt: 'x');
    save('second', '2026-01-02', rspDat: '{}', rspAt: 'x');
    dbh.execute('''
      CREATE TRIGGER prevent_second BEFORE DELETE ON _talking_
      WHEN OLD.reqId = 'second'
      BEGIN SELECT RAISE(ABORT, 'blocked'); END
    ''');

    expect(
      () => repository.deleteChains(['first', 'second']),
      throwsA(isA<Exception>()),
    );
    expect(repository.findById('first'), isNotNull);
    expect(repository.findById('second'), isNotNull);
  });
}
