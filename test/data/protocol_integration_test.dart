import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlykho_nxd/application/inventory_controller.dart';
import 'package:quanlykho_nxd/data/inventory_store.dart';
import 'package:quanlykho_nxd/domain/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('actual Flutter outbox commands pass the Apps Script domain validator end to end', () async {
    final c = InventoryController(store: MemoryInventoryStore());
    await c.initialize();
    c.setForeground(false);
    addTearDown(c.dispose);
    await c.saveProduct(
      const Product(id: 'rose', sku: 'HHT', name: 'Hoa hồng trắng'),
    );
    await c.saveProduct(
      const Product(
        id: 'vase',
        sku: 'BINH',
        name: 'Bình sứ',
        category: 'Bình hoa',
        unit: 'Cái',
      ),
    );
    await c.saveProduct(
      const Product(
        id: 'foam',
        sku: 'XOP',
        name: 'Xốp',
        category: 'Phụ kiện',
        trackingMode: 'quantity',
        unit: 'Miếng',
      ),
    );
    final roses = await c.receiveStock(
      productId: 'rose',
      quantity: 4,
      unitCost: 15000,
    );
    final vases = await c.receiveStock(
      productId: 'vase',
      quantity: 2,
      unitCost: 60000,
    );
    await c.receiveQuantity(productId: 'foam', quantity: 10, unitCost: 10000);
    await c.saveTemplate(
      const AssemblyTemplate(
        id: 'template',
        name: 'Bình tiêu chuẩn',
        lines: [
          QuantityLine(productId: 'rose', quantity: 2),
          QuantityLine(productId: 'vase', quantity: 1),
          QuantityLine(productId: 'foam', quantity: 0.5),
        ],
        laborCost: 50000,
        salePrice: 450000,
      ),
    );
    final id = await c.createFromTemplate('template');
    await c.reserveUnits(
      assemblyId: id,
      unitIds: [roses[0].id, roses[1].id, roses[2].id, vases[0].id],
    );
    await c.releaseUnits(assemblyId: id, unitIds: [roses[2].id]);
    final output = await c.completeAssembly(id);
    final sale = await c.sellUnits(unitIds: [output.id], total: 450000);
    await c.returnSale(sale);
    await c.disassemble(assemblyId: id, recoverQuantity: true);
    await c.moveUnit(unitId: roses[0].id, location: 'Kệ B');
    await c.reconcileStocktake(
      missingUnitIds: [roses[1].id],
      foundUnitIds: [],
      note: 'Không tìm thấy sau kiểm kê',
    );
    await c.reconcileStocktake(
      missingUnitIds: [],
      foundUnitIds: [roses[1].id],
      note: 'Tìm thấy lại trong hộp',
    );
    await c.adjustQuantity(
      productId: 'foam',
      actualQuantity: 9.5,
      reason: 'Kiểm kê thực tế',
    );
    final quantitySale = await c.sellUnits(
      unitIds: [roses[2].id],
      quantityLines: const [QuantityLine(productId: 'foam', quantity: 1.5)],
      total: 60000,
    );
    await c.returnSale(quantitySale);
    final fixture = {
      'transactions': c.pendingTransactions.map((e) => e.toWire()).toList(),
    };
    final exportPath = Platform.environment['NXD_FIXTURE_PATH'];
    if (exportPath != null) {
      await File(exportPath)
          .writeAsString(const JsonEncoder.withIndent('  ').convert(fixture));
    }
    final process = await Process.start('node', [
      '-e',
      r'''
const fs=require('fs'); const domain=require('./backend/Domain.gs');
const input=JSON.parse(fs.readFileSync(0,'utf8')); let state={entities:Object.create(null),events:[],latestSeq:0};
for(const tx of input.transactions){
 try {const prepared=domain.prepare(state,tx,tx.deviceId,new Date().toISOString()); state=prepared.state;state.events.push(prepared.event);state.latestSeq=prepared.event.seq;}
 catch(e){process.stderr.write(JSON.stringify({type:tx.type,label:tx.label,code:e.code,message:e.message}));process.exit(1);}
}
process.stdout.write(JSON.stringify({count:state.events.length,entities:state.entities}));
''',
    ]);
    process.stdin.write(jsonEncode(fixture));
    await process.stdin.close();
    final stdoutFuture = process.stdout.transform(utf8.decoder).join();
    final stderrFuture = process.stderr.transform(utf8.decoder).join();
    final exitCode = await process.exitCode;
    final outputText = await stdoutFuture;
    final errorText = await stderrFuture;
    expect(exitCode, 0, reason: errorText);
    final result = jsonDecode(outputText) as Map;
    expect(result['count'], c.pendingTransactions.length);
    final entities = result['entities'] as Map;
    expect(
      ((entities['stock/foam'] as Map)['data'] as Map)['quantity'],
      c.stockFor('foam').projected,
    );
    expect(
      ((entities['units/${output.id}'] as Map)['data'] as Map)['status'],
      'disposed',
    );
  });
}
