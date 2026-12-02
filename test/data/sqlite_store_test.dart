import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlykho_nxd/data/inventory_store.dart';
import 'package:quanlykho_nxd/data/native_platform.dart';
import 'package:quanlykho_nxd/domain/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('SQLite disk reopen retains confirmed cache, queue, cursor and image upload bytes together', () async {
    final directory = await Directory.systemTemp.createTemp('nxd-sqlite-test-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/inventory.sqlite3';
    final store = await SqliteInventoryStore.open(path: path);
    final now = DateTime.now().toUtc();
    final product = EntityRecord(
      collection: 'products',
      id: 'rose',
      revision: 3,
      data: const Product(
        id: 'rose',
        sku: 'HHT',
        name: 'Hoa hồng trắng',
      ).toJson(),
    );
    final tx = InventoryTransaction(
      id: 'pending-id',
      deviceId: 'device-id',
      type: 'product',
      label: 'Sửa tên',
      occurredAt: now,
      mutations: [
        EntityMutation(
          collection: 'products',
          id: 'rose',
          baseRevision: 3,
          data: {...product.data, 'name': 'Tên mới'},
        ),
      ],
    );
    final event = StockEvent(
      id: 'confirmed-id',
      kind: 'product',
      label: 'Danh mục',
      createdAt: now,
      seq: 12,
      changes: [product],
    );
    final snapshot = LocalSnapshot(
      confirmed: {product.key: product},
      outbox: [tx],
      events: [event],
      cursor: 12,
      lastSync: now,
      settings: {'deviceId': 'device-id', 'warehouseId': 'warehouse'},
      images: {
        'photo': {
          'mimeType': 'image/png',
          'dataBase64': 'AQID',
          'pending': true,
        },
      },
    );
    await store.save(snapshot);
    await store.close();
    final reopened = await SqliteInventoryStore.open(path: path);
    final result = await reopened.load();
    expect(result.confirmed[product.key]!.revision, 3);
    expect(result.outbox.single.id, tx.id);
    expect(result.outbox.single.mutations.single.baseRevision, 3);
    expect(result.cursor, 12);
    expect(result.events.single.seq, 12);
    expect(result.images['photo']['dataBase64'], 'AQID');
    expect(result.images['photo']['pending'], true);
    expect(result.lastSync, now);
    expect(result.settings['warehouseId'], 'warehouse');
    await reopened.close();
  });
}
