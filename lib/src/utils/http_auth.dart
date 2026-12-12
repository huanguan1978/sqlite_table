part of '../../sqlite_table.dart';

/// Typed lifecycle events published by [HttpAuthRepository].
///
/// Applications may subclass this type to introduce their own authentication
/// events without sharing an event namespace with another domain.
class HttpAuthEventKey implements EventKey {
  const HttpAuthEventKey(this.id);

  @override
  final String id;

  static const loggedIn = HttpAuthEventKey('loggedIn');
  static const loggedOut = HttpAuthEventKey('loggedOut');

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is HttpAuthEventKey &&
      other.id == id;

  @override
  int get hashCode => Object.hash(runtimeType, id);
}

/// Typed listener registration keys for [HttpAuthRepository].
///
/// Applications may subclass this type to add ordered authentication listeners.
class HttpAuthListenerKey implements ListenerKey {
  const HttpAuthListenerKey(this.id);

  @override
  final String id;

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is HttpAuthListenerKey &&
      other.id == id;

  @override
  int get hashCode => Object.hash(runtimeType, id);
}

/// # HTTP Authentication & Session Authorization Architecture (`HttpAuth`)
///
/// This library provides a robust, lightweight, and backend-agnostic authentication
/// and session credential management framework for Dart backend services and Flutter/multi-platform
/// client applications.
///
/// Built on top of the strongly-typed [HttpAuth] record and the [SettingsRepository] abstraction,
/// it decouples credential persistence from concrete storage engines while supporting seamless
/// token expiration validation, partial credential updates, and centralized lifecycle management.
///
/// ---
///
/// ## Architectural Layers & Topology
///
/// 1. **Value Record ([HttpAuth])**:
///    A pure, immutable Dart 3 record `({String devid, String token, String expried, String raw})`.
///    Zero runtime garbage collection overhead, naturally immutable, and directly pattern-matchable.
///
/// 2. **Evaluation & Serialization ([HttpAuthJson])**:
///    Provides JSON conversions, smart dual-format expiration checks ([isExpired] supporting both
///    ISO-8601 timestamps and epoch milliseconds), and holistic credential validity verification ([isValid]).
///
/// 3. **Persistence Gateway ([HttpAuthRepository])**:
///    Extends [SettingsRepository] using an abstracted [SettingsStorage] backend (e.g. built-in SQLite
///    [KVStoreSettingsStorage], Flutter `SharedPreferences`, secure keystores, or in-memory stores).
///    Exposes high-level [login] and [logout] session management facades.
///
/// 4. **Ready-to-Use Concrete Repositories**:
///    - [TrialAuthRepository]: For managing temporary/trial authorization states (default key: `trial_auth`).
///    - [ProAuthRepository]: For managing paid/VIP/pro subscription credentials (default key: `pro_auth`).
///    - Supports `prefix` partitioning for multi-module architectures, app matrices, and environment isolation.
///
/// ---
///
/// ## Two-Tier Callback Architecture (Injected Listeners vs. Action Callbacks)
///
/// In real-world client-side applications, user login and logout actions trigger diverse side effects.
/// This framework implements an explicit **Two-Tier Callback Architecture** that balances architectural
/// cleanliness with operational agility:
///
/// ### Tier 1: Named Lifecycle Listeners ([Listeners])
/// Registered in an external [NamedListeners] instance and injected at repository initialization:
/// - **Problem Solved**: Decouples feature modules (user profile sync, reactive notifiers, analytics tracking)
///   without requiring tight coupling at repository instantiation.
/// - **Deterministic Ordering**: Listeners execute in lexicographical order by key (e.g. `'_01_token'` -> `'_10_user'` -> `'_99_analytics'`).
/// - **Lifecycle Safe**: Returns a disposer closure `void Function()` for clean unregistration and memory leak prevention.
///
/// The repository publishes these event keys:
///
/// | Event key | Dispatched by | Value |
/// | --- | --- | --- |
/// | `loggedIn` | [login] | The merged [HttpAuth] |
/// | `loggedOut` | [logout] | The updated [HttpAuth] |
///
/// A repeated listener key replaces the previous registration. The previous
/// disposer cannot remove the replacement. Dispatch uses a snapshot, and an
/// exception stops the remaining listeners and prevents the local `callback`
/// from running.
///
/// ### Standard and Application Events
/// The repository automatically dispatches only the standard constants in
/// [HttpAuthEventKey]. Each constant already owns its event [EventKey.id], so
/// registration uses `HttpAuthEventKey.loggedIn` rather than a raw string.
/// Applications may subclass both key types for their own event domain, but
/// application-defined events are explicitly dispatched through the shared
/// [NamedListeners] instance rather than by this repository.
///
/// ```dart
/// class AppHttpAuthEventKey extends HttpAuthEventKey {
///   const AppHttpAuthEventKey(super.id);
///   static const profileLoaded = AppHttpAuthEventKey('profileLoaded');
/// }
///
/// class AppHttpAuthListenerKey extends HttpAuthListenerKey {
///   const AppHttpAuthListenerKey(super.id);
///   static const analytics = AppHttpAuthListenerKey('_99_analytics');
/// }
///
/// authListeners.add(
///   AppHttpAuthEventKey.profileLoaded,
///   AppHttpAuthListenerKey.analytics,
///   onProfileLoaded,
/// );
/// authListeners.dispatch(AppHttpAuthEventKey.profileLoaded, auth);
/// ```
///
/// ### Tier 2: Action-Level Feedback (Return Value & `callback` in [login] and [logout])
/// Handled directly at the invocation site:
/// - [login] and [logout] synchronously return the latest [HttpAuth] record.
/// - An optional [callback] parameter is available for immediate UI side effects (e.g. `Navigator.pop()`, toast messages).
///
/// ---
///
/// ## Incremental Merge & Granular Purge Policies
///
/// - **Incremental Login ([login])**:
///   API login responses frequently only return `token`, `expried`, and payload metadata. Calling
///   `login(token: ..., expried: ...)` automatically retains the existing local `devid` (hardware ID),
///   sparing callers from repetitive manual record assembly.
///
/// - **Granular Logout Policy ([logout])**:
///   - *Default (Soft Logout)*: Only clears `expried`, instantly rendering [isValid] `false` while
///     preserving the cached `devid` and encrypted token for quick re-authentication or account recovery.
///   - *Hard Purge*: Optional boolean flags (`clearToken`, `clearDevid`, `clearRaw`) allow full data
///     erasure on account closure or total user switch.
///
/// ---
///
/// ## Execution Lifecycle
///
/// Calling [login] or [logout] executes in strict deterministic order:
/// ```text
/// 1. State Computation & Merge (copyWith)
///    ↓
/// 2. Persistence via SettingsStorage (saveSettings)
///    ↓
/// 3. Injected Lifecycle Listeners in Sorted Key Order
///    ↓
/// 4. Localized Invocation Callback (callback)
///    ↓
/// 5. Return latest HttpAuth record
/// ```
///
/// ---
///
/// ## End-to-End Usage Example
///
/// ```dart
/// // 1. Infrastructure Setup (e.g. In main.dart)
/// final authStorage = KVStoreSettingsStorage(kvStoreRepository);
/// final authListeners = NamedListeners<HttpAuth, HttpAuthEventKey, HttpAuthListenerKey>();
/// final proRepo = ProAuthRepository(
///   storage: authStorage,
///   prefix: 'video_module_',
///   listeners: authListeners,
/// );
///
/// // 2. Post-runApp / Module Initialization: Register Named Listeners
/// authListeners.add(HttpAuthEventKey.loggedIn, const HttpAuthListenerKey('_01_state'), (auth) {
///   isVipNotifier.value = auth.isValid();
/// });
/// authListeners.add(HttpAuthEventKey.loggedIn, const HttpAuthListenerKey('_99_analytics'), (auth) {
///   analytics.identify(auth.devid);
/// });
///
/// authListeners.add(HttpAuthEventKey.loggedOut, const HttpAuthListenerKey('_01_state'), (auth) {
///   isVipNotifier.value = false;
///   sessionCache.clear();
///   analytics.reset();
/// });
///
/// // 3. Feature / UI Layer: Perform Login
/// final auth = proRepo.login(
///   token: response.token,
///   expried: response.expiresAt,
///   raw: response.rawBody,
///   callback: (auth) {
///     showToast('Welcome back, VIP Member!');
///     Navigator.of(context).pop();
///   },
/// );
///
/// // 4. Feature / UI Layer: Perform Logout
/// proRepo.logout();
///
/// // 5. Anywhere in Business Logic: Instant Validity Check
/// if (proRepo.isValid()) {
///   // Execute VIP-restricted operations
/// }
/// ```
///
/// Properties:
/// * [devid]: Unique Device Identifier (UDID / Device ID) for hardware binding.
/// * [token]: Authentication bearer token attached to HTTP headers for API verification.
/// * [expried]: Expiration timestamp/date string marking the validity period.
/// * [raw]: Raw HTTP response body or extended metadata payload (empty string if absent).
typedef HttpAuth = ({
  /// Unique device identifier (UDID).
  String devid,

  /// Authentication token for API request verification.
  String token,

  /// Expiration date/time string of the authentication validity.
  String expried,

  /// Raw HTTP response body or extended payload string.
  String raw,
});

/// JSON helpers and expiration checks for the [HttpAuth] record.
///
/// Keeping the conversion rules next to the value type makes the model self-
/// descriptive and keeps the repository logic generic and easy to reuse.
extension HttpAuthJson on HttpAuth {
  static const HttpAuth empty = (devid: '', token: '', expried: '', raw: '');

  Map<String, String> toMap() => {
    'devid': devid,
    'token': token,
    'expried': expried,
    'raw': raw,
  };

  HttpAuth copyWith({
    String? devid,
    String? token,
    String? expried,
    String? raw,
  }) {
    return (
      devid: devid ?? this.devid,
      token: token ?? this.token,
      expried: expried ?? this.expried,
      raw: raw ?? this.raw,
    );
  }

  String toJsonString() => jsonEncode(toMap());

  static HttpAuth fromMap(Map<String, dynamic> map) {
    return (
      devid: map['devid'] as String? ?? '',
      token: map['token'] as String? ?? '',
      expried: map['expried'] as String? ?? '',
      raw: map['raw'] as String? ?? '',
    );
  }

  static HttpAuth fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return fromMap(decoded);
      }
      if (decoded is Map) {
        return fromMap(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return empty;
    }
    return empty;
  }

  /// Whether the credential has expired compared to [now] (defaults to `DateTime.now()`).
  ///
  /// Returns `true` if [expried] is empty, malformed, or represents a past date/time.
  bool isExpired([DateTime? now]) {
    if (expried.trim().isEmpty) return true;
    final parsed = DateTime.tryParse(expried);
    if (parsed != null) {
      return (now ?? DateTime.now()).isAfter(parsed);
    }
    final millis = int.tryParse(expried);
    if (millis != null) {
      final date = DateTime.fromMillisecondsSinceEpoch(millis);
      return (now ?? DateTime.now()).isAfter(date);
    }
    return true;
  }

  /// Whether the credential has valid non-empty fields and is not expired.
  bool isValid([DateTime? now]) {
    return devid.isNotEmpty && token.isNotEmpty && !isExpired(now);
  }
}

/// Codec for [HttpAuth].
///
/// This is the only type-specific conversion logic. The repository remains
/// backend-independent and generic.
class HttpAuthCodec extends SettingsCodec<HttpAuth> {
  @override
  HttpAuth fromJson(String raw) => HttpAuthJson.fromJsonString(raw);

  @override
  String toJson(HttpAuth value) => value.toJsonString();

  @override
  HttpAuth get defaultValue => HttpAuthJson.empty;
}

/// Base repository for managing [HttpAuth] credentials.
abstract class HttpAuthRepository
    extends
        SettingsRepository<HttpAuth, HttpAuthEventKey, HttpAuthListenerKey> {
  HttpAuthRepository({
    required super.storage,
    required super.key,
    super.prefix,
    super.listeners,
  }) : super(codec: HttpAuthCodec());

  /// Returns whether the stored authentication credentials are expired.
  bool isExpired([DateTime? now]) => loadSettings().isExpired(now);

  /// Returns whether the stored authentication credentials are valid and active.
  bool isValid([DateTime? now]) => loadSettings().isValid(now);

  /// Logs in / updates authentication credentials and saves the result to storage.
  ///
  /// Merges the provided fields with [auth] (if provided) and the existing stored state.
  /// Any explicitly supplied named argument overrides the corresponding property in [auth]
  /// or the current stored settings.
  ///
  /// After saving, dispatches the `loggedIn` listeners in sorted order,
  /// followed by the localized [callback] (if provided).
  HttpAuth login({
    HttpAuth? auth,
    String? devid,
    String? token,
    String? expried,
    String? raw,
    void Function(HttpAuth auth)? callback,
  }) {
    final base = auth ?? loadSettings();
    final merged = base.copyWith(
      devid: devid,
      token: token,
      expried: expried,
      raw: raw,
    );
    saveSettings(merged);
    dispatch(HttpAuthEventKey.loggedIn, merged);
    callback?.call(merged);
    return merged;
  }

  /// Logs out by clearing [HttpAuth.expried], so [isExpired]/[isValid] immediately
  /// reflect a logged-out state, and saves the result.
  ///
  /// Only [HttpAuth.expried] is cleared by default, since stored values are
  /// expected to already be encrypted at rest. Pass [clearToken], [clearRaw],
  /// or [clearDevid] to additionally purge those fields (e.g. on "close account").
  ///
  /// After saving, dispatches the `loggedOut` listeners in sorted order,
  /// followed by the localized [callback] (if provided).
  HttpAuth logout({
    bool clearToken = false,
    bool clearRaw = false,
    bool clearDevid = false,
    void Function(HttpAuth auth)? callback,
  }) {
    final current = loadSettings();
    final merged = current.copyWith(
      expried: '',
      token: clearToken ? '' : current.token,
      raw: clearRaw ? '' : current.raw,
      devid: clearDevid ? '' : current.devid,
    );
    saveSettings(merged);
    dispatch(HttpAuthEventKey.loggedOut, merged);
    callback?.call(merged);
    return merged;
  }
}

/// Repository for managing trial authorization credentials ([HttpAuth]).
///
/// Storage key: `trial_auth` (when [id] is empty) or `trial_auth_<id>` (when [id] is provided).
///
/// ### `id` Parameter:
/// * **Default (`id: ''`)**: Single-device/client mode (key: `trial_auth`).
/// * **Custom (`id: 'dev_1001'` or `id: '_uid_99'`)**: Multi-device/multi-user mode on server
///   or multi-session clients (key: `trial_auth_dev_1001` or `trial_auth_uid_99`).
///
/// ### Prefix Usage in Real Business Scenarios:
/// Supplying an optional [prefix] allows partitioning trial authentication states:
/// 1. **Multi-Module / App Matrix**:
///    If multiple apps or features share the same database, isolate trial states by feature:
///    ```dart
///    final videoTrialRepo = TrialAuthRepository(storage: storage, prefix: 'video_');
///    final aiTrialRepo = TrialAuthRepository(storage: storage, prefix: 'ai_draw_');
///    ```
/// 2. **Environment Separation**:
///    Prevent sandbox/test trial tokens from colliding with production tokens:
///    ```dart
///    final devRepo = TrialAuthRepository(storage: storage, prefix: 'dev:');
///    final prodRepo = TrialAuthRepository(storage: storage, prefix: 'prod:');
///    ```
/// 3. **Batch Cleanup**:
///    Combined with `KVStoreRepository.globKeys`, all credentials under a prefix
///    can be retrieved or purged in a single batch operation.
///
/// ### Usage Example:
/// ```dart
/// final storage = KVStoreSettingsStorage(kvStoreRepository);
/// final listeners = NamedListeners<HttpAuth, HttpAuthEventKey, HttpAuthListenerKey>();
///
/// // 1. Client single-device mode (id is omitted):
/// final repo = TrialAuthRepository(
///   storage: storage,
///   prefix: 'app_vip_',
///   listeners: listeners,
/// );
/// listeners.add(HttpAuthEventKey.loggedIn, const HttpAuthListenerKey('_01_log'), (auth) => print('Trial logged in: ${auth.token}'));
///
/// // 2. Server / Multi-device mode (pass unique id):
/// final userRepo = TrialAuthRepository(
///   storage: storage,
///   id: 'user_1001',
/// );
///
/// repo.login(
///   devid: 'abc',
///   token: 'token',
///   expried: '2026-09-02',
///   raw: '{"code":200,"features":["trial_export"]}',
/// );
/// final auth = repo.loadSettings();
/// if (repo.isExpired()) {
///   // handle expiration
/// }
/// ```
class TrialAuthRepository extends HttpAuthRepository {
  TrialAuthRepository({
    required super.storage,
    String id = '',
    super.prefix,
    super.listeners,
  }) : super(
         key: id.isEmpty
             ? 'trial_auth'
             : (id.startsWith('_') ? 'trial_auth$id' : 'trial_auth_$id'),
       );
}

/// Repository for managing pro/paid authorization credentials ([HttpAuth]).
///
/// Storage key: `pro_auth` (when [id] is empty) or `pro_auth_<id>` (when [id] is provided).
///
/// ### `id` Parameter:
/// * **Default (`id: ''`)**: Single-device/client mode (key: `pro_auth`).
/// * **Custom (`id: 'dev_1001'` or `id: '_uid_99'`)**: Multi-device/multi-user mode on server
///   or multi-session clients (key: `pro_auth_dev_1001` or `pro_auth_uid_99`).
///
/// ### Usage Example:
/// ```dart
/// final storage = KVStoreSettingsStorage(kvStoreRepository);
/// final listeners = NamedListeners<HttpAuth, HttpAuthEventKey, HttpAuthListenerKey>();
///
/// // 1. Client single-device mode (id is omitted):
/// final proRepo = ProAuthRepository(
///   storage: storage,
///   prefix: 'app_',
///   listeners: listeners,
/// );
/// listeners.add(HttpAuthEventKey.loggedIn, const HttpAuthListenerKey('_01_log'), (auth) => print('Pro logged in: ${auth.token}'));
///
/// // 2. Server / Multi-user mode (pass unique id):
/// final userProRepo = ProAuthRepository(
///   storage: storage,
///   id: 'user_1001',
/// );
///
/// proRepo.login(
///   devid: 'abc',
///   token: 'pro_token_123',
///   expried: '2099-12-31',
///   raw: '{"code":200,"tier":"pro_max"}',
/// );
/// final isProValid = proRepo.isValid();
/// ```
class ProAuthRepository extends HttpAuthRepository {
  ProAuthRepository({
    required super.storage,
    String id = '',
    super.prefix,
    super.listeners,
  }) : super(
         key: id.isEmpty
             ? 'pro_auth'
             : (id.startsWith('_') ? 'pro_auth$id' : 'pro_auth_$id'),
       );
}
