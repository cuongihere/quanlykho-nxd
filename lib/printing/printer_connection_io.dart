import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../domain/models.dart';
import 'printer_connection.dart';

PrinterConnection createPlatformPrinterConnection() => IoPrinterConnection();

typedef PrinterSocketConnector = Future<Socket> Function(
  String host,
  int port,
  Duration timeout,
);

Future<Socket> _connect(String host, int port, Duration timeout) =>
    Socket.connect(host, port, timeout: timeout);

/// One connection and one write attempt per request. No inventory mutation,
/// network scan, background queue, reconnect, or automatic print retry.
class IoPrinterConnection implements PrinterConnection {
  IoPrinterConnection({
    this.connectTimeout = const Duration(seconds: 5),
    this.writeTimeout = const Duration(seconds: 20),
    PrinterSocketConnector? connector,
  }) : _connector = connector ?? _connect;

  final Duration connectTimeout;
  final Duration writeTimeout;
  final PrinterSocketConnector _connector;
  static const maxPayloadBytes = 32 * 1024 * 1024;

  @override
  Future<void> probe(String host, int port) => _request(host, port);

  @override
  Future<void> send(String host, int port, Uint8List bytes) async {
    if (bytes.isEmpty) {
      throw const InventoryException('Chưa có dữ liệu tem để gửi tới máy in.');
    }
    if (bytes.length > maxPayloadBytes) {
      throw const InventoryException(
        'Lượt in quá lớn. Hãy chia danh sách thành nhiều lượt nhỏ hơn.',
      );
    }
    return _request(host, port, bytes: bytes);
  }

  Future<void> _request(String host, int port, {Uint8List? bytes}) async {
    validatePrinterEndpoint(host, port);
    Socket? socket;
    StreamSubscription<Uint8List>? incoming;
    Object? socketError;
    var startedWrite = false;
    try {
      socket = await _connector(host, port, connectTimeout);
      // Consume both read-side and sink errors. Some printer firmwares reset
      // the connection instead of performing an orderly TCP shutdown.
      incoming = socket.listen(
        (_) {},
        onError: (Object error, StackTrace stack) {
          socketError ??= error;
        },
      );
      unawaited(
        socket.done.then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            socketError ??= error;
          },
        ),
      );
      if (bytes != null) {
        socket.setOption(SocketOption.tcpNoDelay, true);
        startedWrite = true;
        socket.add(bytes);
        // IOSink.close alone does not guarantee that buffered writes flush.
        // flush only confirms acceptance by the stream consumer, not printing.
        await socket.flush().timeout(writeTimeout);
      }
      await socket.close().timeout(writeTimeout);
      if (socketError != null) throw socketError!;
    } catch (_) {
      throw PrinterTransportException(
        startedWrite
            ? 'Kết nối máy in bị gián đoạn trong lúc gửi. Một số tem có thể '
                  'đã được in; kiểm tra tem thực tế trước khi chọn in lại. '
                  'Ứng dụng không tự gửi lại lượt này.'
            : 'Chưa kết nối được máy in $host:$port. Kiểm tra địa chỉ, '
                  'nguồn máy in và kết nối cùng mạng LAN/Wi-Fi.',
        mayHavePrinted: startedWrite,
      );
    } finally {
      socket?.destroy();
      try {
        await incoming?.cancel();
      } catch (_) {
        // Socket destruction already releases the connection; cleanup cannot
        // turn a handled transmission failure into an unhandled stream error.
      }
    }
  }
}
