import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlykho_nxd/application/inventory_controller.dart';
import 'package:quanlykho_nxd/data/inventory_store.dart';
import 'package:quanlykho_nxd/domain/models.dart';

Future<InventoryController> controller({
  InventoryStore? store,
  bool demo = false,
}) async {
  final result = InventoryController(
    store: store ?? MemoryInventoryStore(),
    demo: demo,
  );
  await result.initialize();
  result.setForeground(false);
  addTearDown(result.dispose);
  return result;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('real warehouse starts empty; demo is isolated and never replaces real data', () async {
    final c = await controller();
    expect(c.products, isEmpty);
    expect(c.syncLabel, 'Chưa kết nối Google');
    await c.saveProduct(
      const Product(id: 'rose', sku: 'HHT', name: 'Hoa hồng trắng'),
    );
    await c.receiveStock(productId: 'rose', quantity: 10);
    await c.loadDemo();
    expect(c.isDemo, true);
    expect(c.products.length, greaterThan(1));
    await c.exitDemo();
    expect(c.isDemo, false);
    expect(c.products.single.id, 'rose');
    expect(c.stockFor('rose').projected, 10);
  });
  test(
    'startup demo leaves production store empty after exiting preview',
    () async {
      final store = MemoryInventoryStore();
      final c = await controller(store: store, demo: true);
      expect(c.products, isNotEmpty);
      expect((await store.load()).confirmed, isEmpty);
      await c.exitDemo();
      expect(c.products, isEmpty);
      expect(c.events, isEmpty);
      expect(c.pendingCount, 0);
      expect(c.deviceId, isNot('demo-device'));
    },
  );
  test('receipt generates distinct UID and QR code per unit and persists queue across restart', () async {
    final store = MemoryInventoryStore();
    final c = await controller(store: store);
    await c.saveProduct(
      const Product(id: 'rose', sku: 'HHT', name: 'Hoa hồng trắng'),
    );
    final received = await c.receiveStock(
      productId: 'rose',
      quantity: 10,
      unitCost: 15000,
    );
    expect(received.map((e) => e.id).toSet(), hasLength(10));
    expect(received.map((e) => e.code).toSet(), hasLength(10));
    expect(c.stockFor('rose').confirmed, 0);
    expect(c.stockFor('rose').projected, 10);
    expect(c.pendingCount, 2);
    final restored = await controller(store: store);
    expect(restored.units, hasLength(10));
    expect(restored.pendingCount, 2);
    expect(restored.deviceId, c.deviceId);
    expect(restored.unitByCode(received.first.id)?.id, received.first.id);
    expect(
      restored.unitByCode('nxd:unit:${received.first.id}')?.id,
      received.first.id,
    );
  });
  test('duplicate scans, repeated sales and invalid state changes are rejected without partial writes', () async {
    final c = await controller(demo: true);
    final u = c.unitsFor('demo-hht').first;
    final count = c.events.length;
    await expectLater(
      c.sellUnits(unitIds: [u.id, u.id], total: 60000),
      throwsA(isA<InventoryException>()),
    );
    expect(c.events.length, count);
    expect(c.unitById(u.id)?.isAvailable, true);
    await c.sellUnits(unitIds: [u.id], total: 30000);
    await expectLater(
      c.sellUnits(unitIds: [u.id], total: 30000),
      throwsA(isA<InventoryException>()),
    );
    expect(c.unitById(u.id)?.status, 'sold');
  });
  test('reserve, release, complete and dismantle preserve real UID and avoid double deduction', () async {
    final c = await controller(demo: true);
    final a = await c.createAssembly(
      name: 'Bình thử',
      laborCost: 50000,
      salePrice: 300000,
      quantityLines: const [QuantityLine(productId: 'demo-xop', quantity: 0.5)],
    );
    final rose = c.unitsFor('demo-hht').take(2).map((u) => u.id).toList();
    final vase = c.unitsFor('demo-binh').first.id;
    await c.reserveUnits(assemblyId: a, unitIds: [...rose, vase]);
    expect(c.stockFor('demo-hht').projected, 22);
    await c.releaseUnits(assemblyId: a, unitIds: [rose.last]);
    expect(c.stockFor('demo-hht').projected, 23);
    final output = await c.completeAssembly(a);
    expect(output.cost, 130000);
    expect(c.stockFor('demo-hht').projected, 23);
    expect(c.stockFor('demo-xop').projected, 14.5);
    expect(c.unitById(rose.first)?.status, 'assembled');
    expect(c.unitById(vase)?.assemblyId, a);
    await expectLater(
      c.completeAssembly(a),
      throwsA(isA<InventoryException>()),
    );
    await c.disassemble(
      assemblyId: a,
      damagedUnitIds: [rose.first],
      recoverQuantity: true,
    );
    expect(c.unitById(output.id)?.status, 'disposed');
    expect(c.unitById(vase)?.status, 'available');
    expect(c.unitById(rose.first)?.status, 'damaged');
    expect(c.stockFor('demo-xop').projected, 15);
  });
  test(
    'unknown cost stays unknown and does not become zero profit basis',
    () async {
      final c = await controller();
      await c.saveProduct(
        const Product(
          id: 'old-vase',
          sku: 'TP-CU',
          name: 'Bình cũ',
          category: 'Thành phẩm',
        ),
      );
      final received = await c.receiveStock(productId: 'old-vase', quantity: 1);
      final sale = await c.sellUnits(
        unitIds: [received.single.id],
        total: 500000,
      );
      expect(c.events.firstWhere((e) => e.id == sale).meta['cost'], isNull);
    },
  );
  test('return references original sale and prevents second return', () async {
    final c = await controller(demo: true);
    final uid = c.unitsFor('demo-hht').first.id;
    final id = await c.sellUnits(
      unitIds: [uid],
      total: 30000,
      quantityLines: const [QuantityLine(productId: 'demo-xop', quantity: 2)],
    );
    await c.returnSale(id);
    expect(c.unitById(uid)?.status, 'available');
    expect(c.stockFor('demo-xop').projected, 15);
    await expectLater(c.returnSale(id), throwsA(isA<InventoryException>()));
    expect(c.events.firstWhere((e) => e.kind == 'return').meta['returnOf'], id);
  });
  test(
    'sale of completed vase prevents dismantling it until returned',
    () async {
      final c = await controller(demo: true);
      final a = await c.createAssembly(name: 'Bình');
      await c.reserveUnits(
        assemblyId: a,
        unitIds: [c.unitsFor('demo-binh').first.id],
      );
      final output = await c.completeAssembly(a);
      final sale = await c.sellUnits(unitIds: [output.id], total: 300000);
      await expectLater(
        c.disassemble(assemblyId: a),
        throwsA(isA<InventoryException>()),
      );
      await c.returnSale(sale);
      await c.disassemble(assemblyId: a);
      expect(c.unitById(output.id)?.status, 'disposed');
    },
  );
  test('SKU or price changes preserve historical unit cost and UID', () async {
    final c = await controller(demo: true);
    final original = c.unitsFor('demo-hht').first;
    await c.saveProduct(
      c
          .productById('demo-hht')!
          .copyWith(name: 'Hoa hồng trắng mới', salePrice: 90000),
    );
    expect(c.unitById(original.id)?.cost, original.cost);
    expect(c.unitById(original.id)?.code, original.code);
    await expectLater(
      c.saveProduct(
        c.productById('demo-hht')!.copyWith(trackingMode: 'quantity'),
      ),
      throwsA(isA<InventoryException>()),
    );
  });
  test('quantity stock cannot become negative; serialized stocktake cannot restore sold items', () async {
    final c = await controller(demo: true);
    await expectLater(
      c.sellUnits(
        unitIds: [],
        total: 1,
        quantityLines: const [
          QuantityLine(productId: 'demo-xop', quantity: 16),
        ],
      ),
      throwsA(isA<InventoryException>()),
    );
    expect(c.stockFor('demo-xop').projected, 15);
    final uid = c.unitsFor('demo-hht').first.id;
    await c.sellUnits(unitIds: [uid], total: 10);
    await expectLater(
      c.reconcileStocktake(
        missingUnitIds: [],
        foundUnitIds: [uid],
        note: 'Tìm thấy',
      ),
      throwsA(isA<InventoryException>()),
    );
  });
  test('completed assembly cost is frozen when later material receipts change average cost', () async {
    final c = await controller(demo: true);
    final a = await c.createAssembly(
      name: 'Bình giá vốn cố định',
      laborCost: 50000,
      quantityLines: const [QuantityLine(productId: 'demo-xop', quantity: 1)],
    );
    await c.reserveUnits(
      assemblyId: a,
      unitIds: [c.unitsFor('demo-binh').first.id],
    );
    final unit = await c.completeAssembly(a);
    expect(unit.cost, 120000);
    await c.receiveQuantity(
      productId: 'demo-xop',
      quantity: 100,
      unitCost: 50000,
    );
    expect(c.assemblyCost(c.assemblyById(a)!), 120000);
    expect(c.unitById(unit.id)?.cost, 120000);
  });

  test('template creates draft but never chooses serialized UID without physical scan', () async {
    final c = await controller(demo: true);
    final a = await c.createFromTemplate('demo-template');
    expect(c.assemblyById(a)?.unitIds, isEmpty);
    expect(c.assemblyById(a)?.quantityLines.single.productId, 'demo-xop');
    expect(c.stockFor('demo-hht').projected, 24);
    expect(c.stockFor('demo-xop').projected, 15);
  });
  test(
    'storage failure rolls back both visible inventory and outbox',
    () async {
      final store = FailingStore();
      final c = await controller(store: store);
      await c.saveProduct(
        const Product(id: 'rose', sku: 'HHT', name: 'Hoa hồng trắng'),
      );
      store.failNext = true;
      await expectLater(
        c.receiveStock(productId: 'rose', quantity: 5),
        throwsStateError,
      );
      expect(c.units, isEmpty);
      expect(c.pendingCount, 1);
      final snapshot = await store.load();
      expect(snapshot.outbox, hasLength(1));
    },
  );
  test(
    'backup never contains authentication token and keeps queue/cursor',
    () async {
      final c = await controller();
      await c.saveProduct(
        const Product(id: 'rose', sku: 'HHT', name: 'Hoa hồng trắng'),
      );
      final backup = jsonDecode(c.exportBackup()) as Map;
      expect(backup['format'], 'nxd-inventory-backup');
      expect((backup['outbox'] as List).length, 1);
      expect((backup['settings'] as Map).containsKey('token'), false);
      final other = await controller();
      await other.restoreBackup(c.exportBackup());
      expect(other.products.single.id, 'rose');
      expect(other.settings.hasToken, false);
    },
  );
}

class FailingStore extends MemoryInventoryStore {
  bool failNext = false;
  @override
  Future<void> save(LocalSnapshot snapshot) async {
    if (failNext) {
      failNext = false;
      throw StateError('disk unavailable');
    }
    await super.save(snapshot);
  }
}
