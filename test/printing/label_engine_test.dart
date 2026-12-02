import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';
import 'package:quanlykho_nxd/domain/models.dart';
import 'package:quanlykho_nxd/printing/label_encoders.dart';
import 'package:quanlykho_nxd/printing/label_models.dart';
import 'package:quanlykho_nxd/printing/label_renderer.dart';

const _uid = '550e8400-e29b-41d4-a716-446655440000';
const _label = LabelItem(
  uid: _uid,
  code: 'HHT-$_uid',
  name: 'Hoa hồng trắng',
  sku: 'HHT',
);

LabelBitmap _tiny(List<List<int>> black) {
  final width = black.first.length;
  final rgba = Uint8List(width * black.length * 4);
  for (var row = 0; row < black.length; row++) {
    for (var column = 0; column < width; column++) {
      final offset = (row * width + column) * 4;
      final channel = black[row][column] == 1 ? 0 : 255;
      rgba[offset] = channel;
      rgba[offset + 1] = channel;
      rgba[offset + 2] = channel;
      rgba[offset + 3] = 255;
    }
  }
  return LabelBitmap(
    width: width,
    height: black.length,
    rgba: rgba,
    png: Uint8List(0),
  );
}

int _pageCount(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page(?:\s|/|>)').allMatches(latin1.decode(pdf)).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'settings round-trip is device-local and copies are never persisted',
    () {
      const settings = LabelPrinterSettings(
        method: LabelPrintMethod.tspl,
        host: '192.168.1.50',
        widthMm: 40,
        heightMm: 30,
        dpi: 300,
      );
      settings.validate(requireConnection: true);
      final json = settings.toJson();
      expect(json.containsKey('copies'), false);
      final restored = LabelPrinterSettings.fromJson(
        jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
      );
      expect(restored.toJson(), json);
      expect(restored.widthDots, 472);
      expect(restored.heightDots, 354);
      expect(
        () => LabelPrinterSettings.fromJson({...json, 'method': 'escpos'}),
        throwsA(isA<InventoryException>()),
      );
      expect(
        () => LabelPrinterSettings.fromJson({...json, 'schemaVersion': 2}),
        throwsA(isA<InventoryException>()),
      );
    },
  );

  test('LAN settings reject invalid addresses, ports, paper and non-finite dimensions', () {
    const base = LabelPrinterSettings(method: LabelPrintMethod.tspl);
    for (final host in [
      '',
      'https://192.168.1.10',
      '192.168.1.10:9100',
      '192.168.1.999',
      '192.168.1.010',
      '192.168.1',
      '../printer',
      'printer\r\nPRINT 1,20',
      '-printer',
      ' printer ',
    ]) {
      expect(
        () => base.copyWith(host: host).validate(requireConnection: true),
        throwsA(isA<InventoryException>()),
        reason: host,
      );
    }
    for (final host in ['192.168.1.10', 'printer.local', 'kho-hoa-printer']) {
      base.copyWith(host: host).validate(requireConnection: true);
    }
    expect(
      () => base.copyWith(host: 'printer', port: 65536).validate(),
      throwsA(isA<InventoryException>()),
    );
    expect(
      () => base.copyWith(paper: LabelPaper.a4).validate(),
      throwsA(isA<InventoryException>()),
    );
    expect(
      () => base.copyWith(widthMm: double.nan).validate(),
      throwsA(isA<InventoryException>()),
    );
    expect(
      () => base.copyWith(heightMm: 101).validate(),
      throwsA(isA<InventoryException>()),
    );
    expect(
      () => base.copyWith(gapMm: -1).validate(),
      throwsA(isA<InventoryException>()),
    );
    expect(
      () => base.copyWith(dpi: 600).validate(),
      throwsA(isA<InventoryException>()),
    );
    // An unfinished address does not prevent rendering the label preview.
    base.validate();
  });

  test('jobs reject duplicate UID and bound copies before printing', () {
    expect(
      () => validateLabelJob([_label, _label], 1),
      throwsA(isA<InventoryException>()),
    );
    expect(
      () => validateLabelJob([_label], 0),
      throwsA(isA<InventoryException>()),
    );
    expect(
      () => validateLabelJob([_label], 21),
      throwsA(isA<InventoryException>()),
    );
    expect(() => validateLabelJob([], 1), throwsA(isA<InventoryException>()));
    final items = List.generate(
      26,
      (i) => LabelItem(uid: 'id-$i', code: 'HHT-$i', name: 'Hoa', sku: 'HHT'),
    );
    expect(
      () => validateLabelJob(items, 20),
      throwsA(isA<InventoryException>()),
    );
    validateLabelJob([_label], 2);
  });

  test(
    'TSPL and ZPL have opposite black-dot polarity and white row padding',
    () {
      final bitmap = _tiny([
        [1, 0, 1, 0, 0, 0, 0, 0, 1],
        [0, 0, 0, 0, 0, 0, 0, 0, 0],
      ]);
      expect(packLabelBits(bitmap), [0xa0, 0x80, 0x00, 0x00]);
      expect(packLabelBits(bitmap, blackIsOne: false), [
        0x5f,
        0x7f,
        0xff,
        0xff,
      ]);
      final transparent = _tiny([
        [1],
      ]);
      transparent.rgba[3] = 0;
      expect(packLabelBits(transparent), [0x00]);
    },
  );

  test('TSC manual arrow fixture is packed as documented', () {
    // Official BITMAP example pages 67–69: shaded cells have bit0, white bit1.
    const expectedTspl = [
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
      0x00,
      0x07,
      0xff,
      0x03,
      0xff,
      0x11,
      0xff,
      0x18,
      0xff,
      0x1c,
      0x7f,
      0x1e,
      0x3f,
      0x1f,
      0x1f,
      0x1f,
      0x8f,
      0x1f,
      0xc7,
      0x1f,
      0xe3,
      0x1f,
      0xf7,
      0x1f,
      0xff,
      0x1f,
      0xff,
    ];
    final rows = <List<int>>[];
    for (var row = 0; row < 16; row++) {
      rows.add(
        List.generate(
          16,
          (x) => (expectedTspl[row * 2 + x ~/ 8] & (1 << (7 - x % 8))) == 0
              ? 1
              : 0,
        ),
      );
    }
    expect(packLabelBits(_tiny(rows), blackIsOne: false), expectedTspl);
  });

  test(
    'rendered QR is exact UID with integer modules and clear quiet zone',
    () async {
      final renderer = LabelRenderer();
      const settings = LabelPrinterSettings(widthMm: 50, heightMm: 30);
      final bitmap = await renderer.render(_label, settings);
      expect(bitmap.width, 400);
      expect(bitmap.height, 240);
      final decoded = img.decodePng(bitmap.png)!;
      expect(decoded.width, bitmap.width);
      expect(decoded.height, bitmap.height);
      final geometry = bitmap.qr!;
      expect(geometry.modulePixels, greaterThanOrEqualTo(2));
      final expected = QrImage(
        QrCode.fromData(data: _uid, errorCorrectLevel: QrErrorCorrectLevel.M),
      );
      expect(geometry.moduleCount, expected.moduleCount);
      for (var y = 0; y < geometry.size; y++) {
        for (var x = 0; x < geometry.size; x++) {
          final row = y ~/ geometry.modulePixels - 4;
          final column = x ~/ geometry.modulePixels - 4;
          final dark =
              row >= 0 &&
              column >= 0 &&
              row < expected.moduleCount &&
              column < expected.moduleCount &&
              expected.isDark(row, column);
          final offset =
              ((geometry.top + y) * bitmap.width + geometry.left + x) * 4;
          expect(bitmap.rgba[offset], dark ? 0 : 255, reason: 'QR pixel $x,$y');
          expect(
            decoded.getPixel(geometry.left + x, geometry.top + y).r.toInt(),
            bitmap.rgba[offset],
          );
        }
      }
      final changed = await renderer.render(
        LabelItem(
          uid: '550e8400-e29b-41d4-a716-446655440001',
          code: _label.code,
          name: _label.name,
          sku: _label.sku,
        ),
        settings,
      );
      expect(changed.png, isNot(orderedEquals(bitmap.png)));
      if (const bool.fromEnvironment('DUMP_LABELS')) {
        final directory = Directory('docs/printing/samples')
          ..createSync(recursive: true);
        File('${directory.path}/tem-50x30-203dpi.png')
            .writeAsBytesSync(bitmap.png);
      }
    },
  );

  test('Vietnamese name, full code and QR fit supported small/large label presets', () async {
    final renderer = LabelRenderer();
    for (final size in [
      (30.0, 20.0),
      (40.0, 30.0),
      (50.0, 30.0),
      (60.0, 40.0),
      (100.0, 100.0),
    ]) {
      for (final dpi in [203, 300]) {
        final settings = LabelPrinterSettings(
          widthMm: size.$1,
          heightMm: size.$2,
          dpi: dpi,
        );
        final bitmap = await renderer.render(_label, settings);
        expect(bitmap.width, settings.widthDots);
        expect(bitmap.height, settings.heightDots);
        final qr = bitmap.qr!;
        expect(qr.left + qr.size, lessThanOrEqualTo(bitmap.width));
        expect(qr.top + qr.size, lessThanOrEqualTo(bitmap.height));
        if (const bool.fromEnvironment('DUMP_LABELS') &&
            (size.$1 == 40 || size.$1 == 60)) {
          final directory = Directory('docs/printing/samples')
            ..createSync(recursive: true);
          File(
            '${directory.path}/tem-${size.$1.toInt()}x${size.$2.toInt()}-${dpi}dpi.png',
          ).writeAsBytesSync(bitmap.png);
        }
      }
    }
  });

  test(
    'printer commands contain complete raster and exact physical size/copies',
    () async {
      const settings = LabelPrinterSettings(
        widthMm: 50,
        heightMm: 30,
        gapMm: 2,
      );
      final bitmap = await LabelRenderer().render(_label, settings);
      final tspl = encodeTsplLabel(bitmap, settings, copies: 2);
      final header = ascii.encode(
        'SIZE 50 mm,30 mm\r\nGAP 2 mm,0 mm\r\nDIRECTION 0,0\r\nREFERENCE 0,0\r\nOFFSET 0 mm\r\nCLS\r\nBITMAP 0,0,50,240,0,',
      );
      expect(tspl.take(header.length), header);
      expect(
        tspl.skip(header.length).take(12000),
        packLabelBits(bitmap, blackIsOne: false),
      );
      expect(
        ascii.decode(tspl.sublist(header.length + 12000)),
        '\r\nPRINT 1,2\r\n',
      );
      final zpl = ascii.decode(encodeZplLabel(bitmap, settings, copies: 2));
      expect(zpl, startsWith('^XA\n^PW400\n^LL240\n^MNY\n'));
      expect(zpl, contains('^GFA,12000,12000,50,'));
      expect(zpl, endsWith('^PQ2,0,1,N\n^XZ\n'));
      expect(zpl.contains(_uid), false);
      expect(
        ascii.decode(encodeZplLabel(bitmap, settings.copyWith(gapMm: 0))),
        contains('^MNN'),
      );
      expect(
        () => encodeTsplLabel(bitmap, settings.copyWith(dpi: 300)),
        throwsA(isA<InventoryException>()),
      );
      expect(
        () => encodeZplLabel(bitmap, settings, copies: 21),
        throwsA(isA<InventoryException>()),
      );
    },
  );

  test(
    'roll PDF preserves millimetres and produces one page per physical label',
    () async {
      final pdf = await LabelRenderer().buildPdf(
        [_label],
        const LabelPrinterSettings(),
        copies: 2,
      );
      expect(_pageCount(pdf), 2);
      final text = latin1.decode(pdf);
      final box = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([0-9.]+)\s+([0-9.]+)\s*\]')
          .firstMatch(text);
      expect(box, isNotNull);
      expect(double.parse(box!.group(1)!), closeTo(50 * 72 / 25.4, 0.01));
      expect(double.parse(box.group(2)!), closeTo(30 * 72 / 25.4, 0.01));
      if (const bool.fromEnvironment('DUMP_LABELS')) {
        final directory = Directory('docs/printing/samples')
          ..createSync(recursive: true);
        File('${directory.path}/tem-cuon-50x30.pdf').writeAsBytesSync(pdf);
      }
    },
  );

  test(
    'A4 PDF fits a physical-size grid without clipping extra labels',
    () async {
      final items = List.generate(
        3,
        (i) => LabelItem(
          uid: '$_uid-$i',
          code: 'HHT-$_uid-$i',
          name: 'Bình hoa thành phẩm',
          sku: 'TP',
        ),
      );
      final pdf = await LabelRenderer().buildPdf(
        items,
        const LabelPrinterSettings(
          paper: LabelPaper.a4,
          widthMm: 100,
          heightMm: 100,
        ),
      );
      expect(_pageCount(pdf), 2);
      if (const bool.fromEnvironment('DUMP_LABELS')) {
        final directory = Directory('docs/printing/samples')
          ..createSync(recursive: true);
        File('${directory.path}/tem-a4-100x100.pdf').writeAsBytesSync(pdf);
      }
    },
  );
}
