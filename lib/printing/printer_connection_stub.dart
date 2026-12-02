import 'dart:typed_data';

import '../domain/models.dart';
import 'printer_connection.dart';

PrinterConnection createPlatformPrinterConnection() =>
    UnsupportedPrinterConnection();

class UnsupportedPrinterConnection implements PrinterConnection {
  static const _error = InventoryException(
    'In trực tiếp qua LAN cần ứng dụng Windows hoặc Android. '
    'Bản web chỉ hỗ trợ hộp thoại in của trình duyệt.',
  );

  @override
  Future<void> probe(String host, int port) async => throw _error;

  @override
  Future<void> send(String host, int port, Uint8List bytes) async =>
      throw _error;
}
