import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:quanlykho_nxd/domain/models.dart';
import 'package:quanlykho_nxd/printing/label_models.dart';
import 'package:quanlykho_nxd/printing/label_printing_service.dart';
import 'package:quanlykho_nxd/printing/label_renderer.dart';
import 'package:quanlykho_nxd/ui/label_print_dialog.dart';
import 'package:quanlykho_nxd/ui/theme.dart';

const _labels = [
  LabelItem(
    uid: '56235964-4e5f-45c8-b985-b55a5f91ec13',
    code: 'HHT-56235964-4e5f-45c8-b985-b55a5f91ec13',
    name: 'Hoa hồng trắng cành dài',
    sku: 'HHT',
  ),
  LabelItem(
    uid: '29932c52-d856-4ad5-874c-bcb19c882100',
    code: 'HHT-29932c52-d856-4ad5-874c-bcb19c882100',
    name: 'Hoa hồng trắng cành dài',
    sku: 'HHT',
  ),
];

class _FakePrinter implements LabelPrintingService {
  LabelPrinterSettings settings = const LabelPrinterSettings();
  final previews = <String>[];
  final jobs = <List<LabelItem>>[];
  final copies = <int>[];
  int saved = 0, probes = 0;
  Object? loadError, printError;
  bool cancel = false;
  Completer<LabelPrintResult>? gate;
  LabelBitmap? previewBitmap;

  @override
  Future<LabelPrinterSettings> loadSettings() async {
    if (loadError != null) throw loadError!;
    return settings;
  }

  @override
  Future<void> saveSettings(LabelPrinterSettings value) async {
    saved++;
    settings = value;
  }

  @override
  Future<LabelBitmap> preview(
    LabelItem item,
    LabelPrinterSettings value,
  ) async {
    previews.add(item.uid);
    if (previewBitmap != null) return previewBitmap!;
    final image = img.Image(width: 2, height: 2);
    img.fill(image, color: img.ColorRgb8(255, 255, 255));
    return LabelBitmap(
      width: 2,
      height: 2,
      rgba: Uint8List.fromList(List.filled(16, 255)),
      png: Uint8List.fromList(img.encodePng(image)),
    );
  }

  @override
  Future<void> testConnection(LabelPrinterSettings value) async {
    probes++;
  }

  @override
  Future<LabelPrintResult> printLabels(
    List<LabelItem> items,
    LabelPrinterSettings value, {
    int copies = 1,
  }) async {
    jobs.add(List.of(items));
    this.copies.add(copies);
    if (printError != null) throw printError!;
    if (gate != null) return gate!.future;
    return LabelPrintResult(
      cancelled: cancel,
      labelCount: cancel ? 0 : items.length * copies,
      viaSystem: value.method == LabelPrintMethod.system,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

  Future<void> open(
    WidgetTester tester,
    _FakePrinter printer, {
    Size size = const Size(1366, 950),
    List<LabelItem> labels = _labels,
    bool settingsOnly = false,
    GlobalKey? boundary,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: Scaffold(
            body: LabelPrintDialog(
              service: printer,
              labels: labels,
              settingsOnly: settingsOnly,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(360, 800), const Size(1366, 768)]) {
    for (final method in [LabelPrintMethod.system, LabelPrintMethod.tspl]) {
      testWidgets(
        'In tem không tràn ở ${size.width}dp, ${method.name}; mở/xem trước không in',
        (tester) async {
          final printer = _FakePrinter()
            ..settings = LabelPrinterSettings(
              method: method,
              host: '192.168.1.50',
            );
          await open(tester, printer, size: size);
          expect(tester.takeException(), isNull);
          expect(find.text('2 UID × 1 bản = 2 tem'), findsOneWidget);
          expect(printer.jobs, isEmpty);
          expect(printer.probes, 0);
          expect(printer.saved, 0);
          expect(printer.previews, [_labels.first.uid]);
          await tester.ensureVisible(
            find.byKey(const ValueKey('label-copies')),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  testWidgets('Chọn đúng UID và số bản; in thử luôn gửi đúng một tem', (
    tester,
  ) async {
    final printer = _FakePrinter();
    await open(tester, printer);
    await tap(tester, 'label-select-${_labels.first.uid}');
    await tester.ensureVisible(find.byKey(const ValueKey('label-copies')));
    await tester.enterText(find.byKey(const ValueKey('label-copies')), '3');
    await tester.pumpAndSettle();
    expect(find.text('1 UID × 3 bản = 3 tem'), findsOneWidget);
    expect(printer.previews.last, _labels.last.uid);
    await tap(tester, 'print-one-label');
    expect(printer.jobs.single.map((label) => label.uid), [_labels.last.uid]);
    expect(printer.copies.single, 1);
    await tap(tester, 'print-selected-labels');
    expect(printer.jobs.last.map((label) => label.uid), [_labels.last.uid]);
    expect(printer.copies, [1, 3]);
    expect(
      find.text('Đã chuyển 3 tem tới hệ thống in. Kiểm tra tem thực tế.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Tìm kiếm giữ lựa chọn cũ; bỏ chọn không còn nút in', (
    tester,
  ) async {
    final printer = _FakePrinter();
    await open(tester, printer);
    final search = find.byKey(const ValueKey('label-unit-search'));
    await tester.ensureVisible(search);
    await tester.enterText(search, _labels.last.uid);
    await tester.pumpAndSettle();
    expect(find.text('2 UID × 1 bản = 2 tem'), findsOneWidget);
    await tap(tester, 'clear-label-selection');
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('print-selected-labels')),
          )
          .onPressed,
      isNull,
    );
    await tap(tester, 'select-all-labels');
    await tap(tester, 'print-selected-labels');
    expect(printer.jobs.single.map((label) => label.uid), [_labels.last.uid]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Lưu cấu hình và kiểm tra LAN không gửi lệnh in', (tester) async {
    final printer = _FakePrinter()
      ..settings = const LabelPrinterSettings(
        method: LabelPrintMethod.zpl,
        host: '192.168.1.50',
      );
    await open(tester, printer, settingsOnly: true, size: const Size(360, 800));
    expect(find.byKey(const ValueKey('print-selected-labels')), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('label-host')),
      '192.168.1.77',
    );
    await tap(tester, 'test-printer-connection');
    expect(printer.probes, 1);
    expect(printer.jobs, isEmpty);
    await tap(tester, 'save-label-settings');
    expect(printer.saved, 1);
    expect(printer.settings.host, '192.168.1.77');
    expect(printer.settings.method, LabelPrintMethod.zpl);
    expect(printer.previews, isEmpty);
    expect(printer.jobs, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Cấu hình hỏng hiện lỗi, cho phép sửa và lưu lại mặc định an toàn',
    (tester) async {
      final printer = _FakePrinter()
        ..loadError = const InventoryException(
          'Cấu hình máy in đã lưu không hợp lệ.',
        );
      await open(tester, printer, settingsOnly: true);
      expect(find.text('Cấu hình máy in đã lưu không hợp lệ.'), findsOneWidget);
      await tap(tester, 'save-label-settings');
      expect(printer.saved, 1);
      expect(printer.settings.method, LabelPrintMethod.system);
      expect(printer.jobs, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Chặn bấm in lần hai khi lệnh đầu chưa hoàn tất', (tester) async {
    final printer = _FakePrinter()..gate = Completer<LabelPrintResult>();
    await open(tester, printer);
    final button = find.byKey(const ValueKey('print-selected-labels'));
    await tester.tap(button);
    await tester.pump();
    expect(printer.jobs.length, 1);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('print-one-label')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('close-label-dialog')))
          .onPressed,
      isNull,
    );
    printer.gate!.complete(
      const LabelPrintResult(cancelled: false, labelCount: 2, viaSystem: false),
    );
    await tester.pumpAndSettle();
    expect(printer.jobs.length, 1);
    expect(
      find.text('Đã gửi 2 tem tới máy in. Kiểm tra tem thực tế.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Lỗi in giữ nguyên lựa chọn và không tự in lại', (tester) async {
    final printer = _FakePrinter()
      ..printError = const InventoryException(
        'Mất kết nối khi gửi. Có thể một phần tem đã in; kiểm tra trước khi in lại.',
      );
    await open(tester, printer);
    await tap(tester, 'print-selected-labels');
    expect(printer.jobs.length, 1);
    expect(find.textContaining('Có thể một phần tem đã in'), findsOneWidget);
    expect(find.text('2 UID × 1 bản = 2 tem'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(printer.jobs.length, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Giới hạn 500 tem; in thử vẫn chỉ gửi một UID', (tester) async {
    final labels = List.generate(
      501,
      (index) => LabelItem(
        uid: 'uid-$index',
        code: 'HHT-$index',
        name: 'Hoa hồng trắng',
        sku: 'HHT',
      ),
    );
    final printer = _FakePrinter();
    await open(tester, printer, labels: labels);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('print-selected-labels')),
          )
          .onPressed,
      isNull,
    );
    await tap(tester, 'print-one-label');
    expect(printer.jobs.single.length, 1);
    expect(printer.copies.single, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  if (const bool.fromEnvironment('DUMP_LABEL_UI')) {
    for (final viewport in <String, Size>{
      'desktop-1366': const Size(1366, 768),
      'android-390': const Size(390, 844),
    }.entries) {
      testWidgets('Chụp giao diện in tem thật ${viewport.key}', (tester) async {
        const settings = LabelPrinterSettings(
          method: LabelPrintMethod.tspl,
          host: '192.168.1.50',
        );
        // Raster from the production renderer; the connection is never opened.
        final bitmap = await tester.runAsync(
          () => LabelRenderer().render(_labels.first, settings),
        );
        expect(bitmap, isNotNull);
        final renderedBitmap = bitmap!;
        final printer = _FakePrinter()
          ..settings = settings
          ..previewBitmap = renderedBitmap;
        final boundaryKey = GlobalKey();
        await open(
          tester,
          printer,
          size: viewport.value,
          boundary: boundaryKey,
        );
        final preview = find.byKey(const ValueKey('label-raster-preview'));
        expect(preview, findsOneWidget);
        // Image codecs run outside the widget test's fake clock. Await the
        // real PNG decode, then repaint before taking visual evidence.
        await tester.runAsync(
          () => precacheImage(
            MemoryImage(renderedBitmap.png),
            tester.element(preview),
          ),
        );
        await tester.pumpAndSettle();
        final displayedImage = tester.widget<RawImage>(
          find.descendant(of: preview, matching: find.byType(RawImage)),
        );
        expect(displayedImage.image, isNotNull);
        expect(displayedImage.image!.width, renderedBitmap.width);
        expect(displayedImage.image!.height, renderedBitmap.height);
        expect(tester.takeException(), isNull);
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final output = Directory('docs/ui/screenshots')
            ..createSync(recursive: true);
          File('${output.path}/${viewport.key}-label-print.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
        expect(printer.jobs, isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
