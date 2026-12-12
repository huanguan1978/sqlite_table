part of '../../sqlite_table.dart';

/// A lightweight, synchronous NoSQL-style Key-Value store backed by SQLite3.
///
/// Extends [TableRepository] to provide familiar NoSQL primitives (`set`, `get`, `del`, `has`, `keys`)
/// while leveraging SQLite3 B-Tree indexing and SQL pattern matching.
///
/// ### Best Practices & Performance Recommendations:
/// - **Standard NoSQL Operations**: Use [set], [get], [del], and [has] for primary key-value access.
/// - **Key Namespacing (Recommended)**: In real-world applications, structure keys with a business
///   prefix (e.g. `'user:1001'`, `'config:theme'`, `'cache:session:abc'`).
/// - **Pattern Matching Selection**:
///   - Prefer [globKeys] for key filtering. Because SQLite stores primary keys in a binary-sorted B-Tree,
///     prefix patterns like `'user:*'` trigger an optimized index range scan ($O(\log N + M)$), yielding
///     the best performance.
///   - Use [likeKeys] for case-insensitive SQL wildcard searches (`%`, `_`).
///   - Use [regexKeys] when complex pattern matching (groups, character classes, anchors) is required.
class KVStoreRepository extends TableRepository<KVStoreEntity> {
  /// Creates a [KVStoreRepository] instance.
  ///
  /// [dbh] is an active [DbHandler] instance.
  /// [tableName] specifies the table name (defaults to `_kvstore_`).
  /// [pkColumn] specifies the primary key column name (defaults to `key`).
  KVStoreRepository(
    DbHandler dbh, {
    String tableName = '_kvstore_',
    String pkColumn = KVStoreEntity.cKey,
  }) : super(
         TableModel<KVStoreEntity>(
           dbh,
           tableName: tableName,
           pkColumn: pkColumn,
           fromMap: KVStoreEntity.fromMap,
           toMap: (e) => e.toMap(),
         ),
       ) {
    _registerRegExpFunction(dbh);
  }

  /// Registers custom `regexp` function in SQLite if not already available.
  static void _registerRegExpFunction(DbHandler dbh) {
    try {
      dbh.rawDb.createFunction(
        functionName: 'regexp',
        argumentCount: const AllowedArgumentCount(2),
        deterministic: true,
        directOnly: false,
        function: (List<Object?> args) {
          final pattern = args[0] as String;
          final value = args[1] as String?;
          if (value == null) return 0;
          return RegExp(pattern).hasMatch(value) ? 1 : 0;
        },
      );
    } catch (_) {
      // Function might already be registered on this database handle.
    }
  }

  // -----------------------------------------------------------------
  // Core NoSQL Operations
  // -----------------------------------------------------------------

  /// Inserts or updates a key-value entry.
  ///
  /// [rawValue] can be any JSON-encodable object (Map, List, String, num, bool, null).
  /// Returns the number of affected rows (typically 1 on success).
  int set(String key, dynamic rawValue) {
    return save(KVStoreEntity(key: key, value: rawValue));
  }

  /// Retrieves the raw JSON-decoded value for the given [key].
  ///
  /// Returns `null` if the key does not exist or if the stored value is null.
  dynamic get(String key) {
    return findById(key)?.value;
  }

  /// Deletes an entry by its [key].
  void del(String key) {
    deleteById(key);
  }

  /// Checks whether an entry exists for the given [key].
  bool has(String key) {
    return existsById(key);
  }

  /// Retrieves all keys stored in the database.
  List<String> keys() {
    final rs = table.dbh.select(
      'SELECT ${table.pkColumn} FROM ${table.tableName}',
    );
    return rs.map((row) => row.columnAt(0) as String).toList();
  }

  /// Retrieves and transforms a value using a custom [mapper] function.
  ///
  /// Supports pattern matching via Dart 3 `if-case` syntax to validate
  /// structure and map into strongly-typed objects.
  ///
  /// ### Example:
  /// ```dart
  /// final user = store.getAs<User>('user:101', (key, value) {
  ///   if (value case {'name': String name, 'age': int age}) {
  ///     return User(name, age);
  ///   }
  ///   return null;
  /// });
  /// ```
  T? getAs<T>(String key, T Function(String key, dynamic value) mapper) {
    final rawValue = get(key);
    if (rawValue == null) return null;
    return mapper(key, rawValue);
  }

  // -----------------------------------------------------------------
  // Key Pattern Matching Enhancements
  // -----------------------------------------------------------------

  /// Retrieves keys matching the given Unix [pattern] using SQLite's `GLOB` operator.
  ///
  /// **Performance note**: This is the recommended search method. When [pattern] begins
  /// with literal text (e.g. `'user:*'`), SQLite utilizes the Primary Key index directly.
  ///
  /// Wildcards:
  /// - `*`: Matches any sequence of zero or more characters.
  /// - `?`: Matches any single character.
  /// - `[...]`: Matches any single character within the brackets.
  ///
  /// ### Examples:
  /// ```dart
  /// // Find all keys with the 'user:' prefix (index-optimized)
  /// final userKeys = store.globKeys('user:*');
  ///
  /// // Find temporary session keys
  /// final tempKeys = store.globKeys('session:*:tmp');
  /// ```
  List<String> globKeys(String pattern) {
    final rs = table.dbh.select(
      'SELECT ${table.pkColumn} FROM ${table.tableName} WHERE ${table.pkColumn} GLOB ?',
      [pattern],
    );
    return rs.map((row) => row.columnAt(0) as String).toList();
  }

  /// Retrieves keys matching the given SQL [pattern] using SQLite's `LIKE` operator.
  ///
  /// Note: `LIKE` is case-insensitive for ASCII characters.
  ///
  /// Wildcards:
  /// - `%`: Matches zero or more characters.
  /// - `_`: Matches a single character.
  ///
  /// ### Examples:
  /// ```dart
  /// // Find all keys containing 'token' (case-insensitive)
  /// final tokenKeys = store.likeKeys('%token%');
  ///
  /// // Find keys starting with 'config_'
  /// final configKeys = store.likeKeys('config_%');
  /// ```
  List<String> likeKeys(String pattern) {
    final rs = table.dbh.select(
      'SELECT ${table.pkColumn} FROM ${table.tableName} WHERE ${table.pkColumn} LIKE ?',
      [pattern],
    );
    return rs.map((row) => row.columnAt(0) as String).toList();
  }

  /// Retrieves keys matching the given regular expression [pattern] using SQLite's `REGEXP` operator.
  ///
  /// Evaluates rows against standard Dart regular expression syntax.
  ///
  /// ### Examples:
  /// ```dart
  /// // Match keys with 4-digit IDs
  /// final userKeys = store.regexKeys(r'^user:\d{4}$');
  ///
  /// // Match multiple environment prefixes
  /// final envKeys = store.regexKeys(r'^(dev|staging|prod)_config');
  /// ```
  List<String> regexKeys(String pattern) {
    final rs = table.dbh.select(
      'SELECT ${table.pkColumn} FROM ${table.tableName} WHERE ${table.pkColumn} REGEXP ?',
      [pattern],
    );
    return rs.map((row) => row.columnAt(0) as String).toList();
  }
}
