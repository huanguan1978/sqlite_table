import 'package:sqlite_table/sqlite_table.dart';
import 'package:test/test.dart';

void main() {
  group('DbHandler Lifecycle and Operations', () {
    late DbHandler dbh;

    setUp(() {
      dbh = DbHandler.inMemory();
      dbh.initData(
        initSqls: [
          ...initSqls,
          'CREATE TABLE IF NOT EXISTS test_users (id TEXT PRIMARY KEY, name TEXT, age INTEGER);',
        ],
      );
    });

    tearDown(() {
      dbh.close();
    });

    test('execute and select operations', () {
      final affected = dbh.execute(
        'INSERT INTO test_users (id, name, age) VALUES (?, ?, ?)',
        ['u1', 'Alice', 30],
      );
      expect(affected, equals(1));
      expect(dbh.updatedRows, equals(1));
      expect(dbh.lastInsertRowId, equals(1));

      final rows = dbh.select('SELECT * FROM test_users WHERE id = ?', ['u1']);
      expect(rows.length, equals(1));
      expect(rows.first['name'], equals('Alice'));
      expect(rows.first['age'], equals(30));
    });

    test('getChain maps each selected column to the matching entity field', () {
      dbh.execute(
        '''
        INSERT INTO _talking_ (
          reqId, reqAt, reqText, reqFiles, reqDatId, reqDat, rspFiles,
          rspDat, rspDatId, rspAt
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          'req-1',
          '2026-01-01T00:00:00Z',
          'request 1',
          '["request-file"]',
          null,
          '{"request":1}',
          '["response-file"]',
          '{"response":1}',
          'rsp-1',
          '2026-01-01T00:00:01Z',
        ],
      );
      dbh.execute(
        '''
        INSERT INTO _talking_ (
          reqId, reqAt, reqText, reqFiles, reqDatId, reqDat, rspFiles,
          rspDat, rspDatId, rspAt
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          'req-2',
          '2026-01-01T00:00:02Z',
          'request 2',
          '["request-file-2"]',
          'rsp-1',
          '{"request":2}',
          '["response-file-2"]',
          '{"response":2}',
          'rsp-2',
          '2026-01-01T00:00:03Z',
        ],
      );

      final chain = TalkingRepository(dbh).getChain('req-1');

      expect(chain, hasLength(2));
      expect(chain[0].reqFiles, equals('["request-file"]'));
      expect(chain[0].reqDat, equals('{"request":1}'));
      expect(chain[0].rspFiles, equals('["response-file"]'));
      expect(chain[0].rspDat, equals('{"response":1}'));
      expect(chain[1].reqFiles, equals('["request-file-2"]'));
      expect(chain[1].reqDat, equals('{"request":2}'));
      expect(chain[1].rspFiles, equals('["response-file-2"]'));
      expect(chain[1].rspDat, equals('{"response":2}'));
    });

    test('prepared statements', () {
      final stmt = dbh.prepare('SELECT name FROM test_users WHERE id = ?');
      dbh.execute('INSERT INTO test_users (id, name, age) VALUES (?, ?, ?)', [
        'u2',
        'Bob',
        25,
      ]);

      final rs = stmt.select(['u2']);
      expect(rs.isNotEmpty, isTrue);
      expect(rs.first['name'], equals('Bob'));
      stmt.close();
    });

    test('transaction commit on success', () {
      dbh.transaction(() {
        dbh.execute('INSERT INTO test_users (id, name, age) VALUES (?, ?, ?)', [
          'u3',
          'Charlie',
          20,
        ]);
        dbh.execute('INSERT INTO test_users (id, name, age) VALUES (?, ?, ?)', [
          'u4',
          'Diana',
          22,
        ]);
      });

      final rows = dbh.select('SELECT COUNT(*) as cnt FROM test_users');
      expect(rows.first['cnt'], equals(2));
    });

    test('transaction rollback on failure', () {
      expect(() {
        dbh.transaction(() {
          dbh.execute(
            'INSERT INTO test_users (id, name, age) VALUES (?, ?, ?)',
            ['u5', 'Evan', 40],
          );
          throw Exception('Intentional failure');
        });
      }, throwsException);

      final rows = dbh.select('SELECT * FROM test_users WHERE id = ?', ['u5']);
      expect(rows.isEmpty, isTrue);
    });

    test('close marks handle as closed', () {
      expect(dbh.isClosed, isFalse);
      dbh.close();
      expect(dbh.isClosed, isTrue);
    });
  });

  group('TableModel & TableRepository refactored operations', () {
    late DbHandler dbh;
    late TableModel<_TestUser> model;

    setUp(() {
      dbh = DbHandler.inMemory();
      dbh.execute(
        'CREATE TABLE test_users (id TEXT PRIMARY KEY, name TEXT, age INTEGER, deleted_at TEXT);',
      );
      model = TableModel<_TestUser>(
        dbh,
        tableName: 'test_users',
        pkColumn: 'id',
        fromMap: _TestUser.fromMap,
        toMap: (u) => u.toMap(),
      );

      model.upsert(_TestUser(id: 'u1', name: 'Alice', age: 20));
      model.upsert(_TestUser(id: 'u2', name: 'Bob', age: 30));
      model.upsert(_TestUser(id: 'u3', name: 'Charlie', age: 25));
      model.upsert(_TestUser(id: 'u4', name: 'Alice', age: 35));
    });

    tearDown(() {
      model.dispose();
      dbh.close();
    });

    test('findOne with default and custom operator and orderBy', () {
      // Default '='
      final u = model.findOne('name', 'Bob');
      expect(u?.id, equals('u2'));
      expect(u?.age, equals(30));

      // With orderBy
      final oldestAlice = model.findOne('name', 'Alice', orderBy: 'age DESC');
      expect(oldestAlice?.id, equals('u4'));
      expect(oldestAlice?.age, equals(35));

      final youngestAlice = model.findOne('name', 'Alice', orderBy: 'age ASC');
      expect(youngestAlice?.id, equals('u1'));
      expect(youngestAlice?.age, equals(20));

      // Custom operator
      final firstOver25 = model.findOne(
        'age',
        25,
        operator: '>',
        orderBy: 'age ASC',
      );
      expect(firstOver25?.id, equals('u2'));
      expect(firstOver25?.age, equals(30));

      // Not found
      expect(model.findOne('name', 'NonExistent'), isNull);
    });

    test('findOne supports NULL and NOT NULL conditions', () {
      dbh.execute('UPDATE test_users SET deleted_at = ? WHERE id = ?', [
        '2026-01-01',
        'u2',
      ]);

      expect(
        model
            .findOne(
              'deleted_at',
              null,
              nullCondition: NullCondition.isNotNull,
              operator: 'INVALID_OP',
            )
            ?.id,
        'u2',
      );
      expect(
        model
            .findOne('deleted_at', null, nullCondition: NullCondition.isNull)
            ?.id,
        'u1',
      );
      expect(
        () => model.findOne('deleted_at', null),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('findById delegates to findOne with pkColumn', () {
      final u = model.findById('u3');
      expect(u?.name, equals('Charlie'));
      expect(model.findById('u999'), isNull);
    });

    test(
      'findAll supports full-table, filter, operator, orderBy, limit and offset',
      () {
        // Full table
        final all = model.findAll(orderBy: 'age ASC');
        expect(all.map((u) => u.id).toList(), equals(['u1', 'u3', 'u2', 'u4']));

        // Filter with column and value
        final alices = model.findAll(
          column: 'name',
          value: 'Alice',
          orderBy: 'age DESC',
        );
        expect(alices.map((u) => u.id).toList(), equals(['u4', 'u1']));

        // Filter with operator
        final over20 = model.findAll(
          column: 'age',
          value: 20,
          operator: '>',
          orderBy: 'age ASC',
        );
        expect(over20.map((u) => u.id).toList(), equals(['u3', 'u2', 'u4']));

        // Limit and offset
        final paged = model.findAll(orderBy: 'age ASC', limit: 2, offset: 1);
        expect(paged.map((u) => u.id).toList(), equals(['u3', 'u2']));
      },
    );

    test('findAll supports NULL and NOT NULL conditions', () {
      dbh.execute('UPDATE test_users SET deleted_at = ? WHERE id = ?', [
        '2026-01-01',
        'u2',
      ]);

      final missingDates = model.findAll(
        column: 'deleted_at',
        nullCondition: NullCondition.isNull,
        value: 'ignored',
        operator: 'INVALID_OP',
      );
      expect(missingDates.map((u) => u.id).toList(), ['u1', 'u3', 'u4']);

      final datedRows = model.findAll(
        column: 'deleted_at',
        nullCondition: NullCondition.isNotNull,
      );
      expect(datedRows.map((u) => u.id).toList(), ['u2']);

      expect(model.findAll(nullCondition: NullCondition.isNull), hasLength(4));
    });

    test(
      'findIn retrieves records matching collection with optional orderBy',
      () {
        final items = model.findIn('id', [
          'u3',
          'u1',
          'u4',
        ], orderBy: 'age DESC');
        expect(items.map((u) => u.id).toList(), equals(['u4', 'u3', 'u1']));
      },
    );

    test('findIds retrieves primary key list for custom query', () {
      final ids = model.findIds(
        where: 'age >= ?',
        args: [25],
        orderBy: 'age DESC',
      );
      expect(ids, equals(['u4', 'u2', 'u3']));

      final pagedIds = model.findIds(
        where: 'age >= ?',
        args: [25],
        orderBy: 'age ASC',
        limit: 2,
      );
      expect(pagedIds, equals(['u3', 'u2']));
    });

    test('findWhere retrieves entities for compound custom query', () {
      final users = model.findWhere(
        where: 'age >= ? AND (name = ? OR name = ?)',
        args: [25, 'Alice', 'Bob'],
        orderBy: 'age DESC',
      );
      expect(users.map((u) => u.id).toList(), equals(['u4', 'u2']));

      final pagedUsers = model.findWhere(
        where: 'age >= ?',
        args: [20],
        orderBy: 'age ASC',
        limit: 2,
        offset: 1,
      );
      expect(pagedUsers.map((u) => u.id).toList(), equals(['u3', 'u2']));
    });

    test('exists and existsById with operator support', () {
      expect(model.exists('name', 'Bob'), isTrue);
      expect(model.exists('name', 'Ghost'), isFalse);
      expect(model.exists('age', 30, operator: '>='), isTrue);
      expect(model.exists('age', 40, operator: '>'), isFalse);

      expect(model.existsById('u1'), isTrue);
      expect(model.existsById('u999'), isFalse);
    });

    test('exists supports NULL and NOT NULL conditions', () {
      dbh.execute('UPDATE test_users SET deleted_at = ? WHERE id = ?', [
        '2026-01-01',
        'u2',
      ]);

      expect(
        model.exists(
          'deleted_at',
          null,
          nullCondition: NullCondition.isNull,
          operator: 'INVALID_OP',
        ),
        isTrue,
      );
      expect(
        model.exists(
          'deleted_at',
          null,
          nullCondition: NullCondition.isNotNull,
        ),
        isTrue,
      );
      expect(() => model.exists('deleted_at', null), throwsArgumentError);
    });

    test('deleteAll deletes selectively or completely', () {
      // Selective deletion
      final deletedAlice = model.deleteAll(column: 'name', value: 'Alice');
      expect(deletedAlice, equals(2));
      expect(model.findAll().length, equals(2));

      // With operator
      final deletedOver25 = model.deleteAll(
        column: 'age',
        value: 25,
        operator: '>=',
      );
      expect(deletedOver25, equals(2));
      expect(model.findAll(), isEmpty);

      // Total deletion when arguments omitted
      model.upsert(_TestUser(id: 'new1', name: 'N1', age: 10));
      model.upsert(_TestUser(id: 'new2', name: 'N2', age: 20));
      expect(model.findAll().length, equals(2));

      final deletedAll = model.deleteAll();
      expect(deletedAll, equals(2));
      expect(model.findAll(), isEmpty);
    });

    test('deleteAll supports NULL and NOT NULL conditions', () {
      dbh.execute('UPDATE test_users SET deleted_at = ? WHERE id = ?', [
        '2026-01-01',
        'u2',
      ]);

      expect(
        model.deleteAll(
          column: 'deleted_at',
          value: 'ignored',
          operator: 'INVALID_OP',
          nullCondition: NullCondition.isNotNull,
        ),
        1,
      );
      expect(model.findAll().map((u) => u.id).toList(), ['u1', 'u3', 'u4']);

      expect(
        model.deleteAll(
          column: 'deleted_at',
          nullCondition: NullCondition.isNull,
        ),
        3,
      );
      expect(model.findAll(), isEmpty);
      expect(
        () => model.deleteAll(column: 'deleted_at'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('TableRepository forwards NULL and NOT NULL conditions', () {
      dbh.execute('UPDATE test_users SET deleted_at = ? WHERE id = ?', [
        '2026-01-01',
        'u2',
      ]);
      final repository = _TestUserRepository(model);

      expect(
        repository.exists(
          'deleted_at',
          null,
          nullCondition: NullCondition.isNull,
        ),
        isTrue,
      );
      expect(
        repository
            .findOne('deleted_at', null, nullCondition: NullCondition.isNotNull)
            ?.id,
        'u2',
      );
      expect(
        repository.deleteAll(
          column: 'deleted_at',
          nullCondition: NullCondition.isNull,
        ),
        3,
      );
    });

    test('TableRepository forwards findWhere compound query', () {
      final repository = _TestUserRepository(model);
      final users = repository.findWhere(
        where: 'age >= ? AND (name = ? OR name = ?)',
        args: [25, 'Alice', 'Bob'],
        orderBy: 'age DESC',
        limit: 1,
      );

      expect(users.map((user) => user.id).toList(), ['u4']);
    });

    test(
      'insertReturning returns requested columns for a text primary key',
      () {
        final repository = _TestUserRepository(model);
        final result = repository.insertReturning(
          _TestUser(id: 'generated-text', name: 'Returning', age: 42),
          returning: ['id', 'name'],
        );

        expect(result, {'id': 'generated-text', 'name': 'Returning'});
      },
    );

    test(
      'insertId defaults to the primary key and returns null when ignored',
      () {
        final insertedId = model.insertId(
          _TestUser(id: 'returned-id', name: 'Returning', age: 42),
        );
        final ignoredId = model.insertId(
          _TestUser(id: 'returned-id', name: 'Ignored', age: 43),
          conflict: UpsertMode.ignore,
        );

        expect(insertedId, 'returned-id');
        expect(ignoredId, isNull);
      },
    );

    test('insertId supports an auto-generated integer primary key', () {
      dbh.execute(
        'CREATE TABLE generated_users '
        '(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)',
      );
      final generatedModel = TableModel<_GeneratedUser>(
        dbh,
        tableName: 'generated_users',
        fromMap: _GeneratedUser.fromMap,
        toMap: (user) => user.toMap(),
      );

      try {
        expect(generatedModel.insertId(_GeneratedUser(name: 'First')), 1);
        expect(generatedModel.insertId(_GeneratedUser(name: 'Second')), 2);
      } finally {
        generatedModel.dispose();
      }
    });

    test('insertReturning defaults to all columns', () {
      expect(
        model.insertReturning(
          _TestUser(id: 'default', name: 'Default', age: 1),
        ),
        {'id': 'default', 'name': 'Default', 'age': 1, 'deleted_at': null},
      );
      expect(
        model.insertReturning(
          _TestUser(id: 'null', name: 'Null', age: 2),
          returning: null,
        ),
        {'id': 'null', 'name': 'Null', 'age': 2, 'deleted_at': null},
      );
    });

    test('empty returning list returns all columns through the repository', () {
      final repository = _TestUserRepository(model);
      expect(
        repository.insertReturning(
          _TestUser(id: 'all', name: 'All', age: 3),
          returning: [],
        ),
        {'id': 'all', 'name': 'All', 'age': 3, 'deleted_at': null},
      );
      expect(
        repository.insertReturning(
          _TestUser(id: 'all', name: 'Ignored', age: 4),
          returning: [],
          conflict: UpsertMode.ignore,
        ),
        isNull,
      );
    });

    test('insertReturning trims names and discards blank entries', () {
      expect(
        model.insertReturning(
          _TestUser(id: 'trimmed', name: 'Trimmed', age: 10),
          returning: ['', ' id ', '  ', ' name\t'],
        ),
        {'id': 'trimmed', 'name': 'Trimmed'},
      );
    });

    test('insertReturning returns all columns when all entries are blank', () {
      expect(
        model.insertReturning(
          _TestUser(id: 'blank', name: 'Blank', age: 11),
          returning: ['', '  ', '\t'],
        ),
        {'id': 'blank', 'name': 'Blank', 'age': 11, 'deleted_at': null},
      );
    });

    test('operator validation rejects unsafe / invalid operators', () {
      expect(
        () => model.findOne('name', 'Alice', operator: 'DROP TABLE; --'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => model.findAll(
          column: 'name',
          value: 'Alice',
          operator: 'INVALID_OP',
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => model.exists('name', 'Alice', operator: 'UNION SELECT'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () =>
            model.deleteAll(column: 'name', value: 'Alice', operator: 'OR 1=1'),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}

class _TestUser extends TableEntity {
  final String id;
  final String name;
  final int age;

  _TestUser({required this.id, required this.name, required this.age});

  factory _TestUser.fromMap(Map<String, dynamic> map) => _TestUser(
    id: map['id'] as String,
    name: map['name'] as String,
    age: (map['age'] as num).toInt(),
  );

  @override
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'age': age};
}

class _TestUserRepository extends TableRepository<_TestUser> {
  _TestUserRepository(super.table);
}

class _GeneratedUser extends TableEntity {
  final int? id;
  final String name;

  _GeneratedUser({this.id, required this.name});

  factory _GeneratedUser.fromMap(Map<String, dynamic> map) => _GeneratedUser(
    id: (map['id'] as num).toInt(),
    name: map['name'] as String,
  );

  @override
  Map<String, dynamic> toMap() => {'name': name};
}
