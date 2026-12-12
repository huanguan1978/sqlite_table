# sqlite_table

English | [Chinese](README_zh.md)

`sqlite_table` is a lightweight, synchronous data persistence toolkit built on [`sqlite3`](https://pub.dev/packages/sqlite3).

For Dart, Flutter, and applications that use Dart on both the client and server, it offers two reusable approaches to data persistence:

- **Key-value storage:** quickly save independent state such as settings, authorization, proxy configuration, and announcements.
- **Multi-column table storage:** organize application tables using `Entity / Model / Repository`.

With a SQLite backend, both approaches can use prepared statements and low-level SQL. When they use the same `DbHandler`, they can also share a connection and transactions. This package is not a heavy ORM: `TableModel` and `TableRepository` provide general-purpose data operation APIs, and you can add your own business APIs to concrete repositories as needed.

## Design motivation

When a Dart application handles settings, local state, authorization, logs, attachments, and tasks, the same questions often come up:

- How can you avoid writing the same CRUD code for every table?
- How can you reduce boilerplate without giving up the flexibility of SQL?
- How can you keep data objects, database mappings, and business rules simple?
- How can you make the order of data operations clear, reliable, and easy to maintain?

`sqlite_table` grew out of these recurring needs in real-world development. Rather than starting as a conceptual layering exercise, it captures patterns from application features such as authorization, settings, proxies, announcements, tasks, attachments, and request records.

The same approach is used in the author's Gai application. Gai uses Dart on both the client and server, with a similar data layer for local settings, prompts, generated content, scheduled tasks, and request logs. Gai is one example of this general-purpose architecture in practice; see the [Gai Documentation](https://webpath.iche2.com/gaidoc/en/) to learn more.

## Approaches and terminology

To help readers discuss the same concepts across languages, **this documentation uses a consistent set of English terms**. These are conventions used by this package and are not necessarily industry-standard terms.

### NoSQL-style: key-value storage

| Term | Purpose and example |
|---|---|
| Key-value data type | Describes data stored under a key, such as `LocaleSettings` |
| Key-value codec | Converts between the data type and JSON, such as `LocaleSettingsCodec` |
| Key-value repository | Manages data by key, such as `KVStoreRepository` or `LocaleSettingsRepository` |

### SQL-style: multi-column table storage

| Term | Purpose and example |
|---|---|
| Data entity | Represents a table row and maps an object to its columns, such as `UserEntity` |
| Data repository | Organizes access to table data, such as `UserRepository` |

### Terms shared by both approaches

| Term | Meaning |
|---|---|
| Repository | A code component that organizes data access and can add business methods as needed; it is not the database itself |
| General-purpose data operation API | A commonly used data operation provided by the package, such as `save` or `findById` |
| Business API | A method defined for an application's needs, such as `findAdults` |

These class names are examples; choose names that suit your application. `KVStoreRepository` is the built-in general-purpose key-value repository. `LocaleSettingsRepository`, introduced below, is a typed repository built with `SettingsRepository` and a codec. With a SQLite backend, both approaches store data in tables and can use the same database; they differ in how data is organized and accessed.

## Why synchronous APIs?

The core `sqlite3` API is synchronous. For local database operations, simple reads and writes do not require propagating `Future` and `await` through the call chain; callers receive query results or affected row counts directly.

Synchronous operations execute in a clear top-to-bottom order, making the sequence of reads, writes, business processing, and transaction commits easier to follow and troubleshoot:

```dart
dbh.transaction(() {
  dbh.execute('UPDATE users SET age = ? WHERE id = ?', [21, 'u1']);
  dbh.execute('DELETE FROM users WHERE id = ?', ['obsolete']);
});
```

To keep this approach performant, consider the following when designing your application:

- Design data structures and indexes around your queries.
- Group large numbers of writes into batches or transactions.
- Read only the records and fields the application needs.
- Load large objects by ID or in pages.

These decisions remain visible in repository methods and SQL, making them easy to adapt to your application's needs.

## Installation

```bash
dart pub add sqlite_table
```

## Quick start in 30 seconds

```dart
import 'package:sqlite_table/sqlite_table.dart';

void main() {
  final dbh = DbHandler.inMemory();
  dbh.initData(initSqls: initSqls);

  final store = KVStoreRepository(dbh);
  store.set('app:version', '1.0.0');
  print(store.get('app:version'));

  store.dispose();
  dbh.close();
}
```

`initSqls` provides recommended PRAGMA settings and table definitions for the package's built-in components. Production projects can instead provide only their own table, index, and migration SQL.

To persist data on disk, replace `inMemory` with `open`:

```dart
final dbh = DbHandler.open('path/to/app.sqlite');
```

Connection initialization, PRAGMA settings, and custom table definitions are covered later.

## Key-value storage

`KVStoreRepository` provides a NoSQL-style key-value API:

```dart
final store = KVStoreRepository(dbh);

store.set('user:1001', {'name': 'Alice', 'role': 'admin'});

final user = store.get('user:1001');
final exists = store.has('user:1001');
store.del('user:1001');
```

Basic operations:

- `set(key, value)`: insert or replace a value.
- `get(key)`: read and JSON-decode a value.
- `getAs<T>(key, mapper)`: convert a value to a typed object.
- `has(key)`: check whether a key exists.
- `del(key)`: delete a key.

The `key` is a SQLite primary key backed by a B-tree. `keys()` iterates over the primary keys; `globKeys('user:*')` can also use a fixed prefix for an efficient range query.

For more flexible matching, use `likeKeys` or `regexKeys`:

```dart
final userKeys = store.globKeys('user:*');
final imageKeys = store.likeKeys('%.image%');
final numbered = store.regexKeys(r'^user:\d+$');
```

### Learn from the built-in key-value repositories

The package includes `TrialAuthRepository`, `ProAuthRepository`, `HttpProxyRepository`, and `AnnouncementRepository` as practical building blocks for client applications. They share a reusable settings storage design and show how to organize different application features around key-value storage.

For example:

- `TrialAuthRepository` stores trial authorization as typed settings.
- `ProAuthRepository` manages paid authorization state.
- `HttpProxyRepository` manages proxy addresses, enabled state, and isolation across nodes.
- `AnnouncementRepository` manages announcement content, IDs, and do-not-disturb periods.

You can use these components directly or study them when designing your own key-value repositories. With a SQLite backend, the composition from repository to backend is: `concrete repository → SettingsRepository<T> → KVStoreSettingsStorage → KVStoreRepository`. `SettingsRepository<T>` accesses the backend through the `SettingsStorage` interface.

Consider how they:

- Divide data among keys.
- Use `id` to isolate users, devices, or tasks.
- Use `prefix` to isolate product modules and runtime environments.
- Encapsulate serialization with `SettingsCodec<T>`.
- Place actions such as login, enabling, updates, and muting in a repository.

If your project already uses SQLite for application data, you can reuse the same database for key-value storage. This can avoid an additional NoSQL-style dependency and its learning and maintenance costs.

You can also use the same SQLite tools and workflows for initialization, backups, transactions, migrations, and cleanup. This reduces the number of storage implementations needed across platforms and improves maintainability and portability.

## Define your own typed key-value repository

Let's start with a minimal locale settings repository using the existing SQLite backend.

### 1. Define a key-value data type and codec

```dart
import 'dart:convert';

class LocaleSettings {
  const LocaleSettings({
    required this.compactMode,
    required this.languageCode,
  });

  final bool compactMode;
  final String languageCode;
}

class LocaleSettingsCodec extends SettingsCodec<LocaleSettings> {
  @override
  LocaleSettings fromJson(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return LocaleSettings(
      compactMode: map['compactMode'] as bool? ?? false,
      languageCode: map['languageCode'] as String? ?? 'zh-CN',
    );
  }

  @override
  String toJson(LocaleSettings value) {
    return jsonEncode({
      'compactMode': value.compactMode,
      'languageCode': value.languageCode,
    });
  }

  @override
  LocaleSettings get defaultValue => const LocaleSettings(
    compactMode: false,
    languageCode: 'zh-CN',
  );
}
```

### 2. Create a custom key-value repository

`SettingsRepository` requires two type arguments implementing `EventKey` and `ListenerKey`. To start, declare them as placeholder types; there is no need to register, inject, or use listeners:

```dart
class LocaleEventKey implements EventKey {
  const LocaleEventKey(this.id);

  @override
  final String id;
}

class LocaleListenerKey implements ListenerKey {
  const LocaleListenerKey(this.id);

  @override
  final String id;
}
```

Then create the concrete repository:

```dart
class LocaleSettingsRepository extends SettingsRepository<
  LocaleSettings,
  LocaleEventKey,
  LocaleListenerKey
> {
  LocaleSettingsRepository(SettingsStorage storage)
      : super(
          storage: storage,
          codec: LocaleSettingsCodec(),
          key: 'locale_settings',
        );
}
```

### 3. Use the SQLite key-value backend

```dart
final kv = KVStoreRepository(dbh);
final storage = KVStoreSettingsStorage(kv);
final repository = LocaleSettingsRepository(storage);

await repository.saveSettings(
  const LocaleSettings(
    compactMode: true,
    languageCode: 'zh-CN',
  ),
);

final settings = repository.loadSettings();
```

Your typed key-value repository is now ready. Field types, defaults, serialization, and the application key are defined in your own code, so callers do not have to handle JSON repeatedly.

### Use another storage backend (optional)

`SettingsRepository` depends only on the `SettingsStorage` interface, so SQLite is not the only option:

```text
SettingsRepository<T> → SettingsStorage
                          ├─ KVStoreSettingsStorage
                          ├─ shared_preferences adapter
                          └─ File or another custom backend
```

Flutter clients can also implement an adapter for the popular `shared_preferences` package. As long as the backend implements the same interface, concrete application repositories do not need to change with the storage mechanism.

> The `SettingsStorage` write methods return `Future<bool>` to support both synchronous and asynchronous backends. With `KVStoreSettingsStorage`, the underlying SQLite operations are still synchronous.

### Notify listeners (optional)

`SettingsRepository` is designed for callers to invoke repository methods explicitly. Each concrete repository can have its own actions, state, and notification types without introducing a global event system across repositories:

```text
UI / user action
      ↓
Concrete repository's business method
      ↓
Validate, merge, and persist
      ↓
That repository's business notification
      ↓
UI, logging, metrics, or other components
```

This design keeps user actions in concrete repositories instead of expanding the general-purpose layer:

- The UI, an HTTP callback, or another component initiates an action by calling a public repository method.
- Each repository handles its own actions, such as `change`, `login`, or `mute`.
- The repository handles merging, validation, and persistence; the general-purpose layer does not need to understand domain rules.
- After a successful save, the repository can decide whether to notify other components.

For example, `LocaleSettingsRepository` publishes locale settings events, `HttpAuthRepository` publishes login and logout events, and `AnnouncementRepository` publishes update and mute events. They can share storage or a database while keeping their notification types, listeners, and actions independent.

Add a business method to the earlier `LocaleSettingsRepository`:

```dart
class LocaleSettingsRepository extends SettingsRepository<
  LocaleSettings,
  LocaleEventKey,
  LocaleListenerKey
> {
  LocaleSettingsRepository(SettingsStorage storage)
      : super(
          storage: storage,
          codec: LocaleSettingsCodec(),
          key: 'locale_settings',
        );

  static const changed = LocaleEventKey('changed');

  Future<bool> change(LocaleSettings settings) async {
    final saved = await saveSettings(settings);
    if (saved) {
      dispatch(changed, settings);
    }
    return saved;
  }
}
```

Other components register listeners and then modify data through the repository:

```dart
final disposeLocaleUi = repository.listeners.add(
  LocaleSettingsRepository.changed,
  const LocaleListenerKey('_01_locale_ui'),
  (settings) {
    updateLocaleUi(settings);
  },
);

final saved = await repository.change(
  const LocaleSettings(
    compactMode: true,
    languageCode: 'zh-CN',
  ),
);
```

If no `listeners` are supplied, `SettingsRepository` uses a default `NamedListeners`. Saving and reading settings also work without registering listeners.

After a successful `repository.change(...)`, registered listeners receive the new value. When a component no longer needs notifications, call `disposeLocaleUi()` to stop receiving them.

The repository does not need to know whether an action came from a button, shortcut, or network callback; listeners do not need to know how data is merged and saved. Adding an action or listener therefore only requires changes to the relevant repository and registering component, not to the general-purpose layer or other repositories.

`Listeners` do not automatically observe the underlying storage and will not capture direct changes made elsewhere to `SettingsStorage` or `KVStoreRepository`. To trigger a notification, call a business method on the concrete repository so that validation, saving, and notification follow the same path.

## Architecture for multi-column table storage

```text
Concrete repository → TableRepository<T> → TableModel<T> → DbHandler → sqlite3
```

`TableEntity` represents the data object and provides its mapping to a `Map`. The layers have the following responsibilities:

| Component | Responsibility |
|---|---|
| `TableEntity` | Data structure and column mapping |
| `TableModel<T>` | Combines the database, table name, primary key, and entity mapping into a single-table model |
| `TableRepository<T>` | Provides general-purpose CRUD and extension points for application behavior |
| Concrete repository | Provides domain queries and business rules |
| `DbHandler` | Executes SQL and manages transactions and the database connection |

This structure is progressive: the general-purpose layer supplies basic operations, and concrete repositories add business meaning. An application does not have to implement every layer up front.

## Create your own multi-column table

Starting with a minimal `users` table, let's walk through the complete table-based approach.

### 1. Define a data entity

```dart
class UserEntity extends TableEntity {
  static const cId = 'id';
  static const cName = 'name';
  static const cAge = 'age';

  UserEntity({
    required this.id,
    required this.name,
    required this.age,
  });

  final String id;
  final String name;
  final int age;

  factory UserEntity.fromMap(Map<String, dynamic> map) => UserEntity(
    id: map[cId] as String,
    name: map[cName] as String,
    age: (map[cAge] as num).toInt(),
  );

  @override
  Map<String, dynamic> toMap() => {
    cId: id,
    cName: name,
    cAge: age,
  };
}
```

Defining column names as `static const` gives you IDE completion and refactoring support and avoids repeating string literals across SQL and mapping code.

### 2. Create the table

```dart
const createUsersSql = '''
CREATE TABLE IF NOT EXISTS users (
  id   TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  age  INTEGER NOT NULL
);
''';

dbh.initData(initSqls: [createUsersSql]);
```

Production projects should manage table creation and subsequent migration SQL in a consistent versioning process.

### 3. Create a data repository

```dart
class UserRepository extends TableRepository<UserEntity> {
  UserRepository(DbHandler dbh)
      : super(
          TableModel<UserEntity>(
            dbh,
            tableName: 'users',
            pkColumn: UserEntity.cId,
            fromMap: UserEntity.fromMap,
            toMap: (entity) => entity.toMap(),
          ),
        );
}
```

You can now use the general-purpose CRUD operations:

```dart
final userRepository = UserRepository(dbh);

userRepository.save(
  UserEntity(id: 'u1', name: 'Alice', age: 20),
);

final alice = userRepository.findById('u1');
final exists = userRepository.exists(UserEntity.cName, 'Alice');

final adults = userRepository.findAll(
  column: UserEntity.cAge,
  value: 18,
  operator: '>=',
  orderBy: '${UserEntity.cAge} ASC',
  limit: 20,
);
```

The concrete repository now has the following single-table operations:

| Category | Methods |
|---|---|
| Existence checks | `exists`, `existsById` |
| Single-record queries | `findOne`, `findById` |
| List queries | `findAll`, `findIn`, `findWhere` |
| Primary-key queries | `findIds` |
| Saving | `save`, `upsert`, `insertId`, `insertReturning` |
| Deletion | `deleteAll`, `deleteById`, `deleteIn` |
| Resource management | `dispose` |

For query conditions, NULL, pagination, conflict handling, and on-demand loading of large objects, see [Queries and performance](#queries-and-performance).

### 4. Add a business API

Keep business-specific behavior in the concrete repository rather than extending the general-purpose base classes:

```dart
class UserRepository extends TableRepository<UserEntity> {
  UserRepository(DbHandler dbh)
      : super(
          TableModel<UserEntity>(
            dbh,
            tableName: 'users',
            pkColumn: UserEntity.cId,
            fromMap: UserEntity.fromMap,
            toMap: (entity) => entity.toMap(),
          ),
        );

  List<UserEntity> findAdults({int? limit}) {
    return findAll(
      column: UserEntity.cAge,
      value: 18,
      operator: '>=',
      orderBy: '${UserEntity.cAge} ASC',
      limit: limit,
    );
  }
}
```

Callers can now express their intent directly:

```dart
final adults = userRepository.findAdults(limit: 100);
```

## Learn from the built-in data repositories

When records have distinct fields, relationships, or independent lifecycles, a multi-column table may be a good fit. The following built-in repositories come from real application needs. You can reuse them or study them as examples for your own tables.

| Example repository | What you can learn |
|---|---|
| `TalkingRepository` | Multi-column mapping, conversation-chain queries, chain deletion, and keeping recursive CTEs and targeted field updates in a concrete repository |
| `UploadedRepository` | Using status and time fields for expiration queries, error queries, and cleanup |
| `TaskRepository` | Combining run status, field-level updates, JSON history, and periodic cleanup |

### Reuse and adapt the built-in implementations

If a built-in table structure closely matches your needs, you can reuse it directly. If your fields, states, or lifecycles differ, consider copying the relevant entity, table creation SQL, and repository source into your project and adapting them. These implementations are proven design references; you do not have to fit your application to the author's data model or contribute your changes back to the package.

## What belongs in a data repository?

A repository gives callers direct access to general-purpose data operation APIs. You can add business methods as needed, so callers do not have to work directly with fields and SQL.

### A minimal starting point

1. Start with the basic CRUD operations listed above.
2. Add query or action methods when you have a specific need, such as `findAdults()`, a status change, or a cleanup operation.
3. Avoid creating unused methods just to make the structure look complete.

### When to use more advanced operations

When basic CRUD cannot clearly express an operation your application needs, add it to the concrete repository. Examples include:

- Multi-column conditions or recursive queries.
- Bulk updates to specific fields.
- Cleanup of chained or related data.
- Appending to and trimming JSON history.
- Transactions spanning multiple repositories.

These operations remain application-specific and do not require changes to `TableModel` or `TableRepository`. The shared layer stays stable while repositories evolve with your needs.

A simple rule of thumb:

- For operations based on a single table and general conditions, prefer the built-in CRUD APIs.
- Put operations with business names and domain rules in a concrete repository.
- When the general-purpose data operation APIs cannot clearly meet a need, use `DbHandler` in the concrete repository.

## Queries and performance

Frequently used fixed queries reuse cached prepared statements and change only their bound parameters. Examples include `exists`, `findOne`, `existsById`, `findById`, `deleteById`, and `upsert`. Prefer these general-purpose methods for routine single-table operations rather than repeatedly writing SQL with the same structure.

Dynamic queries such as `findAll`, `findIn`, and `findWhere` generate SQL from the supplied conditions and support more flexible filtering. For complex queries, check indexes and result sizes first; a simple API call does not make it inexpensive to load a large result set.

### Upsert conflict strategies

```dart
userRepository.upsert(
  entity,
  conflict: UpsertMode.replace,
);
```

Available strategies:

- `UpsertMode.replace`
- `UpsertMode.ignore`
- `UpsertMode.abort`

### Querying NULL

Do not compare `NULL` directly as an ordinary parameter value. The following assumes the table contains a `deleted_at` column:

```dart
final active = userRepository.findAll(
  column: 'deleted_at',
  value: null,
  nullCondition: NullCondition.isNull,
);
```

You can also use:

```dart
NullCondition.isNotNull
```

### Large objects and on-demand loading

If a table contains images, large JSON values, or text, avoid loading every complete entity up front. You can:

1. Use `findIds` to select primary keys.
2. Load records in batches with `findById` or `findIn`.
3. Or read only the required columns, as in `TalkingRepository.loadFileSlims()`.

For example:

```dart
final ids = userRepository.findIds(
  where: '${UserEntity.cAge} >= ?',
  args: [18],
  orderBy: '${UserEntity.cName} ASC',
  limit: 100,
);
```

### Returning data when saving

Choose a method based on whether you need returned data and how you want to handle conflicts:

| Need | Method | Return value | Default conflict strategy |
|---|---|---|---|
| Save without returning fields | `save` | Affected row count | `replace` |
| Save with a specified conflict strategy | `upsert` | Affected row count | `replace` |
| Insert and return the primary key | `insertId` | Primary key value | `abort` |
| Insert and return fields | `insertReturning` | Map of fields | `abort` |

For example, when you do not need returned fields, use `save` if replacing conflicting records is acceptable; use `upsert` when you need another conflict strategy:

```dart
final affected = userRepository.save(
  UserEntity(id: 'u2', name: 'Bob', age: 25),
);

final ignoredOrInserted = userRepository.upsert(
  UserEntity(id: 'u3', name: 'Carol', age: 30),
  conflict: UpsertMode.ignore,
);
```

`replace` uses SQLite's `INSERT OR REPLACE`: on a uniqueness conflict, SQLite deletes the conflicting row and inserts a new one rather than performing a normal update. If you do not want replacement, specify `UpsertMode.abort` or `UpsertMode.ignore`.

To return data when inserting:

```dart
// Return only the primary key. Here it is a string; it can also be a database-generated integer ID.
final id = userRepository.insertId(
  UserEntity(id: 'u4', name: 'Dave', age: 28),
);

// Omitting returning, or passing null or an empty list, returns all columns.
final row = userRepository.insertReturning(
  UserEntity(id: 'u6', name: 'Frank', age: 32),
);
final savedUser = row == null ? null : UserEntity.fromMap(row);

// Select columns as needed to avoid returning large text or BLOBs unnecessarily.
final fields = userRepository.insertReturning(
  UserEntity(id: 'u7', name: 'Grace', age: 29),
  returning: [UserEntity.cId, UserEntity.cName],
);
```

Both `insertId` and `insertReturning` accept a `conflict` strategy. With `UpsertMode.ignore`, they return `null` if a conflict prevents insertion.

`insertReturning` returns `Map<String, dynamic>?`. When the result contains all columns required by `fromMap`, convert it to an entity for type checking, IDE completion, and access to entity methods. When returning only some columns, use the map directly.

Column names in `returning` are trimmed, and blank entries are discarded. If no column names remain, all columns are returned. For an automatically assigned `INTEGER PRIMARY KEY`, omit the primary key column from `toMap()` or set it to `null` to retrieve the generated ID. For a text primary key, the inserted value is returned.

`insertReturning` uses SQLite's `RETURNING` and does not cache the statement. Returned column names are inserted directly into SQL, so pass only trusted names.

### Parameter binding and SQL injection protection

Pass all data values from users, requests, or external systems through `?` placeholders and a parameter list rather than concatenating them into SQL:

```dart
userRepository.findWhere(
  where: '${UserEntity.cName} = ?',
  args: [name],
);
```

Apply this rule to queries and deletes as well as writes. Here, the field value is passed as a parameter and the column name comes from an entity constant:

```dart
userRepository.findAll(
  column: UserEntity.cName,
  value: userInputName,
);
```

The recommended approach is straightforward:

1. Keep table names, column names, ordering, and `where` structure fixed in code. Prefer entity column-name constants.
2. Put user input and external data only in `value` or `args`.
3. For complex conditions, continue to use `?` placeholders and pass values in the parameter list.

For example, do **not** do this:

```dart
userRepository.findWhere(
  where: "name = '$userInputName'",
  args: [],
);
```

Concatenating data directly into SQL creates a SQL injection risk. Start with the parameterized forms of `exists`, `findOne`, `findAll`, and `findWhere`. When users can choose SQL structure, such as a sort column, restrict those choices in your application code.

## When to use low-level SQL

For single-table operations, start by combining the existing general-purpose data operation APIs:

```text
Concrete repository's business method
              ↓
TableRepository / TableModel general-purpose data operation APIs
              ↓
Use DbHandler when those APIs cannot clearly express the operation
```

These APIs were distilled from common operations in real projects. They cover most single-table queries, saves, deletes, and conflict handling while keeping field mapping, parameter binding, and resource management consistent.

Use `DbHandler` when you need complex SQL, specialized database functions, or field-level bulk updates:

```dart
dbh.execute(
  'UPDATE users SET age = ? WHERE id = ?',
  [21, 'u1'],
);

final rows = dbh.select(
  'SELECT id, name FROM users WHERE age >= ?',
  [18],
);
```

When executing the same SQL structure repeatedly, you can use a prepared statement:

```dart
final statement = dbh.prepare(
  'SELECT * FROM users WHERE id = ?',
);

try {
  final rows = statement.select(['u1']);
  // Process the results.
} finally {
  statement.close();
}
```

`DbHandler.rawDb` provides lower-level access to `sqlite3.Database`. Reserve it for cases that the existing `DbHandler` APIs cannot express.

## Transactions

Use a transaction when multiple writes must succeed or fail together:

```dart
dbh.transaction(() {
  userRepository.save(
    UserEntity(id: 'u2', name: 'Bob', age: 25),
  );

  dbh.execute(
    'INSERT INTO audit_log (action, entity_id) VALUES (?, ?)',
    ['user_created', 'u2'],
  );
});
```

If the callback completes normally, the transaction commits. If it throws, the transaction rolls back and the exception is rethrown.

Transactions can span repositories and low-level SQL, but every participating operation must use the same database connection.

## Managing repository and connection resources

Repositories may hold cached prepared statements. Release their resources when you are done:

```dart
userRepository.dispose();
dbh.close();
```

Multiple repositories can share the same `DbHandler`. In that case, dispose all repositories before closing the database connection:

```dart
userRepository.dispose();
store.dispose();
dbh.close();
```

Do not close a shared connection when one repository is done if other components are still using it.

## When to use this package

`sqlite_table` suits applications that need a lightweight, transparent data access layer, including:

- Settings, authorization, tasks, and logs in Dart or Flutter clients.
- Local SQLite data in Dart servers or desktop applications.
- Projects that want simple APIs while retaining the ability to write repositories and SQL.
- Applications that need clear control over operation order, transactions, and query performance.
- Systems whose needs are met by single-table models or a small number of related queries.

Start with the provided APIs for routine operations. Express business rules, complex queries, and multi-step writes explicitly in concrete repositories and transactions when needed.

## Security and data lifecycle

Persistence is responsible for reliably saving, reading, and organizing data. Your application must decide which data is sensitive, how long to retain it, and which fields need special handling. Before storing request logs, authorization data, or user data, consider:

- Whether tokens, passwords, and sensitive content need encryption.
- Whether data should be redacted before writing.
- Data retention periods.
- Periodic cleanup policies.
- Coordinated deletion of attachments and database records.
- Isolation of user data by key, table, or database.
- Backup and recovery.

For example, `TalkingRepository` can organize and query request records. Your application still needs to decide what to save, how to encrypt or redact it, and how to clean up expired data.

## Frequently asked questions

### Why isn't this a full ORM?

The package aims to reduce common single-table boilerplate while keeping SQL, transactions, and data structures transparent. As application relationships become more complex, explicit repositories are often easier to understand and maintain.

### How do I choose between key-value and multi-column table storage?

The key-value model starts with familiar Dart structures such as `Map<String, dynamic>` and JSON: any value that can be JSON-encoded can be saved and read using a key.

Key-value storage is a good fit when:

- Data such as settings or authorization state can be handled as one complete JSON value.
- Data is primarily read by key.
- You do not need indexes or complex queries on fields inside the JSON value.

Multi-column table storage is a good fit when:

- Individual fields need to be queried independently.
- You need multiple indexes or sorting conditions.
- Data has complex relationships or chains.
- Records are large and you need to read only some fields.

## Start with the approach that fits your needs

Choose based on how you most often need to read the data:

- **NoSQL-style (key-value storage):** Use this when you read an entire value by its key. It suits themes, language, authorization state, proxy configuration, occasionally read API caches, and similar cases. Start with `KVStoreRepository` or a built-in settings repository.
- **SQL-style (multi-column table storage):** Use this when you need to query, sort, or update individual fields. It suits user attributes, task status, file expiration times, history, failure records, time-range queries, and similar cases. Start with `TableEntity`, `TableModel`, and your own application repository.

With a SQLite backend, both approaches can use the same database. With the same `DbHandler`, they can also share a connection and transactions, without introducing two separate databases.

Implement what you need now; adjust the data model or extend the repository as your needs change.

## AI Agent Integration

Use the included `sqlite-table-storage` AI agent skill to choose a storage approach, confirm your data structure, and generate persistence code.

You can provide an existing JSON structure or table creation SQL, or start by describing your requirements and let the agent help you work out the details. **You make the final decision on the storage approach and data structure.** After generating the code, the agent will also explain the general-purpose data operation APIs available on your repository.

For the full workflow, including developer and agent responsibilities, data structure confirmation, implementation, and verification, see the [skill documentation](skills/sqlite-table-storage/SKILL.md).

### Install for VS Code Copilot

From the root of a Dart or Flutter project that depends on `sqlite_table`, run:

```bash
dart pub get
dart run skills@ get -p sqlite_table --agent copilot
```

In the selection list, choose:

```text
sqlite-table-storage
```

The skill is installed in the project's `.github/skills/` directory. Adding the dependency or running `dart pub get` alone does not install it.

Start a new Copilot Chat session and describe what you need, for example:

> Use `sqlite-table-storage` to help me design storage for language settings. Confirm the data structure with me before generating code.

Depending on your tool and session, the agent may also select the skill automatically.

### Other AI coding assistants

The `skills` tool also supports other AI coding assistants. For example, to install the skill for Antigravity:

```bash
dart run skills@ get -p sqlite_table --agent antigravity
```

Project-level skill directories may differ between assistants. To see the options supported by your installed version of the tool, run:

```bash
dart run skills@ get --help
```

For more installation options, see the [`skills` tool documentation](https://pub.dev/packages/skills).
