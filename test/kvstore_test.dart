import 'package:sqlite_table/sqlite_table.dart';
import 'package:test/test.dart';

class _TestEventKey implements EventKey {
  const _TestEventKey(this.id);

  @override
  final String id;

  static const changed = _TestEventKey('changed');
}

class _TestListenerKey implements ListenerKey {
  const _TestListenerKey(this.id);

  @override
  final String id;

  static const first = _TestListenerKey('_01');
  static const second = _TestListenerKey('_02');
  static const tenth = _TestListenerKey('_10');
}

class _AppAnnouncementEventKey extends AnnouncementEventKey {
  const _AppAnnouncementEventKey(super.id);
}

class _AppAnnouncementListenerKey extends AnnouncementListenerKey {
  const _AppAnnouncementListenerKey(super.id);
}

void main() {
  late DbHandler dbh;
  late KVStoreRepository store;

  setUp(() {
    dbh = DbHandler.inMemory();
    dbh.initData(initSqls: initSqls);
    store = KVStoreRepository(dbh);
  });

  tearDown(() {
    store.dispose();
    dbh.close();
  });

  group('KVStoreRepository Basic NoSQL Operations', () {
    test('set, get, and has operations', () {
      expect(store.has('user:101'), isFalse);
      expect(store.get('user:101'), isNull);

      // Store Map
      store.set('user:101', {'name': 'Alice', 'age': 30});
      expect(store.has('user:101'), isTrue);
      expect(store.get('user:101'), equals({'name': 'Alice', 'age': 30}));

      // Store Primitive & List
      store.set('count', 42);
      store.set('tags', ['dart', 'sqlite', 'nosql']);
      expect(store.get('count'), equals(42));
      expect(store.get('tags'), equals(['dart', 'sqlite', 'nosql']));

      // Overwrite value
      store.set('count', 100);
      expect(store.get('count'), equals(100));
    });

    test('del operation', () {
      store.set('temp:key', 'to be deleted');
      expect(store.has('temp:key'), isTrue);

      store.del('temp:key');
      expect(store.has('temp:key'), isFalse);
      expect(store.get('temp:key'), isNull);
    });

    test('keys retrieval', () {
      store.set('k1', 1);
      store.set('k2', 2);
      store.set('k3', 3);

      final allKeys = store.keys();
      expect(allKeys, containsAll(['k1', 'k2', 'k3']));
      expect(allKeys.length, equals(3));
    });

    test('getAs with pattern matching', () {
      store.set('user:201', {'name': 'Bob', 'role': 'admin'});

      final role = store.getAs<String>('user:201', (key, value) {
        if (value case {'role': String r}) {
          return r;
        }
        return 'unknown';
      });

      expect(role, equals('admin'));
      expect(store.getAs<String>('nonexistent', (k, v) => 'fallback'), isNull);
    });
  });

  group('KVStoreRepository Enhanced Key Matching', () {
    setUp(() {
      store.set('user:1001', {'name': 'Alice'});
      store.set('user:1002', {'name': 'Bob'});
      store.set('user:2001', {'name': 'Charlie'});
      store.set('session:token_abc', {'active': true});
      store.set('session:token_xyz', {'active': false});
      store.set('config_prod', {'env': 'prod'});
      store.set('config_dev', {'env': 'dev'});
    });

    test('globKeys matches Unix glob patterns', () {
      // Prefix matching (index optimized)
      expect(
        store.globKeys('user:*'),
        unorderedEquals(['user:1001', 'user:1002', 'user:2001']),
      );
      expect(
        store.globKeys('user:100[1-2]'),
        unorderedEquals(['user:1001', 'user:1002']),
      );
      expect(store.globKeys('session:*_abc'), equals(['session:token_abc']));
    });

    test('likeKeys matches SQL LIKE patterns', () {
      expect(
        store.likeKeys('config_%'),
        unorderedEquals(['config_prod', 'config_dev']),
      );
      expect(
        store.likeKeys('%token%'),
        unorderedEquals(['session:token_abc', 'session:token_xyz']),
      );
      // Case insensitive check
      expect(
        store.likeKeys('USER:%'),
        unorderedEquals(['user:1001', 'user:1002', 'user:2001']),
      );
    });

    test('regexKeys matches Regular Expressions', () {
      // 4-digit user ids
      expect(
        store.regexKeys(r'^user:\d{4}$'),
        unorderedEquals(['user:1001', 'user:1002', 'user:2001']),
      );
      // Starting with 1
      expect(
        store.regexKeys(r'^user:1\d{3}$'),
        unorderedEquals(['user:1001', 'user:1002']),
      );
      // Alternation
      expect(
        store.regexKeys(r'config_(prod|dev)$'),
        unorderedEquals(['config_prod', 'config_dev']),
      );
    });
  });

  group('KVStoreRepository TableRepository Integration', () {
    test('batch findIn and deleteIn', () {
      store.set('item:1', 'A');
      store.set('item:2', 'B');
      store.set('item:3', 'C');

      final entities = store.findIn('key', ['item:1', 'item:3']);
      expect(
        entities.map((e) => e.value).toList(),
        unorderedEquals(['A', 'C']),
      );

      final deleted = store.deleteIn('key', ['item:1', 'item:2']);
      expect(deleted, equals(2));
      expect(store.has('item:1'), isFalse);
      expect(store.has('item:2'), isFalse);
      expect(store.has('item:3'), isTrue);
    });

    test('findAll returns all KVStoreEntity items', () {
      store.set('a', 1);
      store.set('b', 2);
      final all = store.findAll();
      expect(all.length, equals(2));
      expect(all.any((e) => e.key == 'a' && e.value == 1), isTrue);
    });
  });

  group('KVStoreSettingsStorage & SettingsRepository Integration', () {
    test('KVStoreSettingsStorage loads and saves string correctly', () async {
      final storage = KVStoreSettingsStorage(store);
      expect(storage.containsKey('pref:theme'), isFalse);
      expect(storage.loadString('pref:theme'), isNull);

      final success = await storage.saveString('pref:theme', 'dark');
      expect(success, isTrue);
      expect(storage.containsKey('pref:theme'), isTrue);
      expect(storage.loadString('pref:theme'), equals('dark'));

      final removed = await storage.remove('pref:theme');
      expect(removed, isTrue);
      expect(storage.containsKey('pref:theme'), isFalse);
      expect(storage.loadString('pref:theme'), isNull);
    });

    test(
      'TrialAuthRepository & ProAuthRepository work seamlessly with KVStoreSettingsStorage',
      () async {
        final storage = KVStoreSettingsStorage(store);
        final trialRepo = TrialAuthRepository(storage: storage, prefix: 'app_');
        final proRepo = ProAuthRepository(storage: storage, prefix: 'app_');

        expect(trialRepo.hasSettings(), isFalse);
        expect(trialRepo.loadSettings(), equals(HttpAuthJson.empty));
        expect(trialRepo.isExpired(), isTrue);
        expect(trialRepo.isValid(), isFalse);

        expect(proRepo.hasSettings(), isFalse);
        expect(proRepo.loadSettings(), equals(HttpAuthJson.empty));

        // Save Trial Auth (expired date in the past)
        final trialSaved = await trialRepo.saveSettings((
          devid: 'd1',
          token: 'tok_trial',
          expried: '2020-01-01',
          raw: '{"code": 200, "msg": "trial expired"}',
        ));
        expect(trialSaved, isTrue);
        expect(trialRepo.hasSettings(), isTrue);
        expect(trialRepo.isExpired(), isTrue);
        expect(trialRepo.isValid(), isFalse);

        // Save Pro Auth (future expiration)
        final proSaved = await proRepo.saveSettings((
          devid: 'd1',
          token: 'tok_pro',
          expried: '2099-12-31',
          raw: '{"code": 200, "tier": "pro_max"}',
        ));
        expect(proSaved, isTrue);
        expect(proRepo.hasSettings(), isTrue);
        expect(proRepo.isExpired(), isFalse);
        expect(proRepo.isValid(), isTrue);

        // Verify keys and isolation in KVStore
        expect(store.has('app_trial_auth'), isTrue);
        expect(store.has('app_pro_auth'), isTrue);
        expect(store.has('trial_auth'), isFalse);
        expect(store.has('pro_auth'), isFalse);

        final trialAuth = trialRepo.loadSettings();
        expect(trialAuth.token, equals('tok_trial'));
        expect(trialAuth.raw.isNotEmpty, isTrue);
        expect(trialAuth.raw, contains('trial expired'));

        final proAuth = proRepo.loadSettings();
        expect(proAuth.token, equals('tok_pro'));
        expect(proAuth.raw.isNotEmpty, isTrue);
        expect(proAuth.raw, contains('pro_max'));

        // Test removeSettings on trialRepo does not affect proRepo
        final trialCleared = await trialRepo.removeSettings();
        expect(trialCleared, isTrue);
        expect(trialRepo.hasSettings(), isFalse);
        expect(trialRepo.loadSettings(), equals(HttpAuthJson.empty));
        expect(trialRepo.loadSettings().raw, isEmpty);
        expect(store.has('app_trial_auth'), isFalse);

        expect(proRepo.hasSettings(), isTrue);
        expect(proRepo.isValid(), isTrue);
        expect(store.has('app_pro_auth'), isTrue);

        // Test login with named listeners and localized callback
        HttpAuth? repoLoginCalled;
        HttpAuth? repoLogoutCalled;
        HttpAuth? localCallbackCalled;

        final callbackListeners =
            NamedListeners<HttpAuth, HttpAuthEventKey, HttpAuthListenerKey>();
        final callbackRepo = ProAuthRepository(
          storage: storage,
          prefix: 'cb_',
          listeners: callbackListeners,
        );
        callbackListeners.add(
          HttpAuthEventKey.loggedIn,
          const HttpAuthListenerKey('_01_cb'),
          (auth) => repoLoginCalled = auth,
        );
        callbackListeners.add(
          HttpAuthEventKey.loggedOut,
          const HttpAuthListenerKey('_01_cb'),
          (auth) => repoLogoutCalled = auth,
        );

        final loginResult = callbackRepo.login(
          devid: 'd_cb',
          token: 'tok_cb',
          expried: '2099-12-31',
          callback: (auth) => localCallbackCalled = auth,
        );

        expect(loginResult.token, equals('tok_cb'));
        expect(repoLoginCalled, isNotNull);
        expect(repoLoginCalled?.token, equals('tok_cb'));
        expect(localCallbackCalled, isNotNull);
        expect(localCallbackCalled?.token, equals('tok_cb'));
        expect(callbackRepo.isValid(), isTrue);

        // Test logout with named listeners and localized callback
        localCallbackCalled = null;
        final logoutResult = callbackRepo.logout(
          callback: (auth) => localCallbackCalled = auth,
        );

        expect(logoutResult.expried, isEmpty);
        expect(repoLogoutCalled, isNotNull);
        expect(repoLogoutCalled?.expried, isEmpty);
        expect(localCallbackCalled, isNotNull);
        expect(localCallbackCalled?.expried, isEmpty);
        expect(callbackRepo.isExpired(), isTrue);

        // Test existing proRepo login with partial named parameters
        proRepo.login(token: 'tok_pro_v2', expried: '2099-12-31');
        expect(proRepo.loadSettings().token, equals('tok_pro_v2'));
        expect(proRepo.loadSettings().devid, equals('d1')); // preserved
        expect(proRepo.loadSettings().raw, contains('pro_max')); // preserved
        expect(proRepo.isValid(), isTrue);

        // Test logout
        proRepo.logout();
        expect(proRepo.isExpired(), isTrue);
        expect(proRepo.isValid(), isFalse);
        expect(
          proRepo.loadSettings().token,
          equals('tok_pro_v2'),
        ); // preserved by default

        // Test login with full auth and override
        proRepo.login(
          auth: (
            devid: 'd2',
            token: 'tok_new',
            expried: '2099-01-01',
            raw: '{"tier":"vip"}',
          ),
          devid: 'd_override',
        );
        final currentAuth = proRepo.loadSettings();
        expect(currentAuth.devid, equals('d_override'));
        expect(currentAuth.token, equals('tok_new'));
        expect(currentAuth.raw, equals('{"tier":"vip"}'));
        expect(proRepo.isValid(), isTrue);

        // Test custom id isolation in ProAuthRepository & TrialAuthRepository
        final user101Pro = ProAuthRepository(storage: storage, id: 'user_101');
        final user102Pro = ProAuthRepository(storage: storage, id: '_user_102');
        user101Pro.login(
          devid: 'd101',
          token: 'tok_101',
          expried: '2099-12-31',
        );
        user102Pro.login(
          devid: 'd102',
          token: 'tok_102',
          expried: '2099-12-31',
        );

        expect(store.has('pro_auth_user_101'), isTrue);
        expect(store.has('pro_auth_user_102'), isTrue);
        expect(user101Pro.loadSettings().token, equals('tok_101'));
        expect(user102Pro.loadSettings().token, equals('tok_102'));

        // Test named, ordered listeners & lifecycle disposer
        final orderLog = <String>[];
        final authListeners =
            NamedListeners<HttpAuth, HttpAuthEventKey, HttpAuthListenerKey>();
        final multiListenerRepo = ProAuthRepository(
          storage: storage,
          prefix: 'listener_test_',
          listeners: authListeners,
        );

        final cancelAnalytics = authListeners.add(
          HttpAuthEventKey.loggedIn,
          const HttpAuthListenerKey('_99_analytics'),
          (auth) {
            orderLog.add('analytics_99');
          },
        );

        authListeners.add(
          HttpAuthEventKey.loggedIn,
          const HttpAuthListenerKey('_01_session'),
          (auth) => orderLog.add('session_01'),
        );

        authListeners.add(
          HttpAuthEventKey.loggedIn,
          const HttpAuthListenerKey('_10_user_info'),
          (auth) => orderLog.add('user_info_10'),
        );

        expect(
          authListeners.keys(HttpAuthEventKey.loggedIn).map((key) => key.id),
          equals(['_01_session', '_10_user_info', '_99_analytics']),
        );

        multiListenerRepo.login(
          devid: 'd_order',
          token: 'tok_order',
          expried: '2099-12-31',
        );
        expect(
          orderLog,
          equals(['session_01', 'user_info_10', 'analytics_99']),
        );

        // Test remove listener via disposer
        cancelAnalytics();
        expect(
          authListeners.keys(HttpAuthEventKey.loggedIn).map((key) => key.id),
          equals(['_01_session', '_10_user_info']),
        );

        orderLog.clear();
        multiListenerRepo.login(
          devid: 'd_order',
          token: 'tok_order_v2',
          expried: '2099-12-31',
        );
        expect(orderLog, equals(['session_01', 'user_info_10']));

        // Test remove listener by key
        final removed = authListeners.remove(
          HttpAuthEventKey.loggedIn,
          const HttpAuthListenerKey('_01_session'),
        );
        expect(removed, isTrue);
        expect(
          authListeners.keys(HttpAuthEventKey.loggedIn).map((key) => key.id),
          equals(['_10_user_info']),
        );
      },
    );

    test(
      'NamedListeners orders, replaces, and safely disposes registrations',
      () {
        final listeners =
            NamedListeners<int, _TestEventKey, _TestListenerKey>();
        final calls = <String>[];

        final oldDisposer = listeners.add(
          _TestEventKey.changed,
          _TestListenerKey.first,
          (_) => calls.add('old'),
        );
        listeners.add(
          _TestEventKey.changed,
          _TestListenerKey.tenth,
          (_) => calls.add('ten'),
        );
        listeners.add(
          _TestEventKey.changed,
          _TestListenerKey.first,
          (_) => calls.add('new'),
        );

        expect(
          listeners.keys(_TestEventKey.changed).map((key) => key.id),
          equals(['_01', '_10']),
        );
        oldDisposer();
        expect(
          listeners.keys(_TestEventKey.changed).map((key) => key.id),
          equals(['_01', '_10']),
        );

        listeners.dispatch(_TestEventKey.changed, 1);
        expect(calls, equals(['new', 'ten']));

        expect(
          () => listeners.dispatch(_TestEventKey.changed, 2),
          returnsNormally,
        );
      },
    );

    test('NamedListeners stops dispatch when a listener throws', () {
      final listeners = NamedListeners<int, _TestEventKey, _TestListenerKey>();
      final calls = <String>[];
      listeners.add(_TestEventKey.changed, _TestListenerKey.first, (_) {
        calls.add('first');
        throw StateError('listener failed');
      });
      listeners.add(
        _TestEventKey.changed,
        _TestListenerKey.second,
        (_) => calls.add('second'),
      );

      expect(
        () => listeners.dispatch(_TestEventKey.changed, 1),
        throwsA(isA<StateError>()),
      );
      expect(calls, equals(['first']));
    });

    test(
      'AnnouncementRepository with default and custom id, listeners, and mute options',
      () async {
        final storage = KVStoreSettingsStorage(store);

        final globalNotif = AnnouncementRepository(storage: storage);
        final notificationListeners =
            NamedListeners<
              Announcement,
              AnnouncementEventKey,
              AnnouncementListenerKey
            >();
        final itemNotif1 = AnnouncementRepository(
          storage: storage,
          id: '202609121000',
          listeners: notificationListeners,
        );
        final itemNotif2 = AnnouncementRepository(
          storage: storage,
          id: '_item2',
        );

        // Test named listeners on itemNotif1
        final events = <String>[];
        final cancelUpdated = notificationListeners.add(
          AnnouncementEventKey.updated,
          const AnnouncementListenerKey('_01_badge'),
          (n) {
            events.add('updated_${n.id}');
          },
        );
        notificationListeners.add(
          AnnouncementEventKey.muted,
          const AnnouncementListenerKey('_01_badge'),
          (n) {
            events.add('muted_${n.id}');
          },
        );
        notificationListeners.add(
          AnnouncementEventKey.unmuted,
          const AnnouncementListenerKey('_01_badge'),
          (n) {
            events.add('unmuted_${n.id}');
          },
        );

        // Apply server updates
        globalNotif.applyServerUpdate(
          title: 'Global Notice',
          text: 'Hello All',
          payload: '{"audience":"all"}',
        );
        itemNotif1.applyServerUpdate(title: 'Order Notice', text: 'Shipped');
        itemNotif2.applyServerUpdate(title: 'Payment Notice', text: 'Paid');

        expect(events, equals(['updated_202609121000']));
        expect(store.has('notification'), isTrue);
        expect(store.has('notification_202609121000'), isTrue);
        expect(store.has('notification_item2'), isTrue);

        expect(globalNotif.loadSettings().title, equals('Global Notice'));
        expect(
          globalNotif.loadSettings().payload,
          equals('{"audience":"all"}'),
        );
        expect(itemNotif1.loadSettings().title, equals('Order Notice'));
        expect(itemNotif1.loadSettings().id, equals('202609121000'));
        expect(itemNotif2.loadSettings().title, equals('Payment Notice'));
        expect(itemNotif2.loadSettings().id, equals('_item2'));

        // Test timed mute using Duration
        events.clear();
        Announcement? callbackNotif;
        itemNotif1.mute(
          duration: const Duration(days: 7),
          callback: (n) => callbackNotif = n,
        );
        expect(itemNotif1.loadSettings().isdnd, isTrue);
        expect(itemNotif1.isMuted(), isTrue);
        expect(itemNotif1.shouldNotify(), isFalse);
        expect(callbackNotif?.id, equals('202609121000'));
        expect(events, equals(['muted_202609121000']));

        // Test unmute
        events.clear();
        itemNotif1.unmute();
        expect(itemNotif1.loadSettings().isdnd, isFalse);
        expect(itemNotif1.isMuted(), isFalse);
        expect(itemNotif1.shouldNotify(), isTrue);
        expect(events, equals(['unmuted_202609121000']));

        // Test permanent mute (no duration/until)
        itemNotif2.mute();
        expect(itemNotif2.loadSettings().isdnd, isTrue);
        expect(itemNotif2.loadSettings().dnduntil, isEmpty);
        expect(itemNotif2.isMuted(), isTrue);
        expect(itemNotif2.shouldNotify(), isFalse);

        final legacyAnnouncement = AnnouncementJson.fromMap({
          'id': 'legacy',
          'isdnd': true,
          'expired': '2099-01-01',
        });
        expect(legacyAnnouncement.dnduntil, equals('2099-01-01'));

        const opened = _AppAnnouncementEventKey('opened');
        const analytics = _AppAnnouncementListenerKey('_99_analytics');
        var openedCalled = false;
        notificationListeners.add(
          opened,
          analytics,
          (_) => openedCalled = true,
        );
        notificationListeners.dispatch(opened, globalNotif.loadSettings());
        expect(openedCalled, isTrue);

        // Test disposer
        cancelUpdated();
        expect(
          notificationListeners.keys(AnnouncementEventKey.updated),
          isEmpty,
        );
      },
    );

    test('new announcement id resets client DND preferences', () {
      final repository = AnnouncementRepository(
        storage: KVStoreSettingsStorage(store),
      );
      repository.applyServerUpdate(
        id: 'announcement-1',
        title: 'First',
        text: 'First announcement',
        payload: '{"version":1}',
      );
      final muted = repository.mute(until: DateTime(2099));

      final sameAnnouncement = repository.applyServerUpdate(
        id: 'announcement-1',
        title: 'First updated',
        text: 'Updated content',
      );
      expect(sameAnnouncement.isdnd, isTrue);
      expect(sameAnnouncement.dnduntil, equals(muted.dnduntil));
      expect(sameAnnouncement.payload, equals('{"version":1}'));

      final missingId = repository.applyServerUpdate(
        id: '',
        title: 'First updated again',
        text: 'Updated without an id',
      );
      expect(missingId.id, equals('announcement-1'));
      expect(missingId.isdnd, isTrue);

      final nextAnnouncement = repository.applyServerUpdate(
        id: 'announcement-2',
        title: 'Second',
        text: 'Second announcement',
      );
      expect(nextAnnouncement.id, equals('announcement-2'));
      expect(nextAnnouncement.isdnd, isFalse);
      expect(nextAnnouncement.dnduntil, isEmpty);
      expect(nextAnnouncement.payload, isEmpty);
      expect(nextAnnouncement.shouldNotify(), isTrue);
    });

    test('HttpProxyRepository with default and custom id', () async {
      final storage = KVStoreSettingsStorage(store);

      final proxyListeners =
          NamedListeners<HttpProxy, HttpProxyEventKey, HttpProxyListenerKey>();
      final defaultProxy = HttpProxyRepository(
        storage: storage,
        listeners: proxyListeners,
      );
      final hkProxy = HttpProxyRepository(storage: storage, id: 'hk_node');
      final usProxy = HttpProxyRepository(storage: storage, id: '_us_node');

      // Test enable with partial parameters and callbacks
      HttpProxy? enabledCallbackProxy;
      final enabledEvents = <String>[];

      proxyListeners.add(
        HttpProxyEventKey.enabled,
        const HttpProxyListenerKey('_01_network'),
        (proxy) {
          enabledEvents.add('network_enabled');
        },
      );
      final cancelLog = proxyListeners.add(
        HttpProxyEventKey.enabled,
        const HttpProxyListenerKey('_99_log'),
        (proxy) {
          enabledEvents.add('log_enabled');
        },
      );

      final enabled = defaultProxy.enable(
        httpProxy: 'http://127.0.0.1:7890',
        httpsProxy: 'http://127.0.0.1:7890',
        noProxy: 'localhost',
        callback: (proxy) => enabledCallbackProxy = proxy,
      );

      expect(enabled.enableProxy, isTrue);
      expect(defaultProxy.isEnabled, isTrue);
      expect(defaultProxy.isConfigured, isTrue);
      expect(enabledCallbackProxy?.httpProxy, equals('http://127.0.0.1:7890'));
      expect(enabledEvents, equals(['network_enabled', 'log_enabled']));

      // Test disposer
      cancelLog();
      expect(
        proxyListeners.keys(HttpProxyEventKey.enabled).map((key) => key.id),
        equals(['_01_network']),
      );

      // Test disable (soft disable preserves addresses)
      final disabledEvents = <String>[];
      proxyListeners.add(
        HttpProxyEventKey.disabled,
        const HttpProxyListenerKey('_01_network'),
        (proxy) {
          disabledEvents.add('network_disabled');
        },
      );

      final disabled = defaultProxy.disable();
      expect(disabled.enableProxy, isFalse);
      expect(defaultProxy.isEnabled, isFalse);
      expect(disabled.httpProxy, equals('http://127.0.0.1:7890')); // preserved
      expect(disabledEvents, equals(['network_disabled']));

      // Test disable with clearAddresses (hard clear)
      final cleared = defaultProxy.disable(clearAddresses: true);
      expect(cleared.httpProxy, isEmpty);
      expect(cleared.httpsProxy, isEmpty);
      expect(defaultProxy.isConfigured, isFalse);

      hkProxy.enable(
        httpProxy: 'http://10.0.0.1:8080',
        httpsProxy: 'http://10.0.0.1:8080',
      );

      expect(store.has('http_proxy'), isTrue);
      expect(store.has('http_proxy_hk_node'), isTrue);
      expect(store.has('http_proxy_us_node'), isFalse);

      expect(hkProxy.loadSettings().httpProxy, equals('http://10.0.0.1:8080'));
      expect(usProxy.loadSettings(), equals(HttpProxyJson.empty));
    });

    test(
      'Default repo.listeners works out of the box when omitted in constructor',
      () {
        final storage = KVStoreSettingsStorage(store);
        final repo = ProAuthRepository(storage: storage);

        final events = <String>[];
        final cancel = repo.listeners.add(
          HttpAuthEventKey.loggedIn,
          const HttpAuthListenerKey('_01_test'),
          (auth) => events.add('logged_in:${auth.token}'),
        );

        repo.login(token: 'token_abc');
        expect(events, equals(['logged_in:token_abc']));

        cancel();
        repo.login(token: 'token_def');
        expect(
          events,
          equals(['logged_in:token_abc']),
        ); // not called after cancel
      },
    );
  });
}
