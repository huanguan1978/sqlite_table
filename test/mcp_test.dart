import 'package:sqlite_table/sqlite_table.dart';
import 'package:test/test.dart';

McpEntity _mcp({
  required String name,
  String url = 'https://example.com/mcp',
  String? authn = 'Bearer secret-token',
  bool enabled = true,
  String prefix = 'MCP_SERVER_',
  String allowedMode = 'auto',
  List<String>? allowedTools = const ['search', 'fetch'],
  Map<String, String>? headers = const {'X-Custom': 'Value'},
}) => McpEntity(
  name: name,
  url: url,
  authn: authn,
  enabled: enabled,
  prefix: prefix,
  allowedMode: allowedMode,
  allowedTools: allowedTools,
  headers: headers,
);

void main() {
  late DbHandler dbh;
  late McpRepository repository;

  setUp(() {
    dbh = DbHandler.inMemory();
    dbh.initData(initSqls: initSqls);
    repository = McpRepository(dbh);
  });

  tearDown(() {
    repository.dispose();
    dbh.close();
  });

  test('maps and retrieves all fields through McpRepository', () {
    final entity = _mcp(name: 'demo_mcp');

    expect(repository.save(entity), equals(1));
    final fetched = repository.findById('demo_mcp');

    expect(fetched, isNotNull);
    expect(fetched?.name, equals('demo_mcp'));
    expect(fetched?.url, equals('https://example.com/mcp'));
    expect(fetched?.authn, equals('Bearer secret-token'));
    expect(fetched?.enabled, isTrue);
    expect(fetched?.prefix, equals('MCP_SERVER_'));
    expect(fetched?.allowedMode, equals('auto'));
    expect(fetched?.allowedTools, equals(['search', 'fetch']));
    expect(fetched?.headers, equals({'X-Custom': 'Value'}));
    expect(fetched, equals(entity));
  });

  test('handles nullable fields gracefully', () {
    final minimal = McpEntity(
      name: 'minimal',
      url: 'http://localhost:8000',
    );

    expect(repository.save(minimal), equals(1));
    final fetched = repository.findById('minimal');

    expect(fetched, isNotNull);
    expect(fetched?.name, equals('minimal'));
    expect(fetched?.url, equals('http://localhost:8000'));
    expect(fetched?.authn, isNull);
    expect(fetched?.enabled, isFalse);
    expect(fetched?.prefix, isNull);
    expect(fetched?.allowedMode, isNull);
    expect(fetched?.allowedTools, isNull);
    expect(fetched?.headers, isNull);
  });

  test('findEnabled and setEnabled work as expected', () {
    repository.save(_mcp(name: 'server_on', enabled: true));
    repository.save(_mcp(name: 'server_off', enabled: false));

    final enabledList = repository.findEnabled();
    expect(enabledList.map((e) => e.name), orderedEquals(['server_on']));

    // Update via setEnabled
    repository.setEnabled('server_off', true);
    final updatedList = repository.findEnabled();
    expect(updatedList.map((e) => e.name).toSet(), equals({'server_on', 'server_off'}));

    repository.setEnabled('server_on', false);
    final afterDisable = repository.findEnabled();
    expect(afterDisable.map((e) => e.name), orderedEquals(['server_off']));
  });

  test('deleteById and deleteAll perform deletion correctly', () {
    repository.save(_mcp(name: 'to_delete_1'));
    repository.save(_mcp(name: 'to_delete_2'));

    expect(repository.existsById('to_delete_1'), isTrue);
    expect(repository.deleteById('to_delete_1'), equals(1));
    expect(repository.existsById('to_delete_1'), isFalse);

    expect(repository.deleteAll(), equals(1));
    expect(repository.findAll(), isEmpty);
  });

  test('copyWith produces expected modified instance', () {
    final original = _mcp(name: 'original');
    final modified = original.copyWith(
      url: 'https://updated.com',
      enabled: false,
    );

    expect(modified.name, equals('original'));
    expect(modified.url, equals('https://updated.com'));
    expect(modified.enabled, isFalse);
    expect(modified.authn, equals(original.authn));
  });
}
