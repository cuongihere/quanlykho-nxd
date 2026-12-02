import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quanlykho_nxd/application/inventory_controller.dart';
import 'package:quanlykho_nxd/data/inventory_store.dart';
import 'package:quanlykho_nxd/data/sync_transport.dart';
import 'package:quanlykho_nxd/domain/models.dart';

import 'fake_sync_server.dart';

const endpoint = 'https://script.google.com/macros/s/test-deployment/exec';
const token = 'sample-device-token-with-at-least-32-characters';
Future<InventoryController> device(
  FakeSyncServer server, {
  InventoryStore? store,
}) async {
  final c = InventoryController(
    store: store ?? MemoryInventoryStore(),
    transport: server,
  );
  await c.initialize();
  c.setForeground(false);
  addTearDown(c.dispose);
  await c.configureSync(url: endpoint, token: token);
  return c;
}

Future<void> addRose(InventoryController c, {int quantity = 2}) async {
  await c.saveProduct(
    const Product(id: 'rose', sku: 'HHT', name: 'Hoa hồng trắng'),
  );
  await c.receiveStock(productId: 'rose', quantity: quantity, unitCost: 15000);
  await c.syncNow();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('queued dependent product and receipt synchronize in order, then cache survives restart', () async {
    final server = FakeSyncServer();
    final store = MemoryInventoryStore();
    final c = await device(server, store: store);
    server.online = false;
    await addRose(c, quantity: 10);
    expect(c.pendingCount, 2);
    expect(c.stockFor('rose').confirmed, 0);
    server.online = true;
    await c.syncNow();
    expect(c.pendingCount, 0);
    expect(c.stockFor('rose').confirmed, 10);
    expect(server.events.length, 2);
    final restored = await device(server, store: store);
    expect(restored.stockFor('rose').confirmed, 10);
    expect(restored.events.length, 2);
  });
  test(
    'lost acknowledgement does not execute sale twice after retry',
    () async {
      final server = FakeSyncServer();
      final c = await device(server);
      await addRose(c);
      server.loseNextCommitAck = true;
      final id = await c.sellUnits(unitIds: [c.units.first.id], total: 30000);
      await c.syncNow();
      expect(server.events.where((e) => e.id == id).length, 1);
      expect(c.pendingCount, 1);
      await c.syncNow();
      expect(c.pendingCount, 0);
      expect(c.stockFor('rose').confirmed, 1);
      expect(server.events.where((e) => e.id == id).length, 1);
    },
  );
  test('two devices sell same UID offline: one confirmation and one visible conflict', () async {
    final server = FakeSyncServer();
    final a = await device(server);
    await addRose(a, quantity: 1);
    final b = await device(server);
    final uid = a.units.single.id;
    server.online = false;
    await a.sellUnits(unitIds: [uid], total: 30000);
    await b.sellUnits(unitIds: [uid], total: 30000);
    await a.syncNow();
    await b.syncNow();
    server.online = true;
    await a.syncNow();
    await b.syncNow();
    expect(server.events.where((e) => e.kind == 'sale').length, 1);
    expect(a.stockFor('rose').confirmed, 0);
    expect(b.stockFor('rose').confirmed, 0);
    expect(b.conflictCount, 1);
    final rejected = b.pendingTransactions.single;
    await b.dismissConflict(rejected.id);
    expect(b.conflictCount, 0);
    expect(
      b.events.any((e) => e.id == rejected.id && e.status == 'cancelled'),
      true,
    );
  });
  test(
    'two devices sell different UID of same SKU without losing either movement',
    () async {
      final server = FakeSyncServer();
      final a = await device(server);
      await addRose(a);
      final b = await device(server);
      final ids = a.units.map((e) => e.id).toList();
      server.online = false;
      await a.sellUnits(unitIds: [ids.first], total: 30000);
      await b.sellUnits(unitIds: [ids.last], total: 30000);
      await a.syncNow();
      await b.syncNow();
      server.online = true;
      await a.syncNow();
      await b.syncNow();
      await a.syncNow();
      expect(a.stockFor('rose').confirmed, 0);
      expect(b.stockFor('rose').confirmed, 0);
      expect(a.conflictCount + b.conflictCount, 0);
    },
  );
  test('failed catalog creation blocks dependent receipt instead of creating orphan units', () async {
    final server = FakeSyncServer();
    final a = await device(server);
    final b = await device(server);
    server.online = false;
    await addRose(a, quantity: 1);
    await b.saveProduct(
      const Product(id: 'other-rose', sku: 'HHT', name: 'Hoa khác'),
    );
    await b.receiveStock(productId: 'other-rose', quantity: 1);
    await b.syncNow();
    server.online = true;
    await a.syncNow();
    await b.syncNow();
    expect(b.conflictCount, 2);
    expect(
      server.entities.values.where((e) => e.collection == 'units').length,
      1,
    );
    expect(b.unitById('other-rose'), isNull);
  });
  test(
    'warehouse identity change cannot mix a remote dataset into local stock',
    () async {
      final server = FakeSyncServer();
      final c = await device(server);
      await addRose(c);
      final count = c.events.length;
      server.warehouseId = 'different-warehouse';
      await c.syncNow();
      expect(c.lastError, contains('Mã kho'));
      expect(c.events.length, count);
      expect(c.stockFor('rose').confirmed, 2);
    },
  );
  test('feed gap leaves cursor and confirmed cache unchanged', () async {
    final server = FakeSyncServer();
    final a = await device(server);
    final b = await device(server);
    await addRose(a);
    server.gapNextPull = true;
    await b.syncNow();
    expect(b.lastError, contains('Thiếu'));
    expect(b.products, isEmpty);
    expect((jsonDecode(b.exportBackup()) as Map)['cursor'], 0);
    await b.syncNow();
    expect(b.stockFor('rose').confirmed, 2);
  });
  test('failed image upload does not prevent stock confirmations and can retry independently', () async {
    final server = FakeSyncServer();
    final c = await device(server);
    await addRose(c);
    server.online = false;
    await c.attachProductImage(
      productId: 'rose',
      bytes: Uint8List.fromList([1, 2, 3]),
      mimeType: 'image/jpeg',
    );
    await c.sellUnits(unitIds: [c.units.first.id], total: 30000);
    await c.syncNow();
    server.online = true;
    server.imageFailure = true;
    await c.syncNow();
    expect(c.stockFor('rose').confirmed, 1);
    expect(c.pendingCount, 0);
    expect(c.pendingImageCount, 1);
    expect(c.lastError, contains('ảnh'));
    server.imageFailure = false;
    await c.syncNow();
    expect(c.pendingImageCount, 0);
  });
  test(
    'Apps Script redirect follows GET without copying credentials',
    () async {
      final seen = <http.Request>[];
      final client = MockClient((request) async {
        seen.add(request);
        if (request.method == 'POST') {
          return http.Response(
            '',
            302,
            headers: {
              'location': 'https://script.googleusercontent.com/macros/echo?oneTimeKey=example',
            },
          );
        }
        return http.Response('{"ok":true,"warehouseId":"warehouse"}', 200);
      });
      final transport = GoogleSyncTransport(client: client);
      await transport.request(
        url: endpoint,
        body: {'action': 'ping', 'deviceId': 'test', 'token': token},
      );
      expect(seen.length, 2);
      expect(seen.last.method, 'GET');
      expect(seen.last.body, isEmpty);
      expect(seen.last.headers['authorization'], isNull);
    },
  );
  test('unexpected redirect host is rejected before any credential can leave Google', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response(
        '',
        302,
        headers: {'location': 'https://example.com/capture'},
      );
    });
    await expectLater(
      GoogleSyncTransport(client: client)
          .request(url: endpoint, body: {'token': token}),
      throwsA(
        isA<SyncException>().having((e) => e.code, 'code', 'REDIRECT_HOST'),
      ),
    );
    expect(calls, 1);
  });
}
