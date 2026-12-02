import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlykho_nxd/domain/models.dart';
import 'package:quanlykho_nxd/printing/label_models.dart';
import 'package:quanlykho_nxd/printing/label_printing_service.dart';
import 'package:quanlykho_nxd/printing/label_renderer.dart';
import 'package:quanlykho_nxd/printing/printer_connection.dart';
import 'package:quanlykho_nxd/printing/printer_settings_store.dart';

const first = LabelItem(
  uid: 'b0b4911e-1d70-46f6-96be-60526f20864f',
  code: 'HHT-b0b4911e-1d70-46f6-96be-60526f20864f',
  name: 'Hoa hồng trắng',
  sku: 'HHT',
);
const second = LabelItem(
  uid: '0371990e-4d23-4b35-a6fa-cab187818fea',
  code: 'HHT-0371990e-4d23-4b35-a6fa-cab187818fea',
  name: 'Hoa hồng trắng',
  sku: 'HHT',
);
const lan = LabelPrinterSettings(
  method: LabelPrintMethod.tspl,
  host: '192.168.1.50',
);

class _Renderer extends LabelRenderer {
  final rendered = <String>[];
  String? failOnUid;
  Completer<void>? waitBeforeRender;
  int? pdfCopies;

  @override
  Future<LabelBitmap> render(
    LabelItem item,
    LabelPrinterSettings settings,
  ) async {
    rendered.add(item.uid);
    await waitBeforeRender?.future;
    if (item.uid == failOnUid) {
      throw const InventoryException('Không tạo được tem.');
    }
    final rgba = Uint8List(settings.widthDots * settings.heightDots * 4)
      ..fillRange(0, settings.widthDots * settings.heightDots * 4, 255);
    return LabelBitmap(
      width: settings.widthDots,
      height: settings.heightDots,
      rgba: rgba,
      png: Uint8List(0),
    );
  }

  @override
  Future<Uint8List> buildPdf(
    List<LabelItem> items,
    LabelPrinterSettings settings, {
    int copies = 1,
  }) async {
    pdfCopies = copies;
    return Uint8List.fromList([37, 80, 68, 70]);
  }
}

class _Connection implements PrinterConnection {
  int probes = 0;
  final sent = <Uint8List>[];
  Object? failure;
  Completer<void>? pendingSend;

  @override
  Future<void> probe(String host, int port) async => probes++;

  @override
  Future<void> send(String host, int port, Uint8List bytes) async {
    sent.add(bytes);
    if (failure != null) throw failure!;
    await pendingSend?.future;
  }
}

class _Store implements PrinterSettingsStore {
  LabelPrinterSettings settings = const LabelPrinterSettings();
  int saves = 0;

  @override
  Future<LabelPrinterSettings> load() async => settings;

  @override
  Future<void> save(LabelPrinterSettings value) async {
    settings = value;
    saves++;
  }
}

void main() {
  late _Renderer renderer;
  late _Connection connection;
  late _Store store;
  late LabelPrintingService service;

  setUp(() {
    renderer = _Renderer();
    connection = _Connection();
    store = _Store();
    service = LabelPrintingService(
      renderer: renderer,
      connection: connection,
      settingsStore: store,
      systemPrintPdf: (bytes, settings) async => true,
    );
  });

  test(
    'preview, settings and connection probe never send a print job',
    () async {
      await service.loadSettings();
      await service.saveSettings(lan);
      await service.preview(first, lan);
      await service.testConnection(lan);
      expect(store.saves, 1);
      expect(connection.probes, 1);
      expect(connection.sent, isEmpty);
    },
  );

  test(
    'two distinct UIDs use one explicit send with requested copies',
    () async {
      final result = await service.printLabels([first, second], lan, copies: 3);
      expect(renderer.rendered, [first.uid, second.uid]);
      expect(connection.sent, hasLength(1));
      expect(result.labelCount, 6);
      expect(result.cancelled, isFalse);
      expect(result.viaSystem, isFalse);
      expect(result.message, contains('Kiểm tra tem thực tế'));
    },
  );

  test(
    'duplicate UID, bad connection and oversize count reject before sending',
    () async {
      await expectLater(
        service.printLabels([first, first], lan),
        throwsA(isA<InventoryException>()),
      );
      await expectLater(
        service.printLabels([first], lan.copyWith(host: 'http://printer')),
        throwsA(isA<InventoryException>()),
      );
      await expectLater(
        service.printLabels([first], lan, copies: 21),
        throwsA(isA<InventoryException>()),
      );
      final many = List.generate(
        26,
        (i) =>
            LabelItem(uid: 'unit-$i', code: 'HHT-$i', name: 'Hoa', sku: 'HHT'),
      );
      await expectLater(
        service.printLabels(many, lan, copies: 20),
        throwsA(isA<InventoryException>()),
      );
      expect(renderer.rendered, isEmpty);
      expect(connection.sent, isEmpty);
    },
  );

  test('a later rendering failure sends no partial selection', () async {
    renderer.failOnUid = second.uid;
    await expectLater(
      service.printLabels([first, second], lan),
      throwsA(isA<InventoryException>()),
    );
    expect(renderer.rendered, [first.uid, second.uid]);
    expect(connection.sent, isEmpty);
  });

  test('uncertain send never retries and releases the busy guard', () async {
    connection.failure = const InventoryException(
      'Kết nối bị ngắt. Có thể đã in một phần; không tự gửi lại.',
    );
    await expectLater(
      service.printLabels([first], lan),
      throwsA(isA<InventoryException>()),
    );
    expect(connection.sent, hasLength(1));
    connection.failure = null;
    await service.printLabels([first], lan);
    expect(connection.sent, hasLength(2));
  });

  test(
    'a double click or probe during a job cannot send a second job',
    () async {
      connection.pendingSend = Completer<void>();
      final firstJob = service.printLabels([first], lan);
      await Future<void>.delayed(Duration.zero);
      await expectLater(
        service.printLabels([second], lan),
        throwsA(isA<InventoryException>()),
      );
      await expectLater(
        service.testConnection(lan),
        throwsA(isA<InventoryException>()),
      );
      expect(connection.sent, hasLength(1));
      connection.pendingSend!.complete();
      await firstJob;
    },
  );

  test('selection is frozen while rendering awaits', () async {
    renderer.waitBeforeRender = Completer<void>();
    final selection = [first];
    final job = service.printLabels(selection, lan);
    selection.add(second);
    renderer.waitBeforeRender!.complete();
    final result = await job;
    expect(renderer.rendered, [first.uid]);
    expect(result.labelCount, 1);
  });

  test('cancelled system dialog is not reported as a printed label', () async {
    final system = LabelPrintingService(
      renderer: renderer,
      connection: connection,
      settingsStore: store,
      systemPrintPdf: (bytes, settings) async {
        expect(bytes, [37, 80, 68, 70]);
        return false;
      },
    );
    final result = await system.printLabels(
      [first],
      const LabelPrinterSettings(),
      copies: 2,
    );
    expect(renderer.pdfCopies, 2);
    expect(result.cancelled, isTrue);
    expect(result.labelCount, 0);
    expect(connection.sent, isEmpty);
  });
}
