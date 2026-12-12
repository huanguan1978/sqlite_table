import 'package:sqlite_table/sqlite_table.dart';

void main() {
  final dbh = DbHandler.inMemory();
  final (success, message) = dbh.initData(
    initSqls: [
      ...initSqls,
      '''
      CREATE TABLE IF NOT EXISTS example_users (
        id   TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        age  INTEGER NOT NULL
      );
      ''',
    ],
  );

  if (!success) {
    dbh.close();
    throw StateError(message);
  }

  // Route 1: key-value storage.
  final kvStoreRepository = KVStoreRepository(dbh);
  kvStoreRepository.set('user:1001', {'name': 'Alice', 'role': 'admin'});

  print('KV value: ${kvStoreRepository.get('user:1001')}');
  print('KV keys: ${kvStoreRepository.globKeys('user:*')}');

  // Route 2: a typed, multi-column table with business-specific behavior.
  final userRepository = UserRepository(dbh);
  userRepository.save(UserEntity(id: 'u1', name: 'Alice', age: 20));
  userRepository.save(UserEntity(id: 'u2', name: 'Bob', age: 16));

  print('User by ID: ${userRepository.findById('u1')}');
  print('Adult users: ${userRepository.findAdults()}');

  userRepository.dispose();
  kvStoreRepository.dispose();
  dbh.close();
}

class UserEntity extends TableEntity {
  static const cId = 'id';
  static const cName = 'name';
  static const cAge = 'age';

  UserEntity({required this.id, required this.name, required this.age});

  final String id;
  final String name;
  final int age;

  factory UserEntity.fromMap(Map<String, dynamic> map) => UserEntity(
    id: map[cId] as String,
    name: map[cName] as String,
    age: (map[cAge] as num).toInt(),
  );

  @override
  Map<String, dynamic> toMap() => {cId: id, cName: name, cAge: age};

  @override
  String toString() => 'UserEntity(id: $id, name: $name, age: $age)';
}

class UserRepository extends TableRepository<UserEntity> {
  UserRepository(DbHandler dbh)
    : super(
        TableModel<UserEntity>(
          dbh,
          tableName: 'example_users',
          pkColumn: UserEntity.cId,
          fromMap: UserEntity.fromMap,
          toMap: (entity) => entity.toMap(),
        ),
      );

  List<UserEntity> findAdults() {
    return findAll(
      column: UserEntity.cAge,
      value: 18,
      operator: '>=',
      orderBy: '${UserEntity.cAge} ASC',
    );
  }
}
