part of '../../sqlite_table.dart';

/// Data entity representing a Model Context Protocol (MCP) server configuration
/// in the `_mcpc_` table.
class McpEntity extends TableEntity {
  // -----------------------------------------------------------------
  // Static Column Name Constants
  // -----------------------------------------------------------------
  static const cName = 'name';
  static const cUrl = 'url';
  static const cAuthn = 'authn';
  static const cEnabled = 'enabled';
  static const cPrefix = 'prefix';
  static const cAllowedMode = 'allowedMode';
  static const cAllowedTools = 'allowedTools';
  static const cHeaders = 'headers';

  /// Primary key and unique server name.
  final String name;

  /// Server endpoint URL.
  String url;

  /// Optional authentication credential/token (e.g. "Bearer xxx").
  String? authn;

  /// Whether this tool configuration is active and enabled.
  bool enabled;

  /// Key prefix in flat configuration maps (defaults to e.g. "MCP_SERVER_").
  String? prefix;

  /// Allowed tool invocation mode (e.g. "auto", "any", "none", "validated").
  String? allowedMode;

  /// List of allowed tool names.
  List<String>? allowedTools;

  /// Additional HTTP request headers.
  Map<String, String>? headers;

  McpEntity({
    required this.name,
    required this.url,
    this.authn,
    this.enabled = false,
    this.prefix,
    this.allowedMode,
    this.allowedTools,
    this.headers,
  });

  /// Deserializes a [Map<String, dynamic>] from a SQLite row into an [McpEntity].
  factory McpEntity.fromMap(Map<String, dynamic> map) {
    final rawEnabled = map[cEnabled];
    final enabled = switch (rawEnabled) {
      bool b => b,
      num n => n != 0,
      String s => s.toLowerCase() == 'true' || s == '1',
      _ => false,
    };

    final rawTools = map[cAllowedTools];
    List<String>? allowedTools;
    if (rawTools is String && rawTools.trim().isNotEmpty) {
      final trimmed = rawTools.trim();
      if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) {
            allowedTools = decoded
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList();
          }
        } catch (_) {
          allowedTools = trimmed
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
      } else {
        allowedTools = trimmed
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
    } else if (rawTools is List) {
      allowedTools = rawTools
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final rawHeaders = map[cHeaders];
    Map<String, String>? headers;
    if (rawHeaders != null) {
      String jsonStr;
      if (rawHeaders is List<int>) {
        jsonStr = utf8.decode(rawHeaders);
      } else if (rawHeaders is String) {
        jsonStr = rawHeaders;
      } else {
        jsonStr = rawHeaders.toString();
      }
      if (jsonStr.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(jsonStr);
          if (decoded is Map) {
            headers = decoded.map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            );
          }
        } catch (_) {}
      }
    }

    return McpEntity(
      name: map[cName] as String,
      url: map[cUrl] as String,
      authn: map[cAuthn] as String?,
      enabled: enabled,
      prefix: map[cPrefix] as String?,
      allowedMode: map[cAllowedMode] as String?,
      allowedTools: allowedTools == null || allowedTools.isEmpty
          ? null
          : List.unmodifiable(allowedTools),
      headers: headers == null || headers.isEmpty
          ? null
          : Map.unmodifiable(headers),
    );
  }

  /// Serializes this entity into a SQLite-compatible map.
  @override
  Map<String, dynamic> toMap() => {
    cName: name,
    cUrl: url,
    cAuthn: authn,
    cEnabled: enabled ? 1 : 0,
    cPrefix: prefix,
    cAllowedMode: allowedMode,
    cAllowedTools: allowedTools?.join(','),
    cHeaders: headers != null ? jsonEncode(headers) : null,
  };

  /// Creates a copy with the given fields replaced.
  McpEntity copyWith({
    String? name,
    String? url,
    String? authn,
    bool? enabled,
    String? prefix,
    String? allowedMode,
    List<String>? allowedTools,
    Map<String, String>? headers,
  }) => McpEntity(
    name: name ?? this.name,
    url: url ?? this.url,
    authn: authn ?? this.authn,
    enabled: enabled ?? this.enabled,
    prefix: prefix ?? this.prefix,
    allowedMode: allowedMode ?? this.allowedMode,
    allowedTools: allowedTools ?? this.allowedTools,
    headers: headers ?? this.headers,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is McpEntity &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          url == other.url &&
          authn == other.authn &&
          enabled == other.enabled &&
          prefix == other.prefix &&
          allowedMode == other.allowedMode &&
          _listEquals(allowedTools, other.allowedTools) &&
          _mapEquals(headers, other.headers);

  @override
  int get hashCode => Object.hash(
    name,
    url,
    authn,
    enabled,
    prefix,
    allowedMode,
    allowedTools == null ? null : Object.hashAll(allowedTools!),
    headers == null
        ? null
        : Object.hashAllUnordered(
            headers!.entries.map((e) => Object.hash(e.key, e.value)),
          ),
  );

  @override
  String toString() =>
      'McpEntity(name: $name, url: $url, enabled: $enabled, prefix: $prefix, allowedMode: $allowedMode)';

  static bool _listEquals(List<String>? a, List<String>? b) {
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _mapEquals(Map<String, String>? a, Map<String, String>? b) {
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }
}
