part of '../../sqlite_table.dart';

/// Typed lifecycle events published by [HttpProxyRepository].
///
/// Applications may subclass this type to introduce their own proxy events.
class HttpProxyEventKey implements EventKey {
  const HttpProxyEventKey(this.id);

  @override
  final String id;

  static const enabled = HttpProxyEventKey('enabled');
  static const disabled = HttpProxyEventKey('disabled');

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is HttpProxyEventKey &&
      other.id == id;

  @override
  int get hashCode => Object.hash(runtimeType, id);
}

/// Typed listener registration keys for [HttpProxyRepository].
///
/// Applications may subclass this type to add ordered proxy listeners.
class HttpProxyListenerKey implements ListenerKey {
  const HttpProxyListenerKey(this.id);

  @override
  final String id;

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is HttpProxyListenerKey &&
      other.id == id;

  @override
  int get hashCode => Object.hash(runtimeType, id);
}

/// # HTTP Proxy Configuration & Gateway Architecture (`HttpProxy`)
///
/// This library provides a lightweight, backend-agnostic HTTP proxy configuration
/// and runtime lifecycle management framework for Dart backend services and Flutter/multi-platform
/// client applications.
///
/// Built on top of the strongly-typed [HttpProxy] record and the [SettingsRepository] abstraction,
/// it decouples proxy persistence from concrete storage engines while supporting seamless
/// environment auto-detection, protocol-specific routing, bypass rules, and reactive lifecycle management.
///
/// ---
///
/// ## Architectural Layers & Topology
///
/// 1. **Value Record ([HttpProxy])**:
///    A pure, immutable Dart 3 record `({bool enableProxy, String httpProxy, String httpsProxy, String allProxy, String noProxy})`.
///    Zero runtime garbage collection overhead and naturally immutable.
///
/// 2. **Evaluation & Serialization ([HttpProxyJson])**:
///    Provides JSON conversion, environment variable auto-detection ([fromEnvironment]),
///    protocol-effective address resolution ([effectiveHttpProxy], [effectiveHttpsProxy]),
///    and hostname bypass matching ([shouldBypassProxy]).
///
/// 3. **Persistence Gateway ([HttpProxyRepository])**:
///    Extends [SettingsRepository] using an abstracted [SettingsStorage] backend (e.g. built-in SQLite
///    [KVStoreSettingsStorage], Flutter `SharedPreferences`, or secure keystores).
///    Exposes high-level [enable] and [disable] toggle facades.
///
/// ---
///
/// ## Two-Tier Callback Architecture (Injected Listeners vs. Action Callbacks)
///
/// In real-world client-side applications, toggling network proxy rules triggers diverse side effects
/// (e.g. hot-reloading HTTP clients, resetting connection pools, logging network telemetry).
/// This framework implements an explicit **Two-Tier Callback Architecture**:
///
/// ### Tier 1: Named Lifecycle Listeners ([Listeners])
/// Registered in an external [NamedListeners] instance and injected at repository initialization:
/// - **Decoupled Integration**: Allows networking, telemetry, and debugging modules to independently observe proxy state transitions.
/// - **Deterministic Ordering**: Listeners execute in lexicographical order by key (e.g. `'_01_http_client'` -> `'_10_metrics'`).
/// - **Lifecycle Safe**: Returns a disposer closure `void Function()` for clean unregistration and memory leak prevention.
///
/// The repository publishes these event keys:
///
/// | Event key | Dispatched by | Value |
/// | --- | --- | --- |
/// | `enabled` | [enable] | The merged [HttpProxy] |
/// | `disabled` | [disable] | The updated [HttpProxy] |
///
/// Listener keys are sorted lexicographically. A repeated listener key
/// replaces the previous registration, while its older disposer cannot remove
/// the replacement. Dispatch uses a snapshot; an exception stops remaining
/// listeners and prevents the local `callback` from running.
///
/// ### Standard and Application Events
/// The repository automatically dispatches only the standard constants in
/// [HttpProxyEventKey]. Each constant already owns its event [EventKey.id], so
/// registration uses `HttpProxyEventKey.enabled` rather than a raw string.
/// Applications may subclass both key types for their own event domain, but
/// application-defined events are explicitly dispatched through the shared
/// [NamedListeners] instance rather than by this repository.
///
/// ```dart
/// class AppHttpProxyEventKey extends HttpProxyEventKey {
///   const AppHttpProxyEventKey(super.id);
///   static const clientRebuilt = AppHttpProxyEventKey('clientRebuilt');
/// }
///
/// class AppHttpProxyListenerKey extends HttpProxyListenerKey {
///   const AppHttpProxyListenerKey(super.id);
///   static const telemetry = AppHttpProxyListenerKey('_99_telemetry');
/// }
///
/// proxyListeners.add(
///   AppHttpProxyEventKey.clientRebuilt,
///   AppHttpProxyListenerKey.telemetry,
///   onClientRebuilt,
/// );
/// proxyListeners.dispatch(AppHttpProxyEventKey.clientRebuilt, proxy);
/// ```
///
/// ### Tier 2: Action-Level Feedback (Return Value & `callback` in [enable] and [disable])
/// Handled directly at the invocation site:
/// - [enable] and [disable] synchronously return the latest [HttpProxy] record.
/// - An optional [callback] parameter is available for immediate UI feedback (e.g. Toast messages, snackbars).
///
/// ---
///
/// ## Incremental Merge & Granular Purge Policies
///
/// - **Incremental Enable ([enable])**:
///   Calling `enable(httpProxy: ...)` automatically retains existing fields (e.g. `noProxy` bypass list)
///   without requiring callers to assemble a full record manually.
///
/// - **Granular Disable Policy ([disable])**:
///   - *Default (Soft Disable)*: Sets `enableProxy: false` while preserving configured proxy addresses
///     for effortless one-click re-enabling in UI settings.
///   - *Hard Purge*: Passing `clearAddresses: true` completely wipes all proxy host addresses.
///
/// ---
///
/// ## Execution Lifecycle
///
/// Calling [enable] or [disable] executes in strict deterministic order:
/// ```text
/// 1. State Computation & Merge (copyWith)
///    ↓
/// 2. Persistence via SettingsStorage (saveSettings)
///    ↓
/// 3. Injected Lifecycle Listeners in Sorted Key Order
///    ↓
/// 4. Localized Invocation Callback (callback)
///    ↓
/// 5. Return latest HttpProxy record
/// ```
///
/// ---
///
/// ## End-to-End Usage Example
///
/// ```dart
/// // 1. Infrastructure Setup (e.g. in main.dart)
/// final storage = KVStoreSettingsStorage(kvStoreRepository);
/// final proxyListeners = NamedListeners<HttpProxy, HttpProxyEventKey, HttpProxyListenerKey>();
/// final proxyRepo = HttpProxyRepository(
///   storage: storage,
///   listeners: proxyListeners,
/// );
///
/// // 2. Post-runApp / Module Initialization: Register Named Listeners
/// proxyListeners.add(HttpProxyEventKey.enabled, const HttpProxyListenerKey('_01_network'), (proxy) {
///   httpClient.findProxy = (uri) => "PROXY ${proxy.effectiveHttpProxy}";
/// });
/// proxyListeners.add(HttpProxyEventKey.disabled, const HttpProxyListenerKey('_01_network'), (proxy) {
///   httpClient.findProxy = null;
/// });
///
/// // 3. Feature / UI Layer: Enable Proxy
/// final proxy = proxyRepo.enable(
///   httpProxy: '127.0.0.1:7890',
///   httpsProxy: '127.0.0.1:7890',
///   noProxy: 'localhost,127.0.0.1',
///   callback: (proxy) => showToast('Proxy enabled: ${proxy.effectiveHttpProxy}'),
/// );
///
/// // 4. Feature / UI Layer: Temporarily Disable Proxy
/// proxyRepo.disable();
/// ```
///
/// Properties:
/// * [enableProxy]: Whether the proxy configuration should be applied.
/// * [httpProxy]: Proxy address used for plain `http://` requests.
/// * [httpsProxy]: Proxy address used for `https://` requests.
/// * [allProxy]: Fallback proxy address applied to any protocol when set.
/// * [noProxy]: Comma-separated list of hosts/domains that bypass the proxy.
typedef HttpProxy = ({
  /// Whether the proxy configuration should be applied.
  bool enableProxy,

  /// Proxy address used for plain `http://` requests.
  String httpProxy,

  /// Proxy address used for `https://` requests.
  String httpsProxy,

  /// Fallback proxy address applied to any protocol when set.
  String allProxy,

  /// Comma-separated list of hosts/domains that bypass the proxy.
  String noProxy,
});

/// JSON helpers and convenience accessors for the [HttpProxy] record.
extension HttpProxyJson on HttpProxy {
  static const HttpProxy empty = (
    enableProxy: false,
    httpProxy: '',
    httpsProxy: '',
    allProxy: '',
    noProxy: '',
  );

  /// Converts the proxy configuration into an environment variables map
  /// suitable for [HttpClient.findProxyFromEnvironment]'s `environment` argument.
  ///
  /// Returns an empty map if [enableProxy] is `false`. Otherwise, returns a map
  /// using the lowercase, snake_case key names (`http_proxy`, `https_proxy`,
  /// `no_proxy`) that `dart:io`'s proxy resolution actually reads — these do
  /// NOT match the camelCase keys used by [toMap]/[toJsonString].
  ///
  /// [allProxy] is intentionally omitted: `dart:io`'s
  /// `HttpClient.findProxyFromEnvironment` only inspects `no_proxy`,
  /// `http_proxy`, and `https_proxy` (per request scheme) and has no concept
  /// of an `all_proxy` fallback, so including it here would have no effect.
  /// It also only understands plain HTTP proxy addresses; a `socks5://`
  /// address (as is common for `all_proxy`) is not supported and would be
  /// misinterpreted as an HTTP proxy if forwarded.
  Map<String, String> autoEnvironment() {
    if (!enableProxy) return <String, String>{};
    return {
      'http_proxy': httpProxy,
      'https_proxy': httpsProxy,
      'no_proxy': noProxy,
    };
  }

  Map<String, dynamic> toMap() => {
    'enableProxy': enableProxy,
    'httpProxy': httpProxy,
    'httpsProxy': httpsProxy,
    'allProxy': allProxy,
    'noProxy': noProxy,
  };

  HttpProxy copyWith({
    bool? enableProxy,
    String? httpProxy,
    String? httpsProxy,
    String? allProxy,
    String? noProxy,
  }) {
    return (
      enableProxy: enableProxy ?? this.enableProxy,
      httpProxy: httpProxy ?? this.httpProxy,
      httpsProxy: httpsProxy ?? this.httpsProxy,
      allProxy: allProxy ?? this.allProxy,
      noProxy: noProxy ?? this.noProxy,
    );
  }

  String toJsonString() => jsonEncode(toMap());

  static HttpProxy fromMap(Map<String, dynamic> map) {
    return (
      enableProxy: map['enableProxy'] as bool? ?? false,
      httpProxy: map['httpProxy'] as String? ?? '',
      httpsProxy: map['httpsProxy'] as String? ?? '',
      allProxy: map['allProxy'] as String? ?? '',
      noProxy: map['noProxy'] as String? ?? '',
    );
  }

  static HttpProxy fromJsonString(String raw) {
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

  /// Reads proxy settings from the current process environment variables.
  ///
  /// Looks up `http_proxy`/`HTTP_PROXY`, `https_proxy`/`HTTPS_PROXY`,
  /// `all_proxy`/`ALL_PROXY`, and `no_proxy`/`NO_PROXY`, preferring the
  /// lowercase variant when both are set (following common Unix convention).
  /// [enableProxy] is `true` if any proxy address is found.
  static HttpProxy fromEnvironment() {
    final env = Platform.environment;
    String read(String name) =>
        env[name.toLowerCase()] ?? env[name.toUpperCase()] ?? '';

    final httpProxy = read('http_proxy');
    final httpsProxy = read('https_proxy');
    final allProxy = read('all_proxy');
    final noProxy = read('no_proxy');

    return (
      enableProxy:
          httpProxy.isNotEmpty || httpsProxy.isNotEmpty || allProxy.isNotEmpty,
      httpProxy: httpProxy,
      httpsProxy: httpsProxy,
      allProxy: allProxy,
      noProxy: noProxy,
    );
  }

  /// Whether the proxy is enabled and at least one proxy address is configured.
  bool get isConfigured =>
      enableProxy &&
      (httpProxy.isNotEmpty || httpsProxy.isNotEmpty || allProxy.isNotEmpty);

  /// Returns the effective proxy address for `http://` requests, honoring [allProxy] as fallback.
  String get effectiveHttpProxy => httpProxy.isNotEmpty ? httpProxy : allProxy;

  /// Returns the effective proxy address for `https://` requests, honoring [allProxy] as fallback.
  String get effectiveHttpsProxy =>
      httpsProxy.isNotEmpty ? httpsProxy : allProxy;

  /// The parsed, trimmed list of bypass hosts/domains from [noProxy].
  List<String> get noProxyHosts => noProxy
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  /// Whether [host] should bypass the proxy according to [noProxy].
  bool shouldBypassProxy(String host) {
    final normalized = host.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    for (final entry in noProxyHosts) {
      final rule = entry.toLowerCase();
      if (rule == '*') return true;
      if (normalized == rule || normalized.endsWith('.$rule')) return true;
    }
    return false;
  }
}

/// Codec for [HttpProxy].
class HttpProxyCodec extends SettingsCodec<HttpProxy> {
  @override
  HttpProxy fromJson(String raw) => HttpProxyJson.fromJsonString(raw);

  @override
  String toJson(HttpProxy value) => value.toJsonString();

  @override
  HttpProxy get defaultValue => HttpProxyJson.empty;
}

/// Repository for managing HTTP proxy configuration ([HttpProxy]).
///
/// Storage key: `http_proxy` (when [id] is empty) or `http_proxy_<id>` (when [id] is provided).
///
/// ### `id` Parameter:
/// * **Default (`id: ''`)**: Global/single proxy configuration (key: `http_proxy`).
/// * **Custom (`id: 'node_hk'` or `id: '_task_101'`)**: Multi-proxy pool nodes or per-task/per-user
///   proxy isolation (key: `http_proxy_node_hk` or `http_proxy_task_101`).
///
/// ### Prefix Usage in Real Business Scenarios:
/// Supplying an optional [prefix] allows partitioning proxy configurations:
/// 1. **Multi-Module / App Matrix**:
///    If multiple apps or features share the same database, isolate proxy settings by feature:
///    ```dart
///    final videoProxyRepo = HttpProxyRepository(storage: storage, prefix: 'video_');
///    final aiProxyRepo = HttpProxyRepository(storage: storage, prefix: 'ai_draw_');
///    ```
/// 2. **Environment Separation**:
///    Prevent sandbox/test proxy settings from colliding with production settings:
///    ```dart
///    final devRepo = HttpProxyRepository(storage: storage, prefix: 'dev:');
///    final prodRepo = HttpProxyRepository(storage: storage, prefix: 'prod:');
///    ```
class HttpProxyRepository
    extends
        SettingsRepository<HttpProxy, HttpProxyEventKey, HttpProxyListenerKey> {
  HttpProxyRepository({
    required super.storage,
    String id = '',
    super.prefix,
    super.listeners,
  }) : super(
         key: id.isEmpty
             ? 'http_proxy'
             : (id.startsWith('_') ? 'http_proxy$id' : 'http_proxy_$id'),
         codec: HttpProxyCodec(),
       );

  /// Whether proxying is enabled in the stored configuration.
  bool get isEnabled => loadSettings().enableProxy;

  /// Whether the proxy is enabled and has at least one valid proxy address configured.
  bool get isConfigured => loadSettings().isConfigured;

  /// Enables proxying and saves the configuration to storage.
  ///
  /// Merges the provided fields with [proxy] (if provided) and the existing stored state,
  /// setting `enableProxy: true`.
  ///
  /// After saving, dispatches the `enabled` listeners in sorted order,
  /// followed by the localized [callback] (if provided).
  HttpProxy enable({
    HttpProxy? proxy,
    String? httpProxy,
    String? httpsProxy,
    String? allProxy,
    String? noProxy,
    void Function(HttpProxy proxy)? callback,
  }) {
    final base = proxy ?? loadSettings();
    final merged = base.copyWith(
      enableProxy: true,
      httpProxy: httpProxy,
      httpsProxy: httpsProxy,
      allProxy: allProxy,
      noProxy: noProxy,
    );
    saveSettings(merged);
    dispatch(HttpProxyEventKey.enabled, merged);
    callback?.call(merged);
    return merged;
  }

  /// Disables proxying and saves the configuration to storage.
  ///
  /// By default, preserves configured proxy addresses so proxying can be easily re-enabled.
  /// Set [clearAddresses] to `true` to completely wipe all proxy host addresses.
  ///
  /// After saving, dispatches the `disabled` listeners in sorted order,
  /// followed by the localized [callback] (if provided).
  HttpProxy disable({
    bool clearAddresses = false,
    void Function(HttpProxy proxy)? callback,
  }) {
    final current = loadSettings();
    final merged = current.copyWith(
      enableProxy: false,
      httpProxy: clearAddresses ? '' : current.httpProxy,
      httpsProxy: clearAddresses ? '' : current.httpsProxy,
      allProxy: clearAddresses ? '' : current.allProxy,
      noProxy: clearAddresses ? '' : current.noProxy,
    );
    saveSettings(merged);
    dispatch(HttpProxyEventKey.disabled, merged);
    callback?.call(merged);
    return merged;
  }
}
