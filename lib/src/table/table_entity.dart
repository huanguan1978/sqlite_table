part of '../../sqlite_table.dart';

/// Abstract base class for data entities representing a single SQLite table row.
///
/// Subclasses must implement [toMap] and provide a factory constructor `fromMap(Map<String, dynamic> map)`.
///
/// ### Recommended Pattern: Type-Safe Column Constants (`static const`)
///
/// To prevent runtime SQL errors caused by typos in column names during development (especially
/// in editors like VSCode), it is strongly recommended to define all table column names as
/// `static const` strings within the Entity class itself.
///
/// #### Advantages of this pattern:
/// 1. **Full IDE Auto-Completion & IntelliSense**: Typing `UserEntity.c` instantly displays
///    all available columns in VSCode.
/// 2. **Refactoring Safety**: Renaming a column via IDE refactoring tools automatically updates
///    all references across the entire codebase.
/// 3. **Legacy Database & Schema Decoupling**: Acts as a clean anti-corruption layer bridging
///    legacy database schema naming (e.g. snake_case `created_at`) with Dart camelCase property conventions.
/// 4. **Zero Runtime Overhead**: Uses Dart compile-time constants without allocating extra schema classes
///    or incurring reflection penalties.
/// 5. **DRY & Unified**: Column constants are reused directly in [toMap], `fromMap`, query builders,
///    and custom repository WHERE clauses.
///
/// ### Example:
/// ```dart
/// class UserEntity extends TableEntity {
///   // 1. Define static column constants (matching the underlying table schema)
///   static const cId = 'user_id';
///   static const cName = 'user_name';
///   static const cAge = 'age';
///   static const cCreatedAt = 'created_at';
///
///   final String id;
///   final String name;
///   final int age;
///   final String createdAt;
///
///   UserEntity({
///     required this.id,
///     required this.name,
///     required this.age,
///     required this.createdAt,
///   });
///
///   // 2. Safely map DB columns to Dart entity fields
///   factory UserEntity.fromMap(Map<String, dynamic> map) => UserEntity(
///     id: map[cId] as String,
///     name: map[cName] as String,
///     age: (map[cAge] as num).toInt(),
///     createdAt: map[cCreatedAt] as String,
///   );
///
///   // 3. Map Dart entity fields back to DB columns
///   @override
///   Map<String, dynamic> toMap() => {
///     cId: id,
///     cName: name,
///     cAge: age,
///     cCreatedAt: createdAt,
///   };
/// }
///
/// // Usage in repository or queries:
/// repo.findAll(
///   column: UserEntity.cAge,
///   value: 18,
///   operator: '>=',
///   orderBy: '${UserEntity.cCreatedAt} DESC',
/// );
/// ```
abstract class TableEntity {
  /// Converts the entity into a Map of column-value pairs for insertion/updating.
  Map<String, dynamic> toMap();
}
