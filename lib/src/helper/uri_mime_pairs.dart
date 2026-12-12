part of '../../sqlite_table.dart';

/// A 2-tuple representing a file resource as `(uri, mimeType)`.
typedef UriMimePair = (String uri, String mimeType);

/// A zero-cost extension type over `List<UriMimePair>` for managing file
/// attachments with bidirectional JSON serialization.
///
/// ### Design Rationale
/// - **Dedicated 2-Tuple**: Tailored specifically for `(uri, mimeType)` pairs.
/// - **Zero Runtime Overhead**: Uses Dart 3's `extension type`, erasing to a
///   standard [List] at compile time.
/// - **Pollution-Free Namespace**: Avoids polluting global types like `String?`
///   or `Map<String, String>` with ad-hoc extension methods, keeping all
///   parsing and encoding scoped within [UriMimePairs].
/// - **Decoupled & Portable**: Completely independent of database entities or
///   ORM layers. Can be exchanged across packages via plain JSON strings or
///   native records.
/// - **Defensive Parsing**: Safely handles `null`, empty strings, and malformed
///   data without throwing. Supports both map (`{"uri": "mime"}`) and tuple
///   array (`[["uri", "mime"]]`) JSON shapes.
///
/// ### Basic Usage
/// ```dart
/// // 1. Create and populate
/// final files = UriMimePairs.empty();
/// files.addPair('file:///tmp/avatar.png', 'image/png');
/// files.add(('https://example.com/spec.pdf', 'application/pdf')); // Standard List.add works as well
///
/// // 2. Serialize to JSON
/// final jsonStr = files.toJsonString();
/// // => {"file:///tmp/avatar.png":"image/png","https://example.com/spec.pdf":"application/pdf"}
///
/// // 3. Deserialize and destructure
/// final restored = UriMimePairs.fromJsonString(jsonStr);
/// for (final (uri, mime) in restored) {
///   print('$uri -> $mime');
/// }
/// ```
///
/// ### Interoperability with [TalkingEntity]
/// [TalkingEntity.reqFiles] and [TalkingEntity.rspFiles] store attachments as JSON strings (`String?`).
/// Use [UriMimePairs] for frictionless encoding and decoding:
///
/// ```dart
/// // Storing in TalkingEntity:
/// final reqAttachments = UriMimePairs.empty()
///   ..addPair('file:///docs/prompt.txt', 'text/plain')
///   ..addPair('file:///images/input.png', 'image/png');
///
/// final entity = TalkingEntity(
///   reqId: 'req_123',
///   reqAt: DateTime.now().toIso8601String(),
///   reqDat: '{}',
///   reqFiles: reqAttachments.toJsonString(),
/// );
///
/// // Reading from TalkingEntity:
/// final files = UriMimePairs.fromJsonString(entity.reqFiles);
/// for (final (uri, mime) in files) {
///   // process each attachment...
/// }
///
/// // Populating rspFiles on response:
/// final rspAttachments = UriMimePairs.empty()
///   ..addPair('file:///outputs/result.pdf', 'application/pdf');
/// entity.rspFiles = rspAttachments.toJsonString();
/// ```
extension type UriMimePairs(List<UriMimePair> _list)
    implements List<UriMimePair> {
  /// Creates an empty [UriMimePairs] collection.
  UriMimePairs.empty() : this([]);

  /// Wraps an existing [UriMimePair] list with zero allocation cost.
  UriMimePairs.fromList(List<UriMimePair> list) : this(list);

  /// Safely deserializes a JSON string into [UriMimePairs].
  ///
  /// Returns an empty collection if [jsonStr] is `null`, empty, or invalid.
  /// Automatically accepts both JSON formats:
  /// - Map object: `{"file://...": "image/png"}`
  /// - 2D array: `[["file://...", "image/png"]]`
  factory UriMimePairs.fromJsonString(String? jsonStr) {
    if (jsonStr == null || jsonStr.trim().isEmpty) {
      return UriMimePairs.empty();
    }
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is Map) {
        return UriMimePairs(
          decoded.entries
              .map((e) => (e.key.toString(), e.value.toString()))
              .toList(),
        );
      } else if (decoded is List) {
        return UriMimePairs([
          for (final item in decoded)
            if (item is List && item.length >= 2)
              (item[0].toString(), item[1].toString()),
        ]);
      }
    } catch (_) {}
    return UriMimePairs.empty();
  }

  /// Creates [UriMimePairs] from a `Map<String, String>` where keys are URIs and values are MIME types.
  factory UriMimePairs.fromMap(Map<String, String>? map) {
    if (map == null || map.isEmpty) return UriMimePairs.empty();
    return UriMimePairs(map.entries.map((e) => (e.key, e.value)).toList());
  }

  /// Appends a new `(uri, mimeType)` pair to the collection.
  void addPair(String uri, String mimeType) {
    _list.add((uri, mimeType));
  }

  /// Converts the collection to a `Map<String, String>` mapping URIs to MIME types.
  Map<String, String> toMap() => {for (final (uri, mime) in _list) uri: mime};

  /// Serializes the collection to a compact JSON object string.
  ///
  /// Example: `{"file:///a.png":"image/png","http://b.pdf":"application/pdf"}`
  String toJsonString() => jsonEncode(toMap());

  /// Converts the collection to a nested list of 2-element string arrays: `[[uri, mimeType], ...]`.
  List<List<String>> toTuples() => [
    for (final (uri, mime) in _list) [uri, mime],
  ];

  /// Serializes the collection to a JSON array of 2-element tuples.
  ///
  /// Example: `[["file:///a.png","image/png"],["http://b.pdf","application/pdf"]]`
  String toTupleJsonString() => jsonEncode(toTuples());
}
