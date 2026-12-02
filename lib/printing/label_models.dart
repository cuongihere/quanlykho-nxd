import 'dart:typed_data';

import '../domain/models.dart';

enum LabelPrintMethod { system, tspl, zpl }

enum LabelPaper { roll, a4 }

/// Printer preferences are local to one device, never warehouse transactions.
class LabelPrinterSettings {
  const LabelPrinterSettings({
    this.method = LabelPrintMethod.system,
    this.paper = LabelPaper.roll,
    this.widthMm = 50,
    this.heightMm = 30,
    this.gapMm = 2,
    this.dpi = 203,
    this.host = '',
    this.port = 9100,
  });

  final LabelPrintMethod method;
  final LabelPaper paper;
  final double widthMm, heightMm, gapMm;
  final int dpi, port;
  final String host;

  bool get isLan => method != LabelPrintMethod.system;
  int get widthDots => (widthMm * dpi / 25.4).round();
  int get heightDots => (heightMm * dpi / 25.4).round();

  void validate({bool requireConnection = false}) {
    if (!widthMm.isFinite || widthMm < 30 || widthMm > 100) {
      throw const InventoryException('Chiều rộng tem phải từ 30 đến 100 mm.');
    }
    if (!heightMm.isFinite || heightMm < 20 || heightMm > 100) {
      throw const InventoryException('Chiều cao tem phải từ 20 đến 100 mm.');
    }
    if (!gapMm.isFinite || gapMm < 0 || gapMm > 10) {
      throw const InventoryException(
        'Khoảng cách giữa hai tem phải từ 0 đến 10 mm.',
      );
    }
    if (dpi != 203 && dpi != 300) {
      throw const InventoryException(
        'Chọn đúng độ phân giải máy in: 203 hoặc 300 DPI.',
      );
    }
    if (!isLan) {
      return;
    }
    if (paper != LabelPaper.roll) {
      throw const InventoryException('In LAN trực tiếp sử dụng tem cuộn.');
    }
    if (port < 1 || port > 65535) {
      throw const InventoryException('Cổng máy in phải từ 1 đến 65535.');
    }
    if (host.isEmpty && !requireConnection) {
      return;
    }
    if (!_validHost(host)) {
      throw const InventoryException(
        'Nhập IP hoặc tên máy in, ví dụ 192.168.1.50. Không nhập http:// hoặc số cổng trong ô IP.',
      );
    }
  }

  static bool _validHost(String value) {
    if (value.isEmpty || value.length > 253 || value.trim() != value) {
      return false;
    }
    if (RegExp(r'^[0-9.]+$').hasMatch(value)) {
      final parts = value.split('.');
      return parts.length == 4 &&
          parts.every((part) {
            final number = int.tryParse(part);
            return part.isNotEmpty &&
                part.length <= 3 &&
                (part.length == 1 || !part.startsWith('0')) &&
                number != null &&
                number >= 0 &&
                number <= 255;
          });
    }
    return value
        .split('.')
        .every(
          (part) =>
              part.length <= 63 &&
              RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$')
                  .hasMatch(part),
        );
  }

  LabelPrinterSettings copyWith({
    LabelPrintMethod? method,
    LabelPaper? paper,
    double? widthMm,
    double? heightMm,
    double? gapMm,
    int? dpi,
    String? host,
    int? port,
  }) => LabelPrinterSettings(
    method: method ?? this.method,
    paper: paper ?? this.paper,
    widthMm: widthMm ?? this.widthMm,
    heightMm: heightMm ?? this.heightMm,
    gapMm: gapMm ?? this.gapMm,
    dpi: dpi ?? this.dpi,
    host: host ?? this.host,
    port: port ?? this.port,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'method': method.name,
    'paper': paper.name,
    'widthMm': widthMm,
    'heightMm': heightMm,
    'gapMm': gapMm,
    'dpi': dpi,
    'host': host,
    'port': port,
  };

  factory LabelPrinterSettings.fromJson(Map<String, dynamic> json) {
    try {
      if (json['schemaVersion'] != 1) {
        throw const FormatException();
      }
      final settings = LabelPrinterSettings(
        method: LabelPrintMethod.values.byName(json['method'] as String),
        paper: LabelPaper.values.byName(json['paper'] as String),
        widthMm: (json['widthMm'] as num).toDouble(),
        heightMm: (json['heightMm'] as num).toDouble(),
        gapMm: (json['gapMm'] as num).toDouble(),
        dpi: json['dpi'] as int,
        host: json['host'] as String,
        port: json['port'] as int,
      );
      settings.validate();
      return settings;
    } catch (_) {
      throw const InventoryException(
        'Cấu hình máy in đã lưu không hợp lệ. Hãy thiết lập lại máy in.',
      );
    }
  }
}

class LabelItem {
  const LabelItem({
    required this.uid,
    required this.code,
    required this.name,
    required this.sku,
  });
  final String uid, code, name, sku;

  void validate() {
    if (uid.isEmpty ||
        uid.trim() != uid ||
        uid.length > 200 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(uid)) {
      throw const InventoryException(
        'UID trên tem không hợp lệ. Kiểm tra lại đơn vị hàng.',
      );
    }
    if (code.trim().isEmpty ||
        code.length > 200 ||
        sku.trim().isEmpty ||
        sku.length > 80) {
      throw const InventoryException(
        'Mã tem hoặc SKU không hợp lệ. Kiểm tra lại đơn vị hàng.',
      );
    }
  }
}

/// Location of the complete QR, including a four-module white quiet zone.
class LabelQrGeometry {
  const LabelQrGeometry({
    required this.left,
    required this.top,
    required this.moduleCount,
    required this.modulePixels,
  });
  final int left, top, moduleCount, modulePixels;
  static const quietModules = 4;
  int get size => (moduleCount + 2 * quietModules) * modulePixels;
}

/// Monochrome, opaque RGBA and PNG of the same physical label.
class LabelBitmap {
  const LabelBitmap({
    required this.width,
    required this.height,
    required this.rgba,
    required this.png,
    this.qr,
  });
  final int width, height;
  final Uint8List rgba, png;
  final LabelQrGeometry? qr;
}

void validateLabelCopies(int copies) {
  if (copies < 1 || copies > 20) {
    throw const InventoryException('Số bản của mỗi tem phải từ 1 đến 20.');
  }
}

void validateLabelJob(List<LabelItem> items, int copies) {
  validateLabelCopies(copies);
  if (items.isEmpty) {
    throw const InventoryException('Chọn ít nhất một đơn vị để in tem.');
  }
  if (items.length * copies > 500) {
    throw const InventoryException(
      'Mỗi lần in tối đa 500 tem. Hãy chia nhỏ danh sách.',
    );
  }
  final seen = <String>{};
  for (final item in items) {
    item.validate();
    if (!seen.add(item.uid)) {
      throw const InventoryException(
        'Danh sách có UID trùng. Chọn mỗi đơn vị một lần; dùng số bản nếu cần in lại.',
      );
    }
  }
}
