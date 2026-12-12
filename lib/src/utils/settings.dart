part of '../../sqlite_table.dart';

/// A reusable architecture for storing typed configuration/settings values.
///
/// The package separates persistence, serialization, repository orchestration,
/// and lifecycle notification into small composable abstractions:
///
/// * `#sym:SettingsStorage` is the backend boundary. It only reads and writes
///   strings, so SQLite, SharedPreferences, files, and in-memory stores can be
///   used without changing repository code.
/// * [SettingsCodec] owns conversion between a Dart value and its JSON
///   representation, including the fallback value for missing or invalid data.
/// * `#sym:SettingsRepository` combines storage, codec, key, and optional prefix
///   into typed `loadSettings` and `saveSettings` operations.
/// * `#sym:Listeners` is the optional lifecycle notification contract. It keeps
///   listener state outside repositories while allowing repositories to dispatch
///   typed values after domain operations.
///
/// ## Architecture Decisions
///
/// `#sym:SettingsStorage` and `#sym:SettingsRepository` own persistence only.
/// They do not depend on SQLite or any UI/runtime notification mechanism.
/// `#sym:Listeners` is injected only when a caller needs notifications; omitting
/// it keeps a repository a persistence-only component.
///
/// `#sym:NamedListeners` is the default implementation of `#sym:Listeners`. It
/// groups listeners by event key, orders listener keys lexicographically, and
/// returns a disposer for each registration. A repeated listener key replaces
/// the previous registration. Its older disposer cannot remove the replacement.
/// Dispatch uses a snapshot: changes made during dispatch affect the next
/// dispatch. If a listener throws, dispatch stops immediately and the exception
/// propagates to the caller.
///
/// Concrete repositories define their own event keys, inject a typed
/// `#sym:Listeners` instance through `#sym:SettingsRepository`, and call
/// `dispatch(eventKey, value)` after their state has been computed and saved.
/// This keeps event naming and domain timing in the concrete repository while
/// keeping listener storage and lifecycle management external.

/// ## Composition Example
///
/// ```dart
/// class UserSettingsEventKey implements EventKey {
///   const UserSettingsEventKey(this.id);
///   final String id;
///   static const changed = UserSettingsEventKey('changed');
/// }
///
/// class UserSettingsListenerKey implements ListenerKey {
///   const UserSettingsListenerKey(this.id);
///   final String id;
/// }
///
/// final repository = UserSettingsRepository(storage);
/// repository.listeners.add(UserSettingsEventKey.changed, const UserSettingsListenerKey('_01_ui'), (settings) {
///   updateSettingsUi(settings);
/// });
/// ```
///
/// A concrete repository can then dispatch `UserSettingsEventKey.changed` after
/// saving. The generic `#sym:SettingsRepository` deliberately does not invent
/// domain event or listener key types.
///
/// ### Storage Backends
///
/// 1. **SQLite (Built-in)**:
///    Use [KVStoreSettingsStorage] directly for high-performance, synchronous
///    SQLite persistence with B-Tree indexing and prefix partitioning.
///
/// 2. **Flutter SharedPreferences (Client-side implementation)**:
///    To keep this package a pure Dart package (without Flutter dependencies),
///    copy and paste the following snippet into your Flutter project:
///
/// ```dart
/// import 'package:shared_preferences/shared_preferences.dart';
///
/// /// SharedPreferences adapter for [SettingsStorage].
/// class SharedPreferencesSettingsStorage implements SettingsStorage {
///   final SharedPreferences _prefs;
///
///   SharedPreferencesSettingsStorage(this._prefs);
///
///   @override
///   bool containsKey(String key) => _prefs.containsKey(key);
///
///   @override
///   String? loadString(String key) => _prefs.getString(key);
///
///   @override
///   Future<bool> saveString(String key, String value) {
///     return _prefs.setString(key, value);
///   }
///
///   @override
///   Future<bool> remove(String key) => _prefs.remove(key);
/// }
/// ```
///
/// ### End-to-End Usage Example
///
/// ```dart
/// import 'dart:convert';
///
/// typedef UserSettings = ({bool compactMode, String language});
///
/// class UserSettingsCodec extends SettingsCodec<UserSettings> {
///   @override
///   UserSettings fromJson(String raw) {
///     final map = jsonDecode(raw) as Map<String, dynamic>;
///     return (
///       compactMode: map['compactMode'] as bool? ?? false,
///       language: map['language'] as String? ?? 'en',
///     );
///   }
///
///   @override
///   String toJson(UserSettings value) {
///     return jsonEncode({
///       'compactMode': value.compactMode,
///       'language': value.language,
///     });
///   }
///
///   @override
///   UserSettings get defaultValue => (compactMode: false, language: 'en');
/// }
///
/// class UserSettingsRepository extends SettingsRepository<
///   UserSettings,
///   UserSettingsEventKey,
///   UserSettingsListenerKey
/// > {
///   UserSettingsRepository(SettingsStorage storage, {super.prefix})
///       : super(
///           storage: storage,
///           codec: UserSettingsCodec(),
///           key: 'user-settings',
///         );
/// }
///
/// // 1. Using with SQLite:
/// final storage = KVStoreSettingsStorage(kvStoreRepo);
///
/// // 2. Or using with SharedPreferences in Flutter:
/// // final storage = SharedPreferencesSettingsStorage(await SharedPreferences.getInstance());
///
/// final repository = UserSettingsRepository(storage);
/// await repository.saveSettings((compactMode: true, language: 'zh'));
/// final settings = repository.loadSettings();
/// ```
///
/// This interface is intentionally independent from any concrete backend such as
/// SharedPreferences, SQLite, or Hive. It only exposes the minimum operations
/// needed by a JSON settings repository: read, write, check existence, and delete.
abstract interface class SettingsStorage {
  /// Returns `true` if an entry exists for the given [key].
  bool containsKey(String key);

  /// Reads the string value associated with [key], or `null` if not found.
  String? loadString(String key);

  /// Persists [value] under [key]. Returns `true` on success.
  Future<bool> saveString(String key, String value);

  /// Deletes the entry associated with [key]. Returns `true` if an entry was removed.
  Future<bool> remove(String key);
}

/// Generic JSON codec for converting a typed settings object [T] to and from a string.
///
/// Keeps repository logic backend-agnostic by encapsulating serialization and defaults.
abstract class SettingsCodec<T> {
  /// Deserializes the raw JSON [raw] string into a typed instance [T].
  T fromJson(String raw);

  /// Serializes a typed instance [value] into a JSON string.
  String toJson(T value);

  /// The fallback default instance when no data has been saved or decoding fails.
  T get defaultValue;
}

/// Callback invoked for a typed listener notification.
typedef ListenerCallback<T> = void Function(T value);

/// Identifies an event that can be dispatched by a repository.
///
/// Domain-specific implementations should provide a stable [id]. They may be
/// subclassed by applications to define additional events.
abstract interface class EventKey {
  String get id;
}

/// Identifies a listener registration and determines its dispatch order.
///
/// Domain-specific implementations should provide a stable [id]. Listeners for
/// an event are invoked in ascending lexicographical order by this identifier.
abstract interface class ListenerKey {
  String get id;
}

/// Contract for registering, removing, and dispatching typed named listeners.
abstract interface class Listeners<
  T,
  E extends EventKey,
  L extends ListenerKey
> {
  /// Registers a listener and returns a disposer for that registration.
  void Function() add(E eventKey, L listenerKey, ListenerCallback<T> listener);

  /// Removes the active listener for [eventKey] and [listenerKey].
  bool remove(E eventKey, L listenerKey);

  /// Returns active listener keys in dispatch order.
  List<L> keys(E eventKey);

  /// Dispatches [value] to listeners registered for [eventKey].
  void dispatch(E eventKey, T value);
}

class _ListenerEntry<T> {
  _ListenerEntry(this.callback);

  final ListenerCallback<T> callback;
}

/// Ordered typed listener implementation backed by [SplayTreeMap].
class NamedListeners<T, E extends EventKey, L extends ListenerKey>
    implements Listeners<T, E, L> {
  final Map<E, SplayTreeMap<L, _ListenerEntry<T>>> _events = {};

  SplayTreeMap<L, _ListenerEntry<T>> _slot(E eventKey) =>
      _events.putIfAbsent(eventKey, () => SplayTreeMap(_compareListenerKeys));

  int _compareListenerKeys(L first, L second) {
    if (first == second) return 0;
    final idComparison = first.id.compareTo(second.id);
    if (idComparison != 0) return idComparison;
    return first.runtimeType.toString().compareTo(
      second.runtimeType.toString(),
    );
  }

  @override
  void Function() add(E eventKey, L listenerKey, ListenerCallback<T> listener) {
    final slot = _slot(eventKey);
    final entry = _ListenerEntry(listener);
    slot[listenerKey] = entry;
    var active = true;
    return () {
      if (!active) return;
      active = false;
      if (slot[listenerKey] == entry) {
        slot.remove(listenerKey);
      }
    };
  }

  @override
  bool remove(E eventKey, L listenerKey) =>
      _events[eventKey]?.remove(listenerKey) != null;

  @override
  List<L> keys(E eventKey) => _events[eventKey]?.keys.toList() ?? const [];

  @override
  void dispatch(E eventKey, T value) {
    final slot = _events[eventKey];
    if (slot == null) return;
    for (final entry in List.of(slot.values)) {
      entry.callback(value);
    }
  }
}

/// Generic repository that stores a typed setting value under a named key and optional prefix.
///
/// Combines a [SettingsStorage] backend, a [SettingsCodec], a storage key, and a prefix
/// to provide typed settings management.
///
/// ### Key Namespacing & Prefix Partitioning
/// The optional [prefix] parameter enables logical data partitioning under the same storage:
/// * **Multi-tenancy & Environments**: Separate test/prod environments (e.g. `dev:`, `prod:`)
///   or user scopes without changing repository definitions.
/// * **Schema & Version Migration**: Maintain parallel versions (e.g. `v1_`, `v2_`) for
///   zero-downtime upgrades and rollbacks.
/// * **Index Optimization**: When using [KVStoreSettingsStorage], prefix patterns leverage
///   SQLite's B-Tree Primary Key index for high-performance range queries (e.g. via `globKeys('prefix:*')`).
abstract class SettingsRepository<
  T,
  E extends EventKey,
  L extends ListenerKey
> {
  final SettingsStorage _storage;
  final SettingsCodec<T> _codec;
  final String _key;
  final String _prefix;
  final Listeners<T, E, L> _listeners;

  /// Creates a [SettingsRepository] with a [storage] backend, [codec], base [key], and optional [prefix].
  ///
  /// When [prefix] is supplied, it is prepended to [key] on every read, write,
  /// existence check, and deletion (i.e. `'$prefix$key'`). Defaults to an empty string.
  /// If [listeners] is omitted, a new [NamedListeners] instance is created by default.
  SettingsRepository({
    required SettingsStorage storage,
    required SettingsCodec<T> codec,
    required String key,
    String prefix = '',
    Listeners<T, E, L>? listeners,
  }) : _storage = storage,
       _codec = codec,
       _key = key,
       _prefix = prefix,
       _listeners = listeners ?? NamedListeners<T, E, L>();

  /// The listener collection associated with this repository.
  Listeners<T, E, L> get listeners => _listeners;

  /// Dispatches a listener notification to registered listeners.
  void dispatch(E eventKey, T value) => _listeners.dispatch(eventKey, value);

  /// Returns `true` if a setting entry currently exists in storage under this key and prefix.
  bool hasSettings() {
    return _storage.containsKey('$_prefix$_key');
  }

  /// Persists [setting] to storage. Returns `true` if the write succeeded.
  Future<bool> saveSettings(T setting) {
    return _storage.saveString('$_prefix$_key', _codec.toJson(setting));
  }

  /// Loads and decodes the settings value from storage.
  ///
  /// Returns [SettingsCodec.defaultValue] if no entry is found or decoding fails.
  T loadSettings() {
    final raw = _storage.loadString('$_prefix$_key');
    if (raw == null || raw.isEmpty) {
      return _codec.defaultValue;
    }

    try {
      return _codec.fromJson(raw);
    } catch (_) {
      return _codec.defaultValue;
    }
  }

  /// Removes the settings entry from storage.
  ///
  /// Returns `true` if the entry was removed.
  Future<bool> removeSettings() {
    return _storage.remove('$_prefix$_key');
  }
}
