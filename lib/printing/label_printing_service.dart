import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../domain/models.dart';
import 'label_encoders.dart';
import 'label_models.dart';
import 'label_renderer.dart';
import 'printer_connection.dart';
import 'printer_settings_store.dart';

typedef SystemLabelPrinter = Future<bool> Function(
  Uint8List bytes,
  LabelPrinterSettings settings,
);

class LabelPrintResult {
  const LabelPrintResult({
    required this.cancelled,
    required this.labelCount,
    required this.viaSystem,
  });

  final bool cancelled, viaSystem;
  final int labelCount;

  String get message => cancelled
      ? 'Đã hủy hộp thoại in.'
      : viaSystem
      ? 'Đã gửi $labelCount tem qua hộp thoại in. Kiểm tra tem thực tế.'
      : 'Đã gửi $labelCount tem tới máy in. Kiểm tra tem thực tế.';
}

/// Printing never writes warehouse entities, inventory events or the outbox.
/// A socket flush only confirms handoff to the OS, not physical paper output.
class LabelPrintingService {
  LabelPrintingService({
    LabelRenderer? renderer,
    PrinterSettingsStore? settingsStore,
    PrinterConnection? connection,
    SystemLabelPrinter? systemPrintPdf,
  }) : _renderer = renderer ?? LabelRenderer(),
       _settingsStore = settingsStore ?? createPrinterSettingsStore(),
       _connection = connection ?? createPrinterConnection(),
       _systemPrintPdf = systemPrintPdf ?? _printWithSystem;

  final LabelRenderer _renderer;
  final PrinterSettingsStore _settingsStore;
  final PrinterConnection _connection;
  final SystemLabelPrinter _systemPrintPdf;
  bool _busy = false;

  static const maxPayloadBytes = 32 * 1024 * 1024;

  Future<LabelPrinterSettings> loadSettings() => _settingsStore.load();

  Future<void> saveSettings(LabelPrinterSettings settings) async {
    settings.validate(requireConnection: settings.isLan);
    await _settingsStore.save(settings);
  }

  Future<LabelBitmap> preview(LabelItem item, LabelPrinterSettings settings) =>
      _renderer.render(item, settings);

  Future<void> testConnection(LabelPrinterSettings settings) async {
    settings.validate(requireConnection: true);
    if (!settings.isLan) {
      throw const InventoryException(
        'Chọn in LAN trực tiếp để kiểm tra IP máy in.',
      );
    }
    _beginJob();
    try {
      await _connection.probe(settings.host, settings.port);
    } finally {
      _busy = false;
    }
  }

  Future<LabelPrintResult> printLabels(
    List<LabelItem> items,
    LabelPrinterSettings settings, {
    int copies = 1,
  }) async {
    // Freeze the selection before an await. Reprinting keeps each original UID.
    final labels = List<LabelItem>.unmodifiable(items);
    validateLabelJob(labels, copies);
    settings.validate(requireConnection: settings.isLan);
    _beginJob();
    try {
      if (!settings.isLan) {
        final pdf = await _renderer.buildPdf(labels, settings, copies: copies);
        final accepted = await _systemPrintPdf(pdf, settings);
        return LabelPrintResult(
          cancelled: !accepted,
          labelCount: accepted ? labels.length * copies : 0,
          viaSystem: true,
        );
      }

      // Validate/render the entire job before opening the connection. A bad
      // label cannot cause the first part of the selection to print silently.
      final payload = BytesBuilder(copy: false);
      for (final item in labels) {
        final bitmap = await _renderer.render(item, settings);
        final command = settings.method == LabelPrintMethod.tspl
            ? encodeTsplLabel(bitmap, settings, copies: copies)
            : encodeZplLabel(bitmap, settings, copies: copies);
        if (payload.length + command.length > maxPayloadBytes) {
          throw const InventoryException(
            'Lệnh in quá lớn. Hãy chia nhỏ danh sách tem rồi in lại.',
          );
        }
        payload.add(command);
      }
      // Exactly one explicit attempt. Retrying after an uncertain write could
      // print the same physical labels twice, even though inventory is intact.
      await _connection.send(settings.host, settings.port, payload.takeBytes());
      return LabelPrintResult(
        cancelled: false,
        labelCount: labels.length * copies,
        viaSystem: false,
      );
    } finally {
      _busy = false;
    }
  }

  void _beginJob() {
    if (_busy) {
      throw const InventoryException(
        'Đang xử lý một lệnh in hoặc kiểm tra kết nối. Vui lòng chờ.',
      );
    }
    _busy = true;
  }

  static Future<bool> _printWithSystem(
    Uint8List bytes,
    LabelPrinterSettings settings,
  ) => Printing.layoutPdf(
    name: 'Tem-QR-Kho-Hoa.pdf',
    format: settings.paper == LabelPaper.a4
        ? PdfPageFormat.a4
        : PdfPageFormat(
            settings.widthMm * PdfPageFormat.mm,
            settings.heightMm * PdfPageFormat.mm,
            marginAll: 0,
          ),
    dynamicLayout: false,
    usePrinterSettings: false,
    forceCustomPrintPaper: settings.paper == LabelPaper.roll,
    onLayout: (_) async => bytes,
  );
}
