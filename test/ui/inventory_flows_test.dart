import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quanlykho_nxd/application/inventory_controller.dart';
import 'package:quanlykho_nxd/data/inventory_store.dart';
import 'package:quanlykho_nxd/domain/models.dart';
import 'package:quanlykho_nxd/ui/app.dart';
import 'package:quanlykho_nxd/ui/services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final font = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await font.load();
  });

  Future<InventoryController> controller() async {
    final c = InventoryController(store: MemoryInventoryStore());
    await c.initialize();
    addTearDown(c.dispose);
    return c;
  }

  Future<void> open(
    WidgetTester tester,
    InventoryController c,
    String route, {
    UiServices services = const UiServices(),
  }) async {
    tester.view.physicalSize = const Size(1366, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      KhoHoaApp(controller: c, initialRoute: route, services: services),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    // The submit button remains busy while the confirmation dialog is open.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets(
    'Từ UID giữ nguyên liệu vào phiếu rồi tạo thành phẩm có UID mới',
    (tester) async {
      final c = await controller();
      await c.saveProduct(
        const Product(id: 'hht', sku: 'HHT', name: 'Hoa hồng trắng'),
      );
      final inputs = await c.receiveStock(
        productId: 'hht',
        quantity: 2,
        unitCost: 10000,
      );
      final id = await c.createAssembly(
        name: 'Bình thử nghiệm',
        laborCost: 15000,
        salePrice: 70000,
      );
      await open(tester, c, '/units/${inputs.first.id}');
      await press(tester, find.text('Dùng để cắm'));
      await tester.tap(find.text('Bình thử nghiệm'));
      await tester.pumpAndSettle();
      expect(c.unitById(inputs.first.id)!.status, 'reserved');
      expect(c.assemblyById(id)!.unitIds, [inputs.first.id]);
      await press(tester, find.text('Hoàn thành cắm hoa'));
      expect(find.text('Hoàn thành bình hoa?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Hoàn thành'));
      await tester.pumpAndSettle();
      final assembly = c.assemblyById(id)!;
      expect(assembly.status, 'completed');
      expect(c.unitById(inputs.first.id)!.status, 'assembled');
      expect(c.unitById(inputs.last.id)!.status, 'available');
      expect(c.unitById(assembly.outputUnitId!)!.isAvailable, isTrue);
      expect(c.unitById(assembly.outputUnitId!)!.cost, 25000);
      expect(find.text('Hoàn thành cắm hoa'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Nhập ba cành tạo ba UID; phải mở phiếu mới để nhập tiếp', (
    tester,
  ) async {
    final c = await controller();
    await c.saveProduct(
      const Product(id: 'hht', sku: 'HHT', name: 'Hoa hồng trắng'),
    );
    final printed = <StockUnit>[];
    await open(
      tester,
      c,
      '/receive?product=hht',
      services: UiServices(
        printUnits: (_, units) async => printed.addAll(units),
      ),
    );
    final quantity = find.byKey(const ValueKey('receive-quantity'));
    await tester.enterText(quantity, '2.5');
    await press(tester, find.byKey(const ValueKey('receive-submit')));
    expect(find.text('Hàng UID phải nhập số nguyên'), findsOneWidget);
    expect(c.units, isEmpty);

    await tester.enterText(quantity, '3');
    await press(tester, find.byKey(const ValueKey('receive-submit')));
    expect(find.text('Nhập hàng vào kho?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Nhập kho'));
    await tester.pumpAndSettle();

    expect(c.units.length, 3);
    expect(c.units.map((u) => u.id).toSet().length, 3);
    expect(c.stockFor('hht').confirmed, 0);
    expect(c.stockFor('hht').projected, 3);
    expect(c.pendingCount, 2);
    expect(find.text('2 chờ đồng bộ'), findsWidgets);
    final submit = find.descendant(
      of: find.byKey(const ValueKey('receive-submit')),
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await press(tester, find.widgetWithText(OutlinedButton, 'In tem'));
    expect(printed.map((u) => u.id).toSet(), c.units.map((u) => u.id).toSet());
    await press(tester, find.text('Tạo phiếu nhập tiếp theo'));
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    expect(c.units.length, 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Quét trùng UID không nhân đôi phiếu bán và xuất đúng một cành', (
    tester,
  ) async {
    final c = await controller();
    await c.saveProduct(
      const Product(
        id: 'hht',
        sku: 'HHT',
        name: 'Hoa hồng trắng',
        salePrice: 25000,
      ),
    );
    final units = await c.receiveStock(productId: 'hht', quantity: 2);
    await open(tester, c, '/sales');
    final scan = find.byKey(const ValueKey('sale-scan'));
    for (var i = 0; i < 2; i++) {
      await tester.enterText(scan, units.first.code);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    expect(find.text('${units.first.code} đã có trong phiếu.'), findsOneWidget);
    expect(c.units.where((u) => u.status == 'available').length, 2);
    await press(tester, find.byKey(const ValueKey('sale-submit')));
    expect(find.textContaining('1 UID và 0 loại vật tư'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Xuất bán'));
    await tester.pumpAndSettle();
    expect(c.unitById(units.first.id)!.status, 'sold');
    expect(c.unitById(units.last.id)!.status, 'available');
    expect(c.events.where((e) => e.kind == 'sale').length, 1);
    expect(c.stockFor('hht').projected, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Kiểm kê vật tư cho phép tồn thực tế bằng không và yêu cầu lý do',
    (tester) async {
      final c = await controller();
      await c.saveProduct(
        const Product(
          id: 'xop',
          sku: 'XOP',
          name: 'Xốp cắm hoa',
          trackingMode: 'quantity',
          unit: 'Miếng',
        ),
      );
      await c.receiveQuantity(productId: 'xop', quantity: 3);
      await open(tester, c, '/stocktake');
      await press(tester, find.text('Kiểm kê vật tư'));
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('XOP · Xốp cắm hoa').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, '0');
      await press(tester, find.text('Tiếp tục'));
      expect(find.text('Lý do kiểm kê vật tư'), findsOneWidget);
      expect(c.stockFor('xop').projected, 3);
      final reason = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(reason, 'Đếm thực tế đã dùng hết');
      await tester.tap(find.widgetWithText(FilledButton, 'Xác nhận'));
      await tester.pumpAndSettle();
      expect(c.stockFor('xop').projected, 0);
      expect(c.events.where((e) => e.kind == 'stocktake').length, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
