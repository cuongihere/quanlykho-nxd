import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quanlykho_nxd/application/inventory_controller.dart';
import 'package:quanlykho_nxd/data/inventory_store.dart';
import 'package:quanlykho_nxd/domain/models.dart';
import 'package:quanlykho_nxd/ui/app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final font = FontLoader('NotoSans')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  for (final viewport in <String, Size>{
    'desktop-1366': const Size(1366, 768),
    'desktop-1920': const Size(1920, 1080),
    'android-390': const Size(390, 844),
    'android-360': const Size(360, 800),
    'android-412': const Size(412, 915),
  }.entries) {
    testWidgets('Tất cả màn hình không tràn ở ${viewport.key}', (tester) async {
      tester.view.physicalSize = viewport.value;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = InventoryController(store: MemoryInventoryStore(), demo: true);
      await c.initialize();
      addTearDown(c.dispose);
      final assemblyId = await c.createAssembly(
        name: 'Bình hồng trắng thanh lịch',
        productId: 'demo-tp',
        quantityLines: const [QuantityLine(productId: 'demo-xop', quantity: 1)],
        laborCost: 50000,
        salePrice: 450000,
      );
      await c.reserveUnits(
        assemblyId: assemblyId,
        unitIds: ['demo-hht-1', 'demo-hht-2', 'demo-binh-1'],
      );
      final routes = <String, String>{
        'dashboard': '/dashboard',
        'products': '/products',
        'product-detail': '/products/demo-hht',
        'unit-detail': '/units/demo-hht-3',
        'units': '/units',
        'receive': '/receive',
        'sales': '/sales',
        'assemblies': '/assemblies',
        'assembly-detail': '/assemblies/$assemblyId',
        'templates': '/templates',
        'stocktake': '/stocktake',
        'transactions': '/transactions',
        'sync': '/sync',
        'settings': '/settings',
      };
      for (final route in routes.entries) {
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: KhoHoaApp(
              key: UniqueKey(),
              controller: c,
              initialRoute: route.value,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '${viewport.key}/${route.key}',
        );
        if (const bool.fromEnvironment('DUMP_UI')) {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final dir = Directory('docs/ui/screenshots')
              ..createSync(recursive: true);
            File('${dir.path}/${viewport.key}-${route.key}.png')
                .writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Màn hình Android 360dp có thể mở menu điều hướng', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = InventoryController(store: MemoryInventoryStore(), demo: true);
    await c.initialize();
    addTearDown(c.dispose);
    await tester.pumpWidget(KhoHoaApp(controller: c));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Khác'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav/stocktake')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav/stocktake')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Kiểm kê'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
