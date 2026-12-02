import 'dart:convert';
import 'dart:typed_data';

import '../domain/models.dart';
import 'label_models.dart';

/// MSB-first rows. Padding dots remain white, even for widths not divisible by 8.
Uint8List packLabelBits(LabelBitmap bitmap, {bool blackIsOne = true}) {
  if (bitmap.width < 1 ||
      bitmap.height < 1 ||
      bitmap.width > 1200 ||
      bitmap.height > 1200 ||
      bitmap.rgba.length != bitmap.width * bitmap.height * 4) {
    throw const InventoryException(
      'Ảnh tem không hợp lệ. Hãy tạo lại bản xem trước.',
    );
  }
  final rowBytes = (bitmap.width + 7) ~/ 8;
  final output = Uint8List(rowBytes * bitmap.height);
  if (!blackIsOne) {
    output.fillRange(0, output.length, 255);
  }
  for (var y = 0; y < bitmap.height; y++) {
    for (var x = 0; x < bitmap.width; x++) {
      final index = (y * bitmap.width + x) * 4;
      final alpha = bitmap.rgba[index + 3] / 255;
      final luminance =
          (bitmap.rgba[index] * 299 +
              bitmap.rgba[index + 1] * 587 +
              bitmap.rgba[index + 2] * 114) /
          1000;
      if (luminance * alpha + 255 * (1 - alpha) >= 128) {
        continue;
      }
      final target = y * rowBytes + x ~/ 8;
      final mask = 1 << (7 - x % 8);
      if (blackIsOne) {
        output[target] |= mask;
      } else {
        output[target] &= 255 ^ mask;
      }
    }
  }
  return output;
}

void _validate(LabelBitmap bitmap, LabelPrinterSettings settings, int copies) {
  settings.validate();
  validateLabelCopies(copies);
  if (settings.paper != LabelPaper.roll) {
    throw const InventoryException(
      'Máy in LAN trực tiếp cần dùng khổ tem cuộn.',
    );
  }
  if (bitmap.width != settings.widthDots ||
      bitmap.height != settings.heightDots) {
    throw const InventoryException(
      'Kích thước ảnh tem khác cấu hình máy in. Hãy tạo lại tem.',
    );
  }
}

String _mm(double value) =>
    value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

/// TSC TSPL/TSPL2 manual, BITMAP: 0 is printed, 1 is white.
/// https://fs.tscprinters.com/system/files/31-0000001-00_tspl_tspl2_programming_3_0.pdf
/// User text never appears in printer commands; it is rendered into this bitmap.
Uint8List encodeTsplLabel(
  LabelBitmap bitmap,
  LabelPrinterSettings settings, {
  int copies = 1,
}) {
  _validate(bitmap, settings, copies);
  final packed = packLabelBits(bitmap, blackIsOne: false);
  final builder = BytesBuilder(copy: false);
  builder.add(
    ascii.encode(
      'SIZE ${_mm(settings.widthMm)} mm,${_mm(settings.heightMm)} mm\r\n'
      'GAP ${_mm(settings.gapMm)} mm,0 mm\r\n'
      'DIRECTION 0,0\r\n'
      'REFERENCE 0,0\r\n'
      'OFFSET 0 mm\r\n'
      'CLS\r\n'
      'BITMAP 0,0,${(bitmap.width + 7) ~/ 8},${bitmap.height},0,',
    ),
  );
  builder.add(packed);
  builder.add(ascii.encode('\r\nPRINT 1,$copies\r\n'));
  return builder.takeBytes();
}

/// Zebra ^GFA (uncompressed ASCII hex): 1 is printed, 0 is white.
/// https://docs.zebra.com/us/en/printers/software/zpl-pg/c-zpl-zpl-commands/r-zpl-gf.html
Uint8List encodeZplLabel(
  LabelBitmap bitmap,
  LabelPrinterSettings settings, {
  int copies = 1,
}) {
  _validate(bitmap, settings, copies);
  final packed = packLabelBits(bitmap);
  final data = StringBuffer();
  for (final byte in packed) {
    data.write(byte.toRadixString(16).padLeft(2, '0').toUpperCase());
  }
  return Uint8List.fromList(
    ascii.encode(
      '^XA\n'
      '^PW${bitmap.width}\n'
      '^LL${bitmap.height}\n'
      '^MN${settings.gapMm > 0 ? 'Y' : 'N'}\n'
      '^LH0,0^LT0^LS0^PON^FWN\n'
      '^FO0,0^GFA,${packed.length},${packed.length},${(bitmap.width + 7) ~/ 8},$data^FS\n'
      '^PQ$copies,0,1,N\n'
      '^XZ\n',
    ),
  );
}
