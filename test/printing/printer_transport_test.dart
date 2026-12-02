import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlykho_nxd/domain/models.dart';
import 'package:quanlykho_nxd/printing/printer_connection.dart';
import 'package:quanlykho_nxd/printing/printer_connection_io.dart';
import 'package:quanlykho_nxd/printing/printer_connection_stub.dart';

void main() {
  test(
    'one raw TCP send preserves a 1 MiB binary job exactly once and closes',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final received = Completer<List<int>>();
      var connections = 0;
      final subscription = server.listen((client) async {
        connections++;
        final bytes = await client.fold<List<int>>(
          [],
          (all, data) => all..addAll(data),
        );
        received.complete(bytes);
        client.destroy();
      });
      addTearDown(() async {
        await subscription.cancel();
        await server.close();
      });
      // Exercise buffered writes across many TCP chunks, including every byte
      // value, rather than a small command that fits in one socket buffer.
      final bytes = Uint8List(1024 * 1024);
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] = (i * 73 + 19) & 0xff;
      }
      final start = 'NXD-PRINT-JOB-START\r\n'.codeUnits;
      final end = '\r\nNXD-PRINT-JOB-END\r\n'.codeUnits;
      bytes.setRange(0, start.length, start);
      bytes.setRange(bytes.length - end.length, bytes.length, end);
      await IoPrinterConnection().send('127.0.0.1', server.port, bytes);
      expect(await received.future.timeout(const Duration(seconds: 3)), bytes);
      expect(connections, 1);
    },
  );

  test(
    'probe opens the selected endpoint and sends no printing bytes',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final received = Completer<List<int>>();
      final subscription = server.listen((client) async {
        received.complete(
          await client.fold<List<int>>([], (all, chunk) => all..addAll(chunk)),
        );
        client.destroy();
      });
      addTearDown(() async {
        await subscription.cancel();
        await server.close();
      });
      await IoPrinterConnection().probe('127.0.0.1', server.port);
      expect(
        await received.future.timeout(const Duration(seconds: 3)),
        isEmpty,
      );
    },
  );

  test(
    'refused connection reports no possible print and never retries',
    () async {
      final unused = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = unused.port;
      await unused.close();
      var attempts = 0;
      final connection = IoPrinterConnection(
        connector: (host, port, timeout) {
          attempts++;
          return Socket.connect(host, port, timeout: timeout);
        },
      );
      await expectLater(
        connection.send('127.0.0.1', port, Uint8List.fromList([1, 2, 3])),
        throwsA(
          isA<PrinterTransportException>().having(
            (error) => error.mayHavePrinted,
            'mayHavePrinted',
            false,
          ),
        ),
      );
      expect(attempts, 1);
    },
  );

  test('invalid endpoints and empty payload cannot open a socket', () async {
    var attempts = 0;
    final connection = IoPrinterConnection(
      connector: (host, port, timeout) async {
        attempts++;
        throw StateError('Should never open a socket.');
      },
    );
    for (final host in [
      '',
      'http://192.0.2.1',
      '192.0.2.1:9100',
      '192.0.2.1\r\nPRINT 1,1',
      ' 192.0.2.1',
      '256.1.1.1',
      '1.2.3',
      '1.2.3.004',
      'printer..local',
      '-printer.local',
      'printer-.local',
      '../printer',
    ]) {
      await expectLater(
        connection.probe(host, 9100),
        throwsA(isA<InventoryException>()),
      );
    }
    for (final port in [0, -1, 65536]) {
      await expectLater(
        connection.probe('printer.local', port),
        throwsA(isA<InventoryException>()),
      );
    }
    await expectLater(
      connection.send('printer.local', 9100, Uint8List(0)),
      throwsA(isA<InventoryException>()),
    );
    expect(attempts, 0);
  });

  test('valid IPv4, single host, DNS and mDNS addresses pass validation', () {
    for (final host in [
      '127.0.0.1',
      '192.0.2.8',
      'printer',
      'label-printer.local',
      'printer.example.com',
    ]) {
      expect(() => validatePrinterEndpoint(host, 9100), returnsNormally);
    }
  });

  test('write timeout destroys socket and marks possible partial print without retry', () async {
    final socket = _ControlledSocket(blockFlush: true);
    var attempts = 0;
    final connection = IoPrinterConnection(
      writeTimeout: const Duration(milliseconds: 20),
      connector: (host, port, timeout) async {
        attempts++;
        return socket;
      },
    );
    await expectLater(
      connection.send('printer.local', 9100, Uint8List.fromList([1, 2, 3])),
      throwsA(
        isA<PrinterTransportException>().having(
          (error) => error.mayHavePrinted,
          'mayHavePrinted',
          true,
        ),
      ),
    );
    expect(attempts, 1);
    expect(socket.added, [1, 2, 3]);
    expect(socket.destroyed, true);
  });

  test(
    'read/sink reset errors are consumed and reported with uncertain delivery',
    () async {
      final socket = _ControlledSocket(resetOnFlush: true);
      final connection = IoPrinterConnection(
        connector: (_, _, _) async => socket,
      );
      await expectLater(
        connection.send('printer.local', 9100, Uint8List.fromList([0xff])),
        throwsA(
          isA<PrinterTransportException>().having(
            (error) => error.mayHavePrinted,
            'mayHavePrinted',
            true,
          ),
        ),
      );
      expect(socket.destroyed, true);
    },
  );

  test(
    'unsupported web connection reports a usable native-app instruction',
    () async {
      final connection = UnsupportedPrinterConnection();
      await expectLater(
        connection.probe('printer.local', 9100),
        throwsA(isA<InventoryException>()),
      );
      await expectLater(
        connection.send('printer.local', 9100, Uint8List.fromList([1])),
        throwsA(isA<InventoryException>()),
      );
    },
  );
}

class _ControlledSocket implements Socket {
  _ControlledSocket({this.blockFlush = false, this.resetOnFlush = false});
  final bool blockFlush, resetOnFlush;
  final _stream = StreamController<Uint8List>();
  final _done = Completer<void>();
  final added = <int>[];
  bool destroyed = false;

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _stream.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  Future<void> get done => _done.future;

  @override
  bool setOption(SocketOption option, bool enabled) => true;

  @override
  void add(List<int> data) => added.addAll(data);

  @override
  Future<void> flush() async {
    if (blockFlush) return Completer<void>().future;
    if (resetOnFlush) {
      const error = SocketException('Connection reset by printer');
      _stream.addError(error);
      _done.completeError(error);
      await Future<void>.delayed(Duration.zero);
    }
  }

  @override
  Future<void> close() async {
    if (!_done.isCompleted) _done.complete();
  }

  @override
  void destroy() {
    destroyed = true;
    if (!_done.isCompleted) _done.complete();
    unawaited(_stream.close());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
