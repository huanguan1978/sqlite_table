part of '../../sqlite_table.dart';

/// Typed lifecycle events published by [AnnouncementRepository].
///
/// Applications may subclass this type to introduce their own announcement
/// events without sharing an event namespace with another domain.
class AnnouncementEventKey implements EventKey {
  const AnnouncementEventKey(this.id);

  @override
  final String id;

  static const muted = AnnouncementEventKey('muted');
  static const unmuted = AnnouncementEventKey('unmuted');
  static const updated = AnnouncementEventKey('updated');

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is AnnouncementEventKey &&
      other.id == id;

  @override
  int get hashCode => Object.hash(runtimeType, id);
}

/// Typed listener registration keys for [AnnouncementRepository].
///
/// Applications may subclass this type to add ordered announcement listeners.
class AnnouncementListenerKey implements ListenerKey {
  const AnnouncementListenerKey(this.id);

  @override
  final String id;

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      other is AnnouncementListenerKey &&
      other.id == id;

  @override
  int get hashCode => Object.hash(runtimeType, id);
}

/// # Server Announcements & Client DND Preferences Architecture (`Announcement`)
///
/// This library provides a lightweight, backend-agnostic announcement visibility preference
/// and Do Not Disturb (DND) management framework for Dart backend services and Flutter/multi-platform
/// client applications.
///
/// Built on top of the strongly-typed [Announcement] record and the [SettingsRepository] abstraction,
/// it seamlessly merges server-issued broadcast payloads (`id`, `title`, `text`) with client-side
/// user preferences (`isdnd`, `dnduntil`), while supporting reactive lifecycle management.
///
/// ---
///
/// ## Design Scope
///
/// This is a lightweight client-side announcement state wrapper, not a complete
/// announcement domain model. The server remains the source of truth for which
/// announcements exist and are delivered.
///
/// The stable display contract is `id`, `title`, and `text`. [payload] is an
/// optional JSON-encoded extension payload for application-specific metadata
/// and behavior; this library persists it but does not interpret it. Server-side
/// concerns such as audience, publication, expiry, priority, and navigation
/// remain application-defined.
///
/// Client-only DND preferences (`isdnd`, `dnduntil`) are intentionally stored
/// alongside the server payload to keep integration and persistence concise.
///
/// ---
///
/// ## Architectural Layers & Topology
///
/// 1. **Value Record ([Announcement])**:
///    A pure, immutable Dart 3 record `({String id, bool isdnd, String title, String text, String payload, String dnduntil})`.
///    Zero runtime garbage collection overhead and naturally immutable.
///
/// 2. **Evaluation & Serialization ([AnnouncementJson])**:
///    Provides JSON conversion, dual-format expiration checks ([isExpired] supporting ISO-8601 timestamps
///    and epoch milliseconds), mute evaluation ([isMuted]), and user visibility filtering ([shouldNotify]).
///
/// 3. **Persistence Gateway ([AnnouncementRepository])**:
///    Extends [SettingsRepository] using an abstracted [SettingsStorage] backend (e.g. built-in SQLite
///    [KVStoreSettingsStorage], Flutter `SharedPreferences`, or secure keystores).
///    Exposes high-level [mute], [unmute], and [applyServerUpdate] facades.
///
/// ---
///
/// ## Two-Tier Callback Architecture (Injected Listeners vs. Action Callbacks)
///
/// In real-world client-side applications, updating notification preferences triggers diverse side effects
/// (e.g. updating badge counters, scheduling or cancelling local device alarms, logging analytics events).
/// This framework implements an explicit **Two-Tier Callback Architecture**:
///
/// ### Tier 1: Named Lifecycle Listeners ([Listeners])
/// Registered in an external [NamedListeners] instance and injected at repository initialization:
/// - **Decoupled Integration**: Allows UI badge notifiers, local alarm schedulers, and analytics to observe state transitions independently.
/// - **Deterministic Ordering**: Listeners execute in lexicographical order by key (e.g. `'_01_badge'` -> `'_10_alarm'` -> `'_99_analytics'`).
/// - **Lifecycle Safe**: Returns a disposer closure `void Function()` for clean unregistration and memory leak prevention.
///
/// The repository publishes these event keys:
///
/// | Event key | Dispatched by | Value |
/// | --- | --- | --- |
/// | `muted` | [mute] | The updated [Announcement] |
/// | `unmuted` | [unmute] | The updated [Announcement] |
/// | `updated` | [applyServerUpdate] | The merged [Announcement] |
///
/// Listener keys are sorted lexicographically. A repeated listener key
/// replaces the previous registration, while its older disposer cannot remove
/// the replacement. Dispatch uses a snapshot; an exception stops remaining
/// listeners and prevents the local `callback` from running.
///
/// ### Standard and Application Events
/// The repository automatically dispatches only the standard constants in
/// [AnnouncementEventKey]. Each constant already owns its event [EventKey.id],
/// so registration uses `AnnouncementEventKey.muted` rather than a raw string.
/// Applications may subclass both key types for their own event domain, but
/// application-defined events are explicitly dispatched through the shared
/// [NamedListeners] instance rather than by this repository.
///
/// ```dart
/// class AppAnnouncementEventKey extends AnnouncementEventKey {
///   const AppAnnouncementEventKey(super.id);
///   static const opened = AppAnnouncementEventKey('opened');
/// }
///
/// class AppAnnouncementListenerKey extends AnnouncementListenerKey {
///   const AppAnnouncementListenerKey(super.id);
///   static const analytics = AppAnnouncementListenerKey('_99_analytics');
/// }
///
/// announcementListeners.add(
///   AppAnnouncementEventKey.opened,
///   AppAnnouncementListenerKey.analytics,
///   onAnnouncementOpened,
/// );
/// announcementListeners.dispatch(AppAnnouncementEventKey.opened, announcement);
/// ```
///
/// ### Tier 2: Action-Level Feedback (Return Value & `callback` in [mute], [unmute], and [applyServerUpdate])
/// Handled directly at the invocation site:
/// - [mute], [unmute], and [applyServerUpdate] synchronously return the latest [Announcement] record.
/// - An optional [callback] parameter is available for immediate UI feedback (e.g. Toast messages, snackbars).
///
/// ---
///
/// ## Incremental Merge & DND Policy
///
/// - **Server Payload Sync ([applyServerUpdate])**:
///   Updates server content while preserving the user's existing `isdnd` and
///   `dnduntil` preferences for the same non-empty announcement `id`. A
///   different non-empty `id` represents a new announcement and resets the
///   DND preferences and omitted payload.
///
/// - **Flexible Mute Options ([mute])**:
///   - *Permanent Mute*: Omit parameters `mute()` to mute indefinitely (`isdnd: true, dnduntil: ''`).
///   - *Timed Mute*: Pass `duration` (e.g. `Duration(days: 7)`) or `until` timestamp to mute until a specific deadline.
///
/// ---
///
/// ## Execution Lifecycle
///
/// Calling [mute], [unmute], or [applyServerUpdate] executes in strict deterministic order:
/// ```text
/// 1. State Computation & ID Hydration (copyWith)
///    ↓
/// 2. Persistence via SettingsStorage (saveSettings)
///    ↓
/// 3. Injected Lifecycle Listeners in Sorted Key Order
///    ↓
/// 4. Localized Invocation Callback (callback)
///    ↓
/// 5. Return latest Announcement record
/// ```
///
/// ---
///
/// ## End-to-End Usage Example
///
/// ```dart
/// // 1. Infrastructure Setup (e.g. in main.dart)
/// final storage = KVStoreSettingsStorage(kvStoreRepository);
///
/// // 2. Post-runApp / Module Initialization: Register Named Listeners
/// final announcementListeners = NamedListeners<Announcement, AnnouncementEventKey, AnnouncementListenerKey>();
/// final announcementRepo = AnnouncementRepository(
///   storage: storage,
///   id: 'sys_maintenance',
///   listeners: announcementListeners,
/// );
/// announcementListeners.add(AnnouncementEventKey.muted, const AnnouncementListenerKey('_01_badge'), (announcement) {
///   badgeNotifier.value = calculateUnreadCount();
/// });
/// announcementListeners.add(AnnouncementEventKey.muted, const AnnouncementListenerKey('_10_alarm'), (announcement) {
///   localNotificationPlugin.cancel(announcement.id);
/// });
/// announcementListeners.add(AnnouncementEventKey.updated, const AnnouncementListenerKey('_01_badge'), (announcement) {
///   badgeNotifier.value = calculateUnreadCount();
/// });
///
/// // 3. Sync Server Payload:
/// announcementRepo.applyServerUpdate(
///   title: 'Scheduled Maintenance',
///   text: 'Servers will undergo maintenance tonight from 2 AM to 4 AM.',
///   payload: '{"action":"open_url","url":"https://status.example.com"}',
/// );
///
/// // 4. User Action: Mute for 7 days
/// announcementRepo.mute(
///   duration: const Duration(days: 7),
///   callback: (a) => showToast('Muted until ${a.dnduntil}'),
/// );
///
/// // 5. Check if notification should be surfaced:
/// if (announcementRepo.shouldNotify()) {
///   showAnnouncementBanner(announcementRepo.loadSettings());
/// }
/// ```
///
/// Properties:
/// * [id]: Unique identifier assigned by the server (e.g. `yyyyMMddHHmmss`, UUID, or custom tag).
/// * [isdnd]: Whether the user opted to mute ("Do Not Disturb") this announcement.
/// * [title]: Announcement title.
/// * [text]: Announcement body, may contain Markdown.
/// * [payload]: JSON-encoded, application-defined extension data.
/// * [dnduntil]: ISO 8601 timestamp or epoch millis until which [isdnd] remains active (empty for permanent).
typedef Announcement = ({
  /// Unique identifier (e.g. server timestamp string `yyyyMMddHHmmss`, UUID, or custom tag).
  String id,

  /// Whether the user opted to mute this announcement.
  bool isdnd,

  /// Announcement title.
  String title,

  /// Announcement body, may contain Markdown.
  String text,

  /// JSON-encoded, application-defined extension data.
  String payload,

  /// ISO 8601 timestamp or epoch millis until which [isdnd] remains in effect (empty for permanent).
  String dnduntil,
});

/// JSON helpers and convenience accessors for the [Announcement] record.
extension AnnouncementJson on Announcement {
  static const Announcement empty = (
    id: '',
    isdnd: false,
    title: '',
    text: '',
    payload: '',
    dnduntil: '',
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'isdnd': isdnd,
    'title': title,
    'text': text,
    'payload': payload,
    'dnduntil': dnduntil,
  };

  Announcement copyWith({
    String? id,
    bool? isdnd,
    String? title,
    String? text,
    String? payload,
    String? dnduntil,
  }) {
    return (
      id: id ?? this.id,
      isdnd: isdnd ?? this.isdnd,
      title: title ?? this.title,
      text: text ?? this.text,
      payload: payload ?? this.payload,
      dnduntil: dnduntil ?? this.dnduntil,
    );
  }

  String toJsonString() => jsonEncode(toMap());

  static Announcement fromMap(Map<String, dynamic> map) {
    return (
      id: map['id']?.toString() ?? '',
      isdnd: map['isdnd'] as bool? ?? false,
      title: map['title'] as String? ?? '',
      text: map['text'] as String? ?? '',
      payload: map['payload'] as String? ?? '',
      dnduntil: (map['dnduntil'] ?? map['expired']) as String? ?? '',
    );
  }

  static Announcement fromJsonString(String raw) {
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

  /// Whether the DND period has expired compared to [now] (defaults to `DateTime.now()`).
  ///
  /// Returns `false` when [dnduntil] is empty (indicating an indefinite / permanent mute).
  bool isExpired([DateTime? now]) {
    final str = dnduntil.trim();
    if (str.isEmpty) return false;
    final parsed = DateTime.tryParse(str);
    if (parsed != null) {
      return (now ?? DateTime.now()).isAfter(parsed);
    }
    final millis = int.tryParse(str);
    if (millis != null) {
      final date = DateTime.fromMillisecondsSinceEpoch(millis);
      return (now ?? DateTime.now()).isAfter(date);
    }
    return false;
  }

  /// Whether this announcement is currently muted (i.e. [isdnd] is true and not yet [isExpired]).
  bool isMuted([DateTime? now]) => isdnd && !isExpired(now);

  /// Whether this announcement should currently be surfaced to the user.
  bool shouldNotify([DateTime? now]) => !isMuted(now);
}

/// Codec for [Announcement].
class AnnouncementCodec extends SettingsCodec<Announcement> {
  @override
  Announcement fromJson(String raw) => AnnouncementJson.fromJsonString(raw);

  @override
  String toJson(Announcement value) => value.toJsonString();

  @override
  Announcement get defaultValue => AnnouncementJson.empty;
}

/// Repository for managing announcement preferences and DND lifecycle ([Announcement]).
///
/// Storage key: `notification` (when [id] is empty) or `notification_<id>` (when [id] is provided).
///
/// ### `id` Parameter:
/// * **Default (`id: ''`)**: Used for single/global notification mode (key: `notification`).
/// * **Custom (`id: '20260912103000'` or `id: '_msg1'`)**: Used for managing collections/lists
///   of notifications by unique identifier (key: `notification_20260912103000` or `notification_msg1`).
class AnnouncementRepository
    extends
        SettingsRepository<
          Announcement,
          AnnouncementEventKey,
          AnnouncementListenerKey
        > {
  AnnouncementRepository({
    required super.storage,
    this.id = '',
    super.prefix,
    super.listeners,
  }) : super(
         key: id.isEmpty
             ? 'notification'
             : (id.startsWith('_') ? 'notification$id' : 'notification_$id'),
         codec: AnnouncementCodec(),
       );

  /// The unique announcement identifier managed by this repository (empty for global announcement).
  final String id;

  /// Loads current settings, ensuring [Announcement.id] is hydrated with [id] if empty.
  Announcement get currentAnnouncement {
    final current = loadSettings();
    if (current.id.isEmpty && id.isNotEmpty) {
      return current.copyWith(id: id);
    }
    return current;
  }

  /// Whether this announcement is currently muted.
  bool isMuted([DateTime? now]) => currentAnnouncement.isMuted(now);

  /// Whether this announcement should currently be surfaced to the user.
  bool shouldNotify([DateTime? now]) => currentAnnouncement.shouldNotify(now);

  /// Merges an incoming server fragment (`title`, `text`, optional `payload`,
  /// and optional `id`) with the locally persisted [Announcement].
  ///
  /// For the same announcement, the user's existing [Announcement.isdnd] and
  /// [Announcement.dnduntil] preferences are preserved. A non-empty [id] that
  /// differs from the persisted ID starts a new announcement with DND disabled
  /// and no expiration or inherited payload.
  ///
  /// After saving, dispatches the `updated` listeners in sorted order,
  /// followed by the localized [callback] (if provided).
  Announcement applyServerUpdate({
    String? id,
    required String title,
    required String text,
    String? payload,
    void Function(Announcement announcement)? callback,
  }) {
    final current = loadSettings();
    final incomingId = id?.trim();
    final hasIncomingId = incomingId != null && incomingId.isNotEmpty;
    final effectiveId = hasIncomingId
        ? incomingId
        : (current.id.isNotEmpty ? current.id : this.id);
    final isNewAnnouncement = hasIncomingId && incomingId != current.id;
    final base = isNewAnnouncement ? AnnouncementJson.empty : current;
    final merged = base.copyWith(
      id: effectiveId,
      title: title,
      text: text,
      payload: payload,
    );
    saveSettings(merged);
    dispatch(AnnouncementEventKey.updated, merged);
    callback?.call(merged);
    return merged;
  }

  /// Marks this announcement as muted and saves the configuration to storage.
  ///
  /// - Pass [duration] to mute for a relative duration (e.g. `Duration(days: 7)`).
  /// - Pass [until] to mute until a specific deadline.
  /// - Omit both for an indefinite / permanent mute.
  ///
  /// After saving, dispatches the `muted` listeners in sorted order,
  /// followed by the localized [callback] (if provided).
  Announcement mute({
    DateTime? until,
    Duration? duration,
    void Function(Announcement announcement)? callback,
  }) {
    final current = loadSettings();
    final effectiveId = current.id.isNotEmpty ? current.id : id;
    final expireTime =
        until ?? (duration != null ? DateTime.now().add(duration) : null);

    final merged = current.copyWith(
      id: effectiveId,
      isdnd: true,
      dnduntil: expireTime?.toIso8601String() ?? '',
    );
    saveSettings(merged);
    dispatch(AnnouncementEventKey.muted, merged);
    callback?.call(merged);
    return merged;
  }

  /// Clears the mute state for this announcement, and saves the result.
  ///
  /// After saving, dispatches the `unmuted` listeners in sorted order,
  /// followed by the localized [callback] (if provided).
  Announcement unmute({void Function(Announcement announcement)? callback}) {
    final current = loadSettings();
    final effectiveId = current.id.isNotEmpty ? current.id : id;
    final merged = current.copyWith(
      id: effectiveId,
      isdnd: false,
      dnduntil: '',
    );
    saveSettings(merged);
    dispatch(AnnouncementEventKey.unmuted, merged);
    callback?.call(merged);
    return merged;
  }
}
