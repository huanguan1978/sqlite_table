---
name: sqlite-table-storage
description: >-
  Use when designing, implementing, or using data persistence with sqlite_table.
  Help choose key-value or multi-column table storage, confirm the data structure,
  create the appropriate repository, and use the provided general-purpose data
  operation APIs.
---

# Implement data persistence with sqlite_table

English | [Chinese](SKILL_zh.md)

> **Use this skill:** When establishing or using a repository for application data with `sqlite_table`.
>
> **Audience:** Dart and Flutter developers who want to understand the approach, and AI agents assisting with persistence.
>
> **Approach:** Agree on the storage approach and data structure first, generate the necessary code, and use the existing general-purpose data operation APIs to read and write data.

## What this skill does

When an application needs to persist data, developers often need to decide:

- Should the data be accessed by key or stored in a table whose fields can be queried?
- What fields does it have, what are their names, and which can be null?
- How should complex data and date and time values be stored and read?
- Are custom data types and repositories needed?
- Which operations does `sqlite_table` already provide for the repository?

This skill helps developers and AI agents make and implement these decisions together.

It offers two approaches:

- **NoSQL-style: key-value storage.** Save and read a complete value under a key, as with settings, authorization state, or proxy configuration.
- **SQL-style: multi-column table storage.** Query, sort, or update fields across records, as with users, tasks, or history.

Both approaches aim to **establish a data structure that meets the application's needs, produce clear and maintainable persistence code, and prefer existing general-purpose operations**.

## How developers and AI agents collaborate

| Participant | Responsibility |
|---|---|
| Developer | Provide requirements and make the final decision on the storage approach, data structure, and necessary design choices |
| AI agent | Understand the project, help develop the design, generate code, verify the result, and explain how to use existing APIs |

Developers may provide a complete design or start with an idea that needs refinement. An agent may recommend a solution, but must not treat its assumptions as a confirmed design.

## Workflow overview

```text
Understand the data and how it will be accessed
        ↓
Choose a storage approach
        ↓
Prepare the key-value data or CREATE TABLE statement
        ↓
Clarify storage and conversion of complex data and date and time values
        ↓
User confirms the complete structure and implementation scope
        ↓
Generate the minimum necessary persistence code
        ↓
Learn and use the existing general-purpose APIs
        ↓
Verify and deliver
```

## Terminology

The English terms below are the consistent names used in this package's documentation. They help readers discuss the same concepts across languages and are not necessarily industry-standard terms.

### NoSQL-style: key-value storage

| Term | Purpose |
|---|---|
| Key-value data type | Describes data stored under a key |
| Key-value codec | Converts between the data type and JSON |
| Key-value repository | Manages access to key-value data |

For example: `LocaleSettings`, `LocaleSettingsCodec`, and `LocaleSettingsRepository`.

### SQL-style: multi-column table storage

| Term | Purpose |
|---|---|
| Data entity | Represents a table row and its column mapping |
| Data repository | Organizes access to table data |

For example: `UserEntity` and `UserRepository`.

### Shared terms

| Term | Meaning |
|---|---|
| Repository | A code component that organizes data access; it is not the database itself |
| General-purpose data operation API | A commonly used data operation provided by the package |
| Business API | A method defined for an application's specific needs |

Communicate with the user in their language. Follow Dart and project naming conventions for class names; the names above are examples, not requirements.

## Execution principles

1. **Confirm before generating.** Before generating new persistence code, establish the storage approach and obtain explicit user confirmation of the data structure, storage representation, required conversions, and implementation scope.
2. **Respect existing confirmation.** If the user has supplied a complete structure and explicitly requested an implementation based on it, treat it as confirmed. Clarify remaining ambiguities that affect implementation, but do not ask again about settled details.
3. **A recommendation is not confirmation.** You may recommend using `KVStoreRepository` directly, retaining raw complex data, or using UTC, but use such recommendations as implementation decisions only after the user accepts or explicitly specifies them.
4. **Follow the confirmed design.** Do not add or remove fields, change constraints or names, or introduce extra business rules without agreement.
5. **Use existing APIs first.** Prefer the package's general-purpose data operation APIs; do not write redundant wrappers around operations already provided.
6. **Keep the implementation minimal.** Handle listeners, other storage backends, business APIs, complex queries, and migrations only when the user explicitly needs them.
7. **Fit into the existing project.** Follow its dependencies, directory layout, naming, database connections, and testing practices.
8. **Protect existing data.** Do not run migrations, alter existing schemas, or perform destructive operations on persisted data without authorization.
9. **Verify rather than guess.** If a mapping or API behavior is uncertain, consult the package version used by the project. If it remains unclear, tell the user and clarify.

If the user is only asking how to use an existing API and does not need new persistence code, answer directly or use an example from the project. There is no need to reconfirm the data structure.

## Step 1: Understand the requirements and project

Establish:

- What the data represents and whether it already has a suitable name.
- How it is typically saved, read, updated, and deleted.
- Whether fields within it need to be filtered, sorted, or updated.
- Whether the user has provided JSON examples, table creation SQL, or existing data models.
- Whether the project already has conventions for database connections, key-value storage, table initialization, and tests.

Inspect the project's `sqlite_table` version and existing code. Reuse its connections, storage backends, and organization where possible; do not create a parallel database infrastructure.

If the project has no database or key-value table initialization yet, explain the setup needed and agree on its scope with the user. Do not assume the table exists or modify an existing database without authorization.

## Step 2: Choose a storage approach

Agree on an approach based on how the data is organized and accessed.

### NoSQL-style: key-value storage

Prefer key-value storage when the application primarily saves and reads a complete value by key. Examples include language and theme settings, authorization state, proxy configuration, and caches accessed by key.

There are two common ways to use this approach:

- **General-purpose key-value operations:** Use `KVStoreRepository` directly to access JSON-compatible values under different keys.
- **Typed key-value storage:** Create a concrete key-value repository using `SettingsRepository` to manage typed data under a specified key.

For a single string, number, or boolean that only needs to be saved and read by key, recommend using `KVStoreRepository` directly. A separate data type, codec, and custom repository are not necessary.

Consider a typed repository if the user needs type constraints, a group of related settings, or specific behavior, including when the user explicitly wants a repository for a simple value. For structured data such as `Map` or `List`, consider a typed key-value repository based on type safety, encoding, and reuse needs.

`Object` and `dynamic` are Dart type declarations, not descriptions of the actual stored data. Clarify the values before choosing an implementation.

### SQL-style: multi-column table storage

Prefer multi-column table storage when data is managed as multiple records and fields need to be filtered, sorted, or updated. Examples include user information, task state, file records, history, and time-range queries.

A data repository created with `TableRepository<T>` can directly use the package's general-purpose single-table operations.

### How to choose

If the user has not selected an approach:

1. Recommend one based on the primary access patterns.
2. Briefly explain the recommendation and the operations available directly.
3. Ask the user to confirm before preparing the corresponding data structure.

Do not choose solely from a data name or because data can be represented as JSON.

## Step 3: Prepare and confirm the data structure

Prepare the basic structure first, then clarify how any complex data and date and time values will be stored and converted. Present the combined proposal for the user's confirmation.

### Key-value storage: prepare the data

First establish whether to use `KVStoreRepository` directly or create a typed key-value repository.

**For direct use of `KVStoreRepository`, clarify:**

- The storage key and, if isolation is needed, how the key is constructed.
- The value's actual type and shape.
- Whether `null` can be stored and how a missing key should be handled.

**For a typed key-value repository, provide or prepare a JSON example and clarify:**

- The name of the key-value data type.
- Each field's name and Dart type.
- Whether each field is nullable.
- Defaults and how missing fields are handled.
- The storage key and, if isolation is needed, how the key is constructed.
- The data shape to retain for nested objects and collections.

A JSON example cannot fully express Dart types, nullability, and defaults. State those conventions alongside the example instead of inferring them from sample values.

**Example of typed key-value data:**

```json
{
  "compactMode": false,
  "languageCode": "zh-CN"
}
```

```text
Data type: LocaleSettings
Storage key: locale_settings

compactMode: bool, non-nullable, defaults to false when missing
languageCode: String, non-nullable, defaults to "zh-CN" when missing
```

This is only an example; the user must confirm the actual structure, key, and rules.

### Multi-column table storage: prepare the table creation statement

Provide or prepare a complete SQLite `CREATE TABLE` statement and clarify:

- The table name and data entity name.
- Column names, SQLite types, the primary key, and necessary constraints.
- Nullability and database defaults.
- Dart types and conversions that SQL alone cannot uniquely determine.
- How database-generated values are handled on insert and read.

**Example table structure:**

```sql
CREATE TABLE IF NOT EXISTS users (
  id   TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  age  INTEGER NOT NULL
);
```

```text
Data entity: UserEntity
Data repository: UserRepository

id: String, primary key
name: String, non-nullable
age: int, non-nullable
```

This is only an example; the user must confirm the actual table structure and mappings.

Check whether the table structure can be represented by the single-table model in the project's package version. For composite primary keys, special types, or other uncertain cases, do not claim the general-purpose APIs support them without checking. Explain the limitation and agree on an approach.

Discuss indexes, migrations, and changes to existing data separately when needed. Confirming a `CREATE TABLE` statement **does not authorize** running migrations or modifying an existing database.

### Clarify complex data and conversion requirements

Before the user confirms the complete structure, check for `Map`, `List`, `Object`, `dynamic`, or other complex data. Clarify:

- Its purpose and actual contents.
- Its representation when persisted.
- The form in which the data should be returned when read.
- Whether the application needs further conversion to other data types.

For nested JSON, recommend retaining the confirmed JSON-compatible structure. Do not recursively generate unrequested custom types and converters.

When the structure is known, types such as `Map<String, dynamic>` or `List` can be used. When internal types are not fixed, use `dynamic` only as agreed. `dynamic` does not guarantee that a value can be JSON-encoded; agree separately on how to encode custom objects and special types.

For SQLite columns, establish the actual stored representation, such as `TEXT` or `BLOB`. Do not pass arbitrary `Map`, `List`, or Dart objects directly as column values. Do not assume a `TEXT` column contains JSON.

If the application needs to convert this data further into custom Dart types, assess whether the conversion scope is bounded, whether the types are fixed, and whether the rules are clear:

- For data whose structure is not fixed or continues to evolve, consider retaining raw data and leaving further conversion to the developer or a separate later extension.
- For conversions with a clear scope and rules, you may agree with the user to implement them after basic persistence.
- If proposing to implement basic persistence first and complex type conversion later, list the current and deferred work separately in the confirmation proposal.
- **Only deliver basic persistence first if the user agrees to defer the conversion.** Otherwise, implement it as part of the confirmed scope.

Do not automatically generate type checks or custom type conversions outside the confirmed scope. Explain who will handle them when delivering the result.

### DateTime and UTC ISO 8601

For fields confirmed to be used as Dart `DateTime`, recommend storing **UTC ISO 8601 strings** by default in new designs:

- Key-value approach: store a string in JSON.
- Multi-column table approach: typically store a string in a SQLite `TEXT` column.
- On write, convert to UTC and call `toIso8601String()`.
- On read, parse the string or retain it according to the confirmed field type.

For example:

```dart
final stored = dateTime.toUtc().toIso8601String();
final restored = DateTime.parse(stored);
```

SQLite stores text, not Dart `DateTime` objects. Recommend that developers convert to local time at the point of display or other use. If the user explicitly needs another approach, agree on how to handle it.

Also confirm nullability, how missing or invalid values are handled, and whether reads return `DateTime` or the original string.

If sorting or range queries compare time as text, confirm and verify a consistent UTC representation and precision across the values being compared. Do not assume `toIso8601String()` always uses fixed precision, or that a `Z` suffix alone guarantees correct ordering. Do not add a time-formatting mechanism if such queries are not needed.

If an existing project uses another format or time-zone convention, check compatibility and agree with the user; do not silently rewrite existing data. If a field is confirmed to be a plain string, do not convert it to `DateTime` merely because it looks like a date.

### Confirm before generating

Bring the applicable details together in one proposal:

- The selected storage approach and how it will be used.
- The data name and JSON structure or complete table creation statement.
- Field types, nullability, defaults, and necessary constraints.
- Storage and read representations for complex data.
- Date format, time zone, and necessary conversions.
- The current implementation scope and any extensions agreed for later.

After the user confirms, proceed to the minimal implementation.

## Step 4: Generate the minimal implementation

Follow the confirmed scope. If it conflicts with the project during implementation, check with the user.

### Key-value storage: use the general-purpose repository directly

When direct use of `KVStoreRepository` has been confirmed:

- Integrate it according to the project's existing practices.
- Use the confirmed key and JSON-compatible value.
- Show the read and write operations relevant to the requirement.
- Do not generate unnecessary data types, codecs, or custom repositories.

### Key-value storage: generate a typed repository

When typed key-value storage is needed, generate by default:

1. A custom key-value data type.
2. Its `SettingsCodec<T>` key-value codec.
3. A custom key-value repository extending `SettingsRepository`.

When implementing:

- Follow the confirmed fields, types, nullability, defaults, and JSON encoding and decoding.
- Use the confirmed key and follow the project's isolation and naming conventions.
- Reuse an existing `SettingsStorage` when available. If setup is needed, follow the scope agreed with the user. For a SQLite key-value backend, combine `KVStoreSettingsStorage` with `KVStoreRepository`.
- `SettingsRepository` takes the data type and two additional type arguments implementing `EventKey` and `ListenerKey`. Declare the required types for the actual API, but do not add listeners or notification logic by default.
- Follow the confirmed boundaries for complex data and conversions.
- Do not implement other storage backends or add business APIs by default.

### Multi-column table storage: generate a data repository

Generate by default:

1. A custom data entity extending `TableEntity`.
2. A custom data repository extending `TableRepository<T>`.

When implementing:

- Follow the confirmed table creation statement and mapping conventions.
- Define entity fields and column-name constants corresponding to the table columns.
- Implement `toMap()` and provide a `fromMap` mapping for `TableModel`.
- Create `TableModel<T>` in the concrete data repository with the existing `DbHandler`, table name, and primary-key column. Supply the conversion methods between database rows and data entities (`fromMap` and `toMap`).
- Do not reimplement or individually wrap general-purpose data operation APIs already provided by `TableRepository`.
- Handle confirmed nullable fields, database defaults, and generated values correctly. Do not assume a SQLite type uniquely determines a Dart type.
- Follow the confirmed boundaries for complex data and conversions.
- Do not add business APIs or extra queries, or modify the general-purpose base classes, by default.

## Step 5: Help the user use existing APIs

After creating or integrating a repository, explain **which common operations it directly provides**, and give short, relevant examples using the data generated or integrated for this task.

List the applicable API categories and methods for this repository and show examples needed for the current requirement. Tell the user they can consult the current package version's API documentation or source for the other general-purpose methods.

Do not attribute methods from one repository to another. Method signatures and behavior depend on the `sqlite_table` version used by the project.

### Typed key-value repository

A concrete repository based on `SettingsRepository` typically provides:

| Method | Purpose |
|---|---|
| `hasSettings()` | Check whether settings exist |
| `loadSettings()` | Read typed settings |
| `saveSettings(value)` | Save typed settings |
| `removeSettings()` | Remove settings |

For example, with `LocaleSettingsRepository`:

```dart
final settings = repository.loadSettings();

final saved = await repository.saveSettings(
  const LocaleSettings(
    compactMode: true,
    languageCode: 'zh-CN',
  ),
);
```

Explain that:

- `loadSettings()` returns the codec's default value when data is missing or decoding fails.
- `saveSettings()` and `removeSettings()` return `Future<bool>`; await and handle the result as appropriate.
- Saving settings does not itself trigger business notifications.
- `KVStoreRepository` methods such as `set`, `get`, and `keys` are not directly provided by the typed key-value repository.

### General-purpose key-value repository

Common operations when using `KVStoreRepository` directly include:

| Method | Purpose |
|---|---|
| `set`, `get`, `getAs` | Save, read, or convert a value |
| `has`, `del` | Check or delete a key |
| `keys` | Get keys |
| `globKeys`, `likeKeys`, `regexKeys` | Find keys matching a pattern |

For example:

```dart
store.set('user:1001', {'name': 'Alice'});

final user = store.get('user:1001');
final exists = store.has('user:1001');
```

Explain that values must be JSON-encodable. `get` returns `null` both for a missing key and for a stored `null`; use `has` when the distinction matters.

### Data repository

A concrete repository extending `TableRepository<T>` directly provides:

| Operation | Methods |
|---|---|
| Existence checks | `exists`, `existsById` |
| Single-record queries | `findOne`, `findById` |
| List queries | `findAll`, `findIn`, `findWhere` |
| Primary-key queries | `findIds` |
| Saving | `save`, `upsert`, `insertId`, `insertReturning` |
| Deletion | `deleteAll`, `deleteById`, `deleteIn` |
| Resource management | `dispose` |

For example, with `UserRepository`:

```dart
userRepository.save(
  UserEntity(id: 'u1', name: 'Alice', age: 20),
);

final alice = userRepository.findById('u1');

final adults = userRepository.findAll(
  column: UserEntity.cAge,
  value: 18,
  operator: '>=',
);
```

When using these APIs:

- `save` and `upsert` default to the `replace` conflict strategy.
- `insertId` and `insertReturning` default to `abort`.
- `replace` uses SQLite's `INSERT OR REPLACE`, which is not an ordinary in-place update on conflict.
- `deleteAll()` without a filter deletes all rows; do not generate an unintended unfiltered deletion.
- Bind external data values as parameters. Table names, column names, ordering, and SQL fragments must come from trusted code or restricted choices.
- Follow the project's resource ownership and lifecycle conventions. Do not close a shared database connection while other components still use it.

## Step 6: Verify and deliver

### Verify

Use the project's existing practices to:

- Check fields, types, defaults, keys, or table structure against the confirmed proposal.
- Verify essential JSON encoding and decoding or entity mapping behavior, including confirmed edge cases.
- Verify agreed format, time zone, and round-trip behavior for any implemented `DateTime` conversions.
- When feasible, verify that the repository can perform the relevant reads and writes.
- Run formatting, static analysis, and tests relevant to the change.
- Avoid modifying the user's real database or existing persisted data during verification.

### Deliver

Briefly explain:

1. The selected storage approach and components created or integrated.
2. The main general-purpose APIs the repository directly provides.
3. Minimal usage with the user's data and where to find other APIs.
4. Any complex data or date and time conversion boundaries the developer should know.
5. Extensions both parties agreed to leave for later.
6. What was verified and what could not be verified.

Mention optional business APIs or other capabilities only when relevant. Do not claim a verification passed if it was not performed.
