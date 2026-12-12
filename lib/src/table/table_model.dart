part of '../../sqlite_table.dart';

enum UpsertMode { replace, ignore, abort }

enum NullCondition { isNull, isNotNull }

/// A minimalist, low-level helper for basic CRUD and data operations on a single SQLite table.
///
/// This class focuses strictly on essential single-table operations without business-specific
/// logic or multi-table relations (complex queries like recursive CTEs should reside in
/// dedicated repositories).
///
/// ### Design Principles & Recommended Usage:
///
/// 1. **Prepared-Statement Caching**:
///    - When the real workload repeatedly executes the same SQL shape, prefer
///      these cached methods where they fit: [exists], [existsById], [findOne],
///      [findById], [deleteById], and [upsert] (also used by [insertOrReplace]).
///      [deleteAll] uses the cache when called with a filter column and condition;
///      deleting all rows without a condition executes directly.
///    - Repeated calls reuse prepared statements while bound values change. This
///      can reduce statement preparation overhead; it does not replace choosing
///      the method that best matches the query or measuring the actual workload.
///
/// 2. **Flexible Filter Queries ("ID Selection + On-Demand Processing" Pattern)**:
///    - For arbitrary or complex query filters, use [findIds] to retrieve only the matching primary keys:
///      ```dart
///      final ids = model.findIds(
///        where: 'status = ? AND score > ?',
///        args: ['active', 80],
///      );
///      ```
///    - **Memory & Performance Rationale**: When tables contain heavy fields such as `BLOB`, `JSON`,
///      or large text payloads, eagerly loading full rows and deserializing them into entities can cause
///      severe memory pressure and high CPU serialization overhead. Retrieving lightweight ID lists first
///      allows callers to stream records one-by-one ([findById]) or in controlled small batches ([findIn]),
///      preventing memory bloat and improving application responsiveness.
///    - The resulting ID list can also be forwarded directly to batch mutations (e.g., [deleteIn]),
///      or callers can iterate over raw [Row] instances and deserialize on demand using [fromMap].
///
/// 3. **Batch Collection Operations**:
///    - Provides [findIn] and [deleteIn] for collection-based operations without internal chunking.
///    - Dynamic queries are executed directly without error suppression, allowing any underlying
///      database exceptions to bubble up to the caller immediately.
///
/// 4. **Resource Management**:
///    - When the model instance is no longer needed (or the database connection is closing),
///      call [dispose] to cleanly release all cached prepared statements.
class TableModel<T extends TableEntity> {
  // -----------------------------------------------------------------
  // Core members
  // -----------------------------------------------------------------
  final DbHandler dbh;
  final String tableName;
  final String pkColumn;
  final T Function(Map<String, dynamic> map) _fromMap;
  final Map<String, dynamic> Function(T entity) _toMap;

  /// Exposes the map-to-entity converter for external customized queries.
  T Function(Map<String, dynamic> map) get fromMap => _fromMap;

  /// Exposes the entity-to-map converter.
  Map<String, dynamic> Function(T entity) get toMap => _toMap;

  // -----------------------------------------------------------------
  // Prepared statement caches for SELECT/DELETE on unique columns
  // -----------------------------------------------------------------
  final Map<String, PreparedStatement> _selectExistCache = {};
  final Map<String, PreparedStatement> _selectFindCache = {};
  final Map<String, PreparedStatement> _deleteCache = {};

  // -----------------------------------------------------------------
  // Prepared statements for INSERT with different conflict algorithms
  // -----------------------------------------------------------------
  final Map<UpsertMode, PreparedStatement> _insertStmts = {};

  // -----------------------------------------------------------------
  // Prepared statement for primary‑key DELETE (created eagerly)
  // -----------------------------------------------------------------
  late final PreparedStatement _delByIdStmt;

  // -----------------------------------------------------------------
  // Operator validation whitelist
  // -----------------------------------------------------------------
  static const Set<String> _allowedOps = {
    '=',
    '!=',
    '<>',
    '>',
    '<',
    '>=',
    '<=',
    'LIKE',
    'NOT LIKE',
    'IS',
    'IS NOT',
    'GLOB',
    'MATCH',
    'REGEXP',
  };

  /// Normalizes and validates the SQL comparison operator against a whitelist.
  static String _validateOperator(String operator) {
    final normalized = operator
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .toUpperCase();
    if (!_allowedOps.contains(normalized)) {
      throw ArgumentError.value(
        operator,
        'operator',
        'Unsupported or unsafe SQL operator. Allowed operators: ${_allowedOps.join(', ')}',
      );
    }
    return normalized;
  }

  static String _nullConditionSql(NullCondition condition) =>
      switch (condition) {
        NullCondition.isNull => 'IS NULL',
        NullCondition.isNotNull => 'IS NOT NULL',
      };

  // -----------------------------------------------------------------
  // Constructor – stores mapping functions and prepares the PK delete stmt
  // -----------------------------------------------------------------
  TableModel(
    this.dbh, {
    required this.tableName,
    this.pkColumn = 'id',
    required T Function(Map<String, dynamic> map) fromMap,
    required Map<String, dynamic> Function(T entity) toMap,
  }) : _fromMap = fromMap,
       _toMap = toMap {
    // Prepare the delete‑by‑id statement using the configured primary‑key column.
    _delByIdStmt = dbh.prepare('DELETE FROM $tableName WHERE $pkColumn = ?');
  }

  // -----------------------------------------------------------------
  // Single-column & Key-based cached operations
  // -----------------------------------------------------------------
  /// Returns whether any row matches the condition on [column].
  ///
  /// By default, [value] is compared using [operator]. To test for SQL `NULL`,
  /// provide [nullCondition] and pass `null` for [value]; the null condition
  /// takes precedence, and [operator] is ignored. A null [value] without a
  /// [nullCondition] throws [ArgumentError].
  ///
  /// Example:
  /// ```dart
  /// final isActive = model.exists('status', 'active');
  /// final isAdult = model.exists('age', 18, operator: '>=');
  /// final hasNoDeletionDate = model.exists(
  ///   'deleted_at',
  ///   null,
  ///   nullCondition: NullCondition.isNull,
  /// );
  /// final hasDeletionDate = model.exists(
  ///   'deleted_at',
  ///   null,
  ///   nullCondition: NullCondition.isNotNull,
  /// );
  /// ```
  bool exists(
    String column,
    Object? value, {
    String operator = '=',
    NullCondition? nullCondition,
  }) {
    if (nullCondition == null && value == null) {
      throw ArgumentError.notNull('value');
    }
    final condition = nullCondition == null
        ? '${_validateOperator(operator)} ?'
        : _nullConditionSql(nullCondition);
    final cacheKey = '$column:$condition';
    final stmt = _selectExistCache.putIfAbsent(
      cacheKey,
      () => dbh.prepare(
        'SELECT 1 FROM $tableName WHERE $column $condition LIMIT 1',
      ),
    );
    final rs = stmt.select(nullCondition == null ? [value] : []);
    return rs.isNotEmpty;
  }

  /// Checks whether a row with the given primary key [pkValue] exists.
  bool existsById(Object pkValue) => exists(pkColumn, pkValue);

  /// Returns the first entity matching [column], or `null` if none matches.
  ///
  /// By default, [value] is compared using [operator]. To test for SQL `NULL`,
  /// provide [nullCondition] and pass `null` for [value]; the null condition
  /// takes precedence, and [operator] is ignored. A null [value] without a
  /// [nullCondition] throws [ArgumentError]. Results are limited to one row;
  /// [orderBy] controls which matching row is returned first. Queries reuse
  /// cached prepared statements.
  ///
  /// Example:
  /// ```dart
  /// final user = model.findOne('email', 'alice@example.com');
  /// final adult = model.findOne('age', 18, operator: '>=');
  /// final deleted = model.findOne(
  ///   'deleted_at',
  ///   null,
  ///   nullCondition: NullCondition.isNotNull,
  ///   orderBy: 'deleted_at DESC',
  /// );
  /// final notDeleted = model.findOne(
  ///   'deleted_at',
  ///   null,
  ///   nullCondition: NullCondition.isNull,
  /// );
  /// ```
  T? findOne(
    String column,
    Object? value, {
    String operator = '=',
    NullCondition? nullCondition,
    String? orderBy,
  }) {
    if (nullCondition == null && value == null) {
      throw ArgumentError.notNull('value');
    }
    final condition = nullCondition == null
        ? '${_validateOperator(operator)} ?'
        : _nullConditionSql(nullCondition);
    final orderClause = (orderBy != null && orderBy.trim().isNotEmpty)
        ? ' ORDER BY ${orderBy.trim()}'
        : '';
    final cacheKey = '$column:$condition:$orderClause';
    final stmt = _selectFindCache.putIfAbsent(
      cacheKey,
      () => dbh.prepare(
        'SELECT * FROM $tableName WHERE $column $condition$orderClause LIMIT 1',
      ),
    );
    final rs = stmt.select(nullCondition == null ? [value] : []);
    return rs.isEmpty ? null : _fromMap(rs.first);
  }

  /// Finds an entity by its primary key [pkValue].
  T? findById(Object pkValue) => findOne(pkColumn, pkValue);

  /// Deletes rows matching the condition and returns the number deleted.
  ///
  /// By default, a non-null [value] is compared using [operator]. To match SQL
  /// `NULL`, provide [nullCondition]; it takes precedence, and [value] and
  /// [operator] are ignored. If [column] is provided without either a non-null
  /// [value] or [nullCondition], an [ArgumentError] is thrown. If [column] is
  /// omitted, all rows are deleted.
  ///
  /// Example:
  /// ```dart
  /// model.deleteAll(column: 'status', value: 'inactive');
  /// model.deleteAll(column: 'age', value: 18, operator: '<');
  /// model.deleteAll(
  ///   column: 'deleted_at',
  ///   value: null,
  ///   operator: 'INVALID_OP', // Ignored when nullCondition is provided.
  ///   nullCondition: NullCondition.isNotNull,
  /// );
  /// model.deleteAll(
  ///   column: 'deleted_at',
  ///   nullCondition: NullCondition.isNull,
  /// );
  /// model.deleteAll(); // Truncates the table
  /// ```
  int deleteAll({
    String? column,
    Object? value,
    String operator = '=',
    NullCondition? nullCondition,
  }) {
    if (column == null) {
      dbh.execute('DELETE FROM $tableName');
      return dbh.updatedRows;
    }

    if (nullCondition != null) {
      final condition = _nullConditionSql(nullCondition);
      final cacheKey = '$column:$condition';
      final stmt = _deleteCache.putIfAbsent(
        cacheKey,
        () => dbh.prepare('DELETE FROM $tableName WHERE $column $condition'),
      );
      stmt.execute();
      return dbh.updatedRows;
    }

    if (value != null) {
      final op = _validateOperator(operator);
      final cacheKey = '$column:$op';
      final stmt = _deleteCache.putIfAbsent(
        cacheKey,
        () => dbh.prepare('DELETE FROM $tableName WHERE $column $op ?'),
      );
      stmt.execute([value]);
      return dbh.updatedRows;
    }

    throw ArgumentError.notNull('value');
  }

  /// Deletes a row by its primary key using the pre-prepared statement.
  ///
  /// Returns the number of affected rows (typically `1` on success, `0` if not found).
  int deleteById(Object pkValue) {
    _delByIdStmt.execute([pkValue]);
    return dbh.updatedRows;
  }

  /// Retrieves rows with optional filtering, ordering, and pagination.
  ///
  /// When [column] and [nullCondition] are provided, the null condition takes
  /// precedence; [value] and [operator] are ignored. Otherwise, a non-null
  /// [value] is compared using [operator]. If [column] is omitted, no filter is
  /// applied.
  ///
  /// Example:
  /// ```dart
  /// final activeUsers = model.findAll(
  ///   column: 'status',
  ///   value: 'active',
  ///   orderBy: 'name ASC',
  ///   limit: 20,
  /// );
  /// final deletedRows = model.findAll(
  ///   column: 'deleted_at',
  ///   nullCondition: NullCondition.isNotNull,
  /// );
  /// final notDeletedRows = model.findAll(
  ///   column: 'deleted_at',
  ///   nullCondition: NullCondition.isNull,
  /// );
  /// ```
  List<T> findAll({
    String? column,
    Object? value,
    String operator = '=',
    NullCondition? nullCondition,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    final sb = StringBuffer('SELECT * FROM $tableName');
    final args = <Object?>[];

    if (column != null) {
      if (nullCondition != null) {
        final condition = _nullConditionSql(nullCondition);
        sb.write(' WHERE $column $condition');
      } else if (value != null) {
        final op = _validateOperator(operator);
        sb.write(' WHERE $column $op ?');
        args.add(value);
      }
    }

    if (orderBy != null && orderBy.trim().isNotEmpty) {
      sb.write(' ORDER BY ${orderBy.trim()}');
    }

    if (limit != null) {
      sb.write(' LIMIT $limit');
      if (offset != null) {
        sb.write(' OFFSET $offset');
      }
    }

    final rs = dbh.select(sb.toString(), args);
    return rs.map(_fromMap).toList();
  }

  /// Convenience helper to insert or replace an entity.
  ///
  /// Equivalent to `upsert(entity, conflict: UpsertMode.replace)`.
  int insertOrReplace(T entity) => upsert(entity, conflict: UpsertMode.replace);

  /// Inserts [entity] and returns the requested columns from the inserted row.
  ///
  /// If [returning] is omitted or empty, returns all columns. Otherwise,
  /// column names are trimmed and blank entries discarded; if none remain,
  /// all columns are returned. The result uses the same map shape as [toMap].
  /// An ignored conflict returns `null`.
  ///
  /// ```dart
  /// final row = model.insertReturning(user);
  /// // Select only the columns needed when rows contain large text or BLOBs.
  /// final fields = model.insertReturning(
  ///   anotherUser,
  ///   returning: ['id', 'created_at'],
  /// );
  /// ```
  ///
  /// Column names in [returning] are inserted into SQL and must be trusted.
  /// This one-off operation is not cached because the returned columns and the
  /// entity's insert columns may vary.
  ///
  /// If no returned data is needed, use [insertOrReplace] or [upsert] instead;
  /// they return the affected-row count and default to [UpsertMode.replace].
  /// Pass [UpsertMode.abort] to [upsert] to match this method's default.
  Map<String, dynamic>? insertReturning(
    T entity, {
    UpsertMode conflict = UpsertMode.abort,
    List<String>? returning,
  }) {
    final columns =
        returning?.map((column) => column.trim()).where((column) => column.isNotEmpty).toList() ??
        [];

    final map = _toMap(entity);
    final cols = map.keys.join(', ');
    final placeholders = List.filled(map.length, '?').join(', ');
    final clause = switch (conflict) {
      UpsertMode.replace => 'INSERT OR REPLACE',
      UpsertMode.ignore => 'INSERT OR IGNORE',
      UpsertMode.abort => 'INSERT',
    };
    final rows = dbh.select(
      '$clause INTO $tableName ($cols) VALUES ($placeholders) '
      'RETURNING ${columns.isEmpty ? '*' : columns.join(', ')}',
      map.values.toList(),
    );
    return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
  }

  /// Inserts [entity] and returns its primary-key value.
  ///
  /// This is a convenience wrapper for [insertReturning]. It returns `null`
  /// when an ignored conflict produces no row.
  /// If the key is not needed, use [insertOrReplace] or [upsert] instead;
  /// see [insertReturning] for their different conflict defaults.
  Object? insertId(T entity, {UpsertMode conflict = UpsertMode.abort}) =>
      insertReturning(entity, conflict: conflict, returning: [pkColumn])?[pkColumn];

  // -----------------------------------------------------------------
  // Batch find & delete
  // -----------------------------------------------------------------
  /// Finds all rows where [column] matches any of the supplied [values].
  ///
  /// Preserves database row order unless [orderBy] is specified.
  /// Returns an empty list if [values] is empty.
  List<T> findIn(String column, List<dynamic> values, {String? orderBy}) {
    if (values.isEmpty) return [];
    final placeholders = List.filled(values.length, '?').join(', ');
    final orderClause = (orderBy != null && orderBy.trim().isNotEmpty)
        ? ' ORDER BY ${orderBy.trim()}'
        : '';
    final rs = dbh.select(
      'SELECT * FROM $tableName WHERE $column IN ($placeholders)$orderClause',
      values,
    );
    return rs.map(_fromMap).toList();
  }

  /// Deletes rows where [column] matches any of the supplied [values].
  ///
  /// Returns the total number of removed rows, or `0` if [values] is empty.
  int deleteIn(String column, List<dynamic> values) {
    if (values.isEmpty) return 0;
    final placeholders = List.filled(values.length, '?').join(', ');
    dbh.execute(
      'DELETE FROM $tableName WHERE $column IN ($placeholders)',
      values,
    );
    return dbh.updatedRows;
  }

  // -----------------------------------------------------------------
  // Retrieve primary‑key values based on an arbitrary WHERE clause
  // -----------------------------------------------------------------
  /// Retrieves a lightweight list of primary keys matching a custom [where] clause.
  ///
  /// Recommended for large tables or heavy payloads (BLOB/JSON) to avoid
  /// upfront entity deserialization overhead.
  ///
  /// Example:
  /// ```dart
  /// final ids = model.findIds(
  ///   where: 'status = ? AND score >= ?',
  ///   args: ['active', 80],
  ///   orderBy: 'score DESC',
  ///   limit: 50,
  /// );
  ///
  /// Find rows where a column is NULL or NOT NULL:
  /// ```dart
  /// final deletedIds = model.findIds(
  ///   where: 'deleted_at IS NOT NULL',
  ///   args: [],
  /// );
  /// final notdeletedIds = model.findIds(
  ///   where: 'deleted_at IS NULL',
  ///   args: [],
  /// );
  /// ```
  /// ```
  List<dynamic> findIds({
    required String where,
    required List<dynamic> args,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    if (args.isEmpty && where.contains('?')) return [];
    final sb = StringBuffer('SELECT $pkColumn FROM $tableName WHERE $where');

    if (orderBy != null && orderBy.trim().isNotEmpty) {
      sb.write(' ORDER BY ${orderBy.trim()}');
    }

    if (limit != null) {
      sb.write(' LIMIT $limit');
      if (offset != null) {
        sb.write(' OFFSET $offset');
      }
    }

    final rs = dbh.select(sb.toString(), args);
    return rs.map((row) => row.columnAt(0)).toList();
  }

  /// Retrieves entities matching a custom [where] clause.
  ///
  /// Use this for compound conditions that cannot be expressed by the
  /// single-column helpers. Values should be passed through [args] rather than
  /// interpolated into [where]. Supports optional ordering and pagination.
  ///
  /// Prefer [findOne] or [findById] when they fit the query; these reuse cached
  /// prepared statements. If only primary keys are needed, [findIds] selects
  /// just the primary-key column and avoids loading and converting full rows.
  /// Unlike [findOne] and [findById], [findIds] does not use the prepared
  /// statement cache. [findAll], [findIn], and [findWhere] also execute their
  /// queries directly without that cache.
  ///
  /// Example:
  /// ```dart
  /// final users = model.findWhere(
  ///   where: 'age >= ? AND (name = ? OR name = ?)',
  ///   args: [25, 'Alice', 'Bob'],
  ///   orderBy: 'age DESC',
  /// );
  /// ```
  List<T> findWhere({
    required String where,
    required List<dynamic> args,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    if (args.isEmpty && where.contains('?')) return [];
    final sb = StringBuffer('SELECT * FROM $tableName WHERE $where');

    if (orderBy != null && orderBy.trim().isNotEmpty) {
      sb.write(' ORDER BY ${orderBy.trim()}');
    }

    if (limit != null) {
      sb.write(' LIMIT $limit');
      if (offset != null) {
        sb.write(' OFFSET $offset');
      }
    }

    final rs = dbh.select(sb.toString(), args);
    return rs.map(_fromMap).toList();
  }

  /// Inserts a new row or resolves conflicts according to [conflict].
  ///
  /// Returns the number of affected rows (typically `1`, or `0` if ignored).
  int upsert(T entity, {UpsertMode conflict = UpsertMode.replace}) {
    final map = _toMap(entity);
    final stmt = _insertStmts.putIfAbsent(conflict, () {
      final cols = map.keys.join(', ');
      final placeholders = List.filled(map.length, '?').join(', ');
      final clause = switch (conflict) {
        UpsertMode.replace => 'INSERT OR REPLACE',
        UpsertMode.ignore => 'INSERT OR IGNORE',
        UpsertMode.abort => 'INSERT',
      };
      return dbh.prepare(
        '$clause INTO $tableName ($cols) VALUES ($placeholders)',
      );
    });
    stmt.execute(map.values.toList());
    return dbh.updatedRows;
  }

  // -----------------------------------------------------------------
  // Dispose and cleanup
  // -----------------------------------------------------------------
  /// Disposes all cached and eagerly-prepared statements to free SQLite resources.
  void dispose() {
    _delByIdStmt.close();
    for (final stmt in _selectExistCache.values) {
      stmt.close();
    }
    _selectExistCache.clear();

    for (final stmt in _selectFindCache.values) {
      stmt.close();
    }
    _selectFindCache.clear();

    for (final stmt in _deleteCache.values) {
      stmt.close();
    }
    _deleteCache.clear();

    for (final stmt in _insertStmts.values) {
      stmt.close();
    }
    _insertStmts.clear();
  }
}
