import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlykho_nxd/application/inventory_controller.dart';
import 'package:quanlykho_nxd/data/inventory_store.dart';
import 'package:quanlykho_nxd/data/sync_transport.dart';
import 'package:quanlykho_nxd/domain/models.dart';

// This crosses the Dart/JavaScript boundary and executes the production doPost,
// authentication, lock, Sheets batch and pull code. Google services are local
// fakes; a deployed Google account and real devices remain a separate smoke test.
const _endpoint = 'https://script.google.com/macros/s/contract-test/exec';
final _token = List.filled(64, 'a').join();

class _GasServer {
  _GasServer(this._process) {
    _stdout = _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          if (_pending.isEmpty) return;
          final next = _pending.removeFirst();
          try {
            next.complete(jsonMap(jsonDecode(line)));
          } catch (error, stack) {
            next.completeError(error, stack);
          }
        });
    _stderr = _process.stderr.transform(utf8.decoder).listen(_errors.write);
    _process.exitCode.then((code) {
      while (_pending.isNotEmpty) {
        _pending.removeFirst().completeError(
          StateError('Node harness exited ($code): $_errors'),
        );
      }
    });
  }

  final Process _process;
  final _pending = Queue<Completer<JsonMap>>();
  final _errors = StringBuffer();
  late final StreamSubscription<String> _stdout, _stderr;

  static Future<_GasServer> start() async {
    final server = _GasServer(
      await Process.start('node', ['backend/tests/harness.cjs']),
    );
    addTearDown(server.close);
    return server;
  }

  Future<JsonMap> raw(JsonMap body) {
    final result = Completer<JsonMap>();
    _pending.add(result);
    _process.stdin.writeln(jsonEncode(body));
    return result.future.timeout(const Duration(seconds: 15));
  }

  Future<JsonMap> asDevice(InventoryController controller, JsonMap body) =>
      raw({...body, 'deviceId': controller.deviceId, 'token': _token});

  Future<void> close() async {
    await _process.stdin.close();
    await _process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _process.kill();
        return -1;
      },
    );
    await _stdout.cancel();
    await _stderr.cancel();
  }
}

class _Channel implements SyncTransport {
  _Channel(this.server);
  final _GasServer server;
  bool online = true;
  bool dropNextCommitResponse = false;
  JsonMap? droppedRequest;

  @override
  Future<JsonMap> request({required String url, required JsonMap body}) async {
    if (!online) {
      throw const SyncException('NETWORK', 'Offline in test', retryable: true);
    }
    final reply = await server.raw(body);
    if (reply['ok'] != true) {
      final error = jsonMap(reply['error']);
      throw SyncException(
        error['code'] as String,
        error['message'] as String,
        retryable: error['retryable'] == true,
        details: error['details'],
      );
    }
    if (body['action'] == 'commit' && dropNextCommitResponse) {
      dropNextCommitResponse = false;
      droppedRequest = body;
      // The server has already committed. Only the acknowledgement is lost.
      throw const SyncException('NETWORK', 'Lost ACK in test', retryable: true);
    }
    return reply;
  }
}

class _Device {
  _Device(this.controller, this.store, this.vault, this.channel);
  final InventoryController controller;
  final MemoryInventoryStore store;
  final MemoryTokenVault vault;
  final _Channel channel;
  bool disposed = false;

  void dispose() {
    if (!disposed) controller.dispose();
    disposed = true;
  }
}

Future<_Device> _device(
  _GasServer server, {
  MemoryInventoryStore? store,
  MemoryTokenVault? vault,
  _Channel? channel,
  bool configure = true,
}) async {
  final localStore = store ?? MemoryInventoryStore();
  final localVault = vault ?? MemoryTokenVault();
  final transport = channel ?? _Channel(server);
  final controller = InventoryController(
    store: localStore,
    tokenVault: localVault,
    transport: transport,
  );
  final device = _Device(controller, localStore, localVault, transport);
  addTearDown(device.dispose);
  await controller.initialize();
  controller.setForeground(false);
  if (configure) {
    await server.raw({
      'action': 'testRegister',
      'deviceId': controller.deviceId,
      'token': _token,
    });
    await controller.configureSync(url: _endpoint, token: _token);
  } else {
    await controller.syncNow();
  }
  return device;
}

Future<void> _seedRose(_Device device, {int quantity = 2}) async {
  device.channel.online = false;
  await device.controller.saveProduct(
    const Product(id: 'rose', sku: 'HHT', name: 'Hoa hồng trắng'),
  );
  await device.controller.receiveStock(
    productId: 'rose',
    quantity: quantity,
    unitCost: 15000,
  );
  await device.controller.syncNow();
  expect(device.controller.pendingCount, 2);
  expect(device.controller.stockFor('rose').confirmed, 0);
  expect(device.controller.stockFor('rose').projected, quantity);
  device.channel.online = true;
  await device.controller.syncNow();
  expect(device.controller.lastError, isNull);
  expect(device.controller.pendingCount, 0);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'real device UUID authentication, queued receipt, paged feed and restart',
    () async {
      final server = await _GasServer.start();
      final pc = await _device(server, configure: false);
      expect(pc.controller.deviceId, matches(RegExp(r'^[0-9a-f-]{36}$')));
      await expectLater(
        pc.controller.configureSync(url: _endpoint, token: _token),
        throwsA(
          isA<SyncException>().having((e) => e.code, 'code', 'UNAUTHORIZED'),
        ),
      );
      expect(pc.controller.settings.isConfigured, false);
      await server.raw({
        'action': 'testRegister',
        'deviceId': pc.controller.deviceId,
        'token': _token,
      });
      await pc.controller.configureSync(url: _endpoint, token: _token);
      await _seedRose(pc);
      final android = await _device(server);
      expect(android.controller.deviceId, isNot(pc.controller.deviceId));
      expect(android.controller.stockFor('rose').confirmed, 2);
      expect(
        android.controller.units.map((u) => u.id).toSet(),
        pc.controller.units.map((u) => u.id).toSet(),
      );
      final first = await server.asDevice(pc.controller, {
        'action': 'pull',
        'after': 0,
        'limit': 1,
      });
      expect(first['cursor'], 1);
      expect(first['hasMore'], true);
      expect((first['events'] as List).single['type'], 'product');
      final second = await server.asDevice(pc.controller, {
        'action': 'pull',
        'after': first['cursor'],
        'limit': 1,
      });
      expect(second['cursor'], 2);
      expect(second['hasMore'], false);
      expect((second['events'] as List).single['type'], 'receipt');

      final id = pc.controller.deviceId;
      pc.dispose();
      final restarted = await _device(
        server,
        store: pc.store,
        vault: pc.vault,
        configure: false,
      );
      expect(restarted.controller.deviceId, id);
      expect(restarted.controller.stockFor('rose').confirmed, 2);
      expect(restarted.controller.events.length, 2);
      expect(restarted.controller.lastError, isNull);
    },
  );

  test('two controllers selling the same UID confirm only one sale', () async {
    final server = await _GasServer.start();
    final pc = await _device(server);
    await _seedRose(pc, quantity: 1);
    final android = await _device(server);
    final uid = pc.controller.units.single.id;
    pc.channel.online = false;
    android.channel.online = false;
    await pc.controller.sellUnits(unitIds: [uid], total: 30000);
    await android.controller.sellUnits(unitIds: [uid], total: 30000);
    await pc.controller.syncNow();
    await android.controller.syncNow();
    pc.channel.online = true;
    android.channel.online = true;
    await pc.controller.syncNow();
    await android.controller.syncNow();
    await pc.controller.syncNow();
    expect(pc.controller.stockFor('rose').confirmed, 0);
    expect(android.controller.stockFor('rose').confirmed, 0);
    expect(pc.controller.conflictCount, 0);
    expect(android.controller.conflictCount, 1);
    final feed = await server.asDevice(pc.controller, {
      'action': 'pull',
      'after': 0,
      'limit': 100,
    });
    expect(feed['latestSeq'], 3);
    expect(
      (feed['events'] as List).where((e) => e['type'] == 'sale').length,
      1,
    );
  });

  test(
    'lost ACK replays idempotently and pending outbox recovers after restart',
    () async {
      final server = await _GasServer.start();
      final pc = await _device(server);
      await _seedRose(pc);
      pc.channel.online = false;
      final saleId = await pc.controller.sellUnits(
        unitIds: [pc.controller.units.first.id],
        total: 35000,
        customer: 'Khách thử',
      );
      await pc.controller.syncNow();
      pc.channel.dropNextCommitResponse = true;
      pc.channel.online = true;
      await pc.controller.syncNow();
      expect(pc.controller.pendingCount, 1);
      expect(pc.controller.stockFor('rose').confirmed, 2);
      final duplicate = await server.raw(pc.channel.droppedRequest!);
      expect(duplicate['duplicate'], true);
      expect(duplicate['event']['id'], saleId);
      expect(duplicate['event']['meta']['cost'], 15000);
      expect(duplicate['event']['meta']['customer'], 'Khách thử');
      final id = pc.controller.deviceId;
      pc.dispose();
      pc.channel.online = false;
      final restarted = await _device(
        server,
        store: pc.store,
        vault: pc.vault,
        channel: pc.channel,
        configure: false,
      );
      expect(restarted.controller.deviceId, id);
      expect(restarted.controller.pendingCount, 1);
      restarted.channel.online = true;
      await restarted.controller.syncNow();
      expect(restarted.controller.pendingCount, 0);
      expect(restarted.controller.stockFor('rose').confirmed, 1);
      expect(
        restarted.controller.events.where((e) => e.id == saleId).length,
        1,
      );
      final android = await _device(server);
      expect(android.controller.stockFor('rose').confirmed, 1);
      expect(android.controller.events.length, 3);
    },
  );

  test('failed atomic batch preserves confirmed stock and can retry same transaction', () async {
    final server = await _GasServer.start();
    final pc = await _device(server);
    await _seedRose(pc, quantity: 1);
    final android = await _device(server);
    pc.channel.online = false;
    final saleId = await pc.controller.sellUnits(
      unitIds: [pc.controller.units.single.id],
      total: 30000,
    );
    await pc.controller.syncNow();
    await server.raw({'action': 'testFault', 'failBatch': true});
    pc.channel.online = true;
    await pc.controller.syncNow();
    expect(pc.controller.pendingCount, 1);
    expect(pc.controller.conflictCount, 0);
    await android.controller.syncNow();
    expect(android.controller.stockFor('rose').confirmed, 1);
    expect(android.controller.events.length, 2);
    await server.raw({'action': 'testFault', 'failBatch': false});
    await pc.controller.syncNow();
    await android.controller.syncNow();
    expect(pc.controller.pendingCount, 0);
    expect(android.controller.stockFor('rose').confirmed, 0);
    expect(android.controller.events.where((e) => e.id == saleId).length, 1);
  });

  test(
    'private product image uploads and downloads across two real controllers',
    () async {
      final server = await _GasServer.start();
      final pc = await _device(server);
      await _seedRose(pc, quantity: 1);
      final android = await _device(server);
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl6pZsAAAAASUVORK5CYII=',
      );
      pc.channel.online = false;
      await pc.controller.attachProductImage(
        productId: 'rose',
        bytes: bytes,
        mimeType: 'image/png',
      );
      await pc.controller.syncNow();
      expect(pc.controller.pendingImageCount, 1);
      pc.channel.online = true;
      await pc.controller.syncNow();
      expect(pc.controller.lastError, isNull);
      expect(pc.controller.pendingImageCount, 0);
      await android.controller.syncNow();
      expect(android.controller.lastError, isNull);
      final imageId = android.controller.productById('rose')!.imageId;
      expect(imageId, isNotNull);
      expect(android.controller.imageBytes(imageId), bytes);
      expect(android.controller.stockFor('rose').confirmed, 1);
    },
  );
}
