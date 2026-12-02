import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlykho_nxd/domain/models.dart';
import 'package:quanlykho_nxd/printing/label_models.dart';
import 'package:quanlykho_nxd/printing/printer_settings_store.dart';
import 'package:quanlykho_nxd/printing/printer_settings_store_io.dart';

void main() {
  late Directory directory;
  late String path;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('nxd-máy in-');
    path = '${directory.path}/nxd_printer_settings.json';
  });
  tearDown(() async => directory.delete(recursive: true));

  test(
    'first load returns safe system-print defaults without writing inventory',
    () async {
      final settings = await FilePrinterSettingsStore(path: path).load();
      expect(settings.method, LabelPrintMethod.system);
      expect(settings.host, isEmpty);
      expect(await directory.list().toList(), isEmpty);
    },
  );

  test(
    'settings persist across reopen with Unicode paths and no inventory files',
    () async {
      const expected = LabelPrinterSettings(
        method: LabelPrintMethod.tspl,
        paper: LabelPaper.roll,
        host: '192.0.2.10',
        port: 9101,
        widthMm: 40,
        heightMm: 30,
        gapMm: 3,
        dpi: 300,
      );
      await FilePrinterSettingsStore(path: path).save(expected);
      final actual = await FilePrinterSettingsStore(path: path).load();
      expect(actual.toJson(), expected.toJson());
      final json =
          jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
      expect(json.keys.toSet(), {'schemaVersion', 'settings'});
      expect(json['schemaVersion'], 1);
      expect((await directory.list().toList()).map((file) => file.path), [
        path,
      ]);
    },
  );

  test(
    'second save replaces profile and retains previous complete copy',
    () async {
      const previous = LabelPrinterSettings();
      const next = LabelPrinterSettings(
        method: LabelPrintMethod.zpl,
        host: 'printer.local',
      );
      final store = FilePrinterSettingsStore(path: path);
      await store.save(previous);
      await store.save(next);
      expect((await store.load()).toJson(), next.toJson());
      final backup = jsonDecode(
        await File('$path.previous').readAsString(),
      ) as Map<String, dynamic>;
      expect(backup['settings'], previous.toJson());
      expect(
        await directory
            .list()
            .where((entity) => entity.path.endsWith('.tmp'))
            .toList(),
        isEmpty,
      );
    },
  );

  test('corrupt JSON is preserved and actionable; saving explicit new profile repairs it', () async {
    await File(path).writeAsString('{broken', flush: true);
    final store = FilePrinterSettingsStore(path: path);
    await expectLater(
      store.load(),
      throwsA(
        isA<InventoryException>().having(
          (error) => error.message,
          'message',
          contains('nhập lại'),
        ),
      ),
    );
    expect(await File(path).readAsString(), '{broken');
    await store.save(const LabelPrinterSettings());
    expect((await store.load()).method, LabelPrintMethod.system);
    expect(await File('$path.previous').readAsString(), '{broken');
  });

  test(
    'unsupported settings schema and oversized files are not accepted',
    () async {
      final store = FilePrinterSettingsStore(path: path);
      await File(path).writeAsString(
        jsonEncode({
          'schemaVersion': 99,
          'settings': const LabelPrinterSettings().toJson(),
        }),
      );
      await expectLater(store.load(), throwsA(isA<InventoryException>()));
      await File(path).writeAsString('x' * (64 * 1024 + 1));
      await expectLater(store.load(), throwsA(isA<InventoryException>()));
    },
  );

  test('invalid new profile leaves the existing valid file byte-for-byte unchanged', () async {
    final store = FilePrinterSettingsStore(path: path);
    await store.save(const LabelPrinterSettings());
    final bytes = await File(path).readAsBytes();
    await expectLater(
      store.save(const LabelPrinterSettings(widthMm: 0)),
      throwsA(isA<InventoryException>()),
    );
    expect(await File(path).readAsBytes(), bytes);
  });

  test(
    'failed backup publication retains old profile and cleans staged files',
    () async {
      final store = FilePrinterSettingsStore(path: path);
      await store.save(const LabelPrinterSettings());
      final bytes = await File(path).readAsBytes();
      await Directory('$path.previous').create();
      await expectLater(
        store.save(const LabelPrinterSettings(widthMm: 60)),
        throwsA(isA<InventoryException>()),
      );
      expect(await File(path).readAsBytes(), bytes);
      expect((await store.load()).widthMm, 50);
      expect(
        await directory
            .list()
            .where((entity) => entity.path.endsWith('.tmp'))
            .toList(),
        isEmpty,
      );
    },
  );

  test('missing current after interrupted replacement recovers previous complete settings', () async {
    final store = FilePrinterSettingsStore(path: path);
    await store.save(const LabelPrinterSettings(widthMm: 40));
    await store.save(const LabelPrinterSettings(widthMm: 60));
    await File(path).delete();
    expect((await FilePrinterSettingsStore(path: path).load()).widthMm, 40);
  });

  test('separate store instances serialize concurrent saves to the same device profile', () async {
    final a = FilePrinterSettingsStore(path: path);
    final b = FilePrinterSettingsStore(path: path);
    await Future.wait([
      a.save(const LabelPrinterSettings(widthMm: 40)),
      b.save(const LabelPrinterSettings(widthMm: 60)),
    ]);
    expect((await a.load()).widthMm, 60);
    expect(
      await directory
          .list()
          .where((entity) => entity.path.endsWith('.tmp'))
          .toList(),
      isEmpty,
    );
  });

  test(
    'memory preview settings remain isolated per store and validate updates',
    () async {
      final a = MemoryPrinterSettingsStore();
      final b = MemoryPrinterSettingsStore();
      await a.save(const LabelPrinterSettings(widthMm: 40));
      expect((await a.load()).widthMm, 40);
      expect((await b.load()).widthMm, 50);
      await expectLater(
        a.save(const LabelPrinterSettings(heightMm: 0)),
        throwsA(isA<InventoryException>()),
      );
      expect((await a.load()).widthMm, 40);
    },
  );
}
