import 'dart:typed_data';

import '../domain/models.dart';
import 'printer_connection_stub.dart'
    if (dart.library.io) 'printer_connection_io.dart'
    as platform;

/// A successful send means bytes reached the socket, not that paper was printed.
/// Raw printer protocols do not provide an idempotent job receipt, so callers
/// must never automatically retry a possibly partial transmission.
abstract class PrinterConnection {
  Future<void> probe(String host, int port);
  Future<void> send(String host, int port, Uint8List bytes);
}

PrinterConnection createPrinterConnection() =>
    platform.createPlatformPrinterConnection();

class PrinterTransportException extends InventoryException {
  const PrinterTransportException(
    super.message, {
    required this.mayHavePrinted,
  });

  final bool mayHavePrinted;
}

/// Accept a single explicit printer address; never interpret a URL, path,
/// address range, or command. IPv4 and ordinary DNS/mDNS hostnames are supported.
void validatePrinterEndpoint(String host, int port) {
  if (port < 1 || port > 65535) {
    throw const InventoryException('Cổng máy in phải từ 1 đến 65535.');
  }
  if (host.isEmpty ||
      host.length > 253 ||
      host != host.trim() ||
      !RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(host)) {
    throw const InventoryException(
      'Nhập địa chỉ IPv4 hoặc tên máy in, không kèm http:// hay số cổng.',
    );
  }
  if (RegExp(r'^[0-9.]+$').hasMatch(host)) {
    final parts = host.split('.');
    if (parts.length != 4 ||
        parts.any(
          (part) =>
              part.isEmpty ||
              part.length > 3 ||
              (part.length > 1 && part.startsWith('0')) ||
              (int.tryParse(part) ?? 256) > 255,
        )) {
      throw const InventoryException('Địa chỉ IPv4 của máy in chưa hợp lệ.');
    }
  } else {
    final labels = host.split('.');
    if (labels.any(
      (label) =>
          label.isEmpty ||
          label.length > 63 ||
          label.startsWith('-') ||
          label.endsWith('-'),
    )) {
      throw const InventoryException('Tên máy in chưa hợp lệ.');
    }
  }
}
