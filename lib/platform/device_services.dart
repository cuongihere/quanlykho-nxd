import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../application/inventory_controller.dart';
import '../domain/models.dart';

/// Compress off the UI isolate; the server's image size limit is 1.5 MiB.
Uint8List _compressPhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const InventoryException(
      'Không đọc được ảnh. Hãy chọn ảnh JPG hoặc PNG.',
    );
  }
  var photo = img.bakeOrientation(decoded);
  if (photo.width > 1400 || photo.height > 1400) {
    photo = img.copyResize(
      photo,
      width: photo.width >= photo.height ? 1400 : null,
      height: photo.height > photo.width ? 1400 : null,
    );
  }
  var result = img.encodeJpg(photo, quality: 82);
  if (result.length > 1500000) {
    photo = img.copyResize(
      photo,
      width: photo.width >= photo.height ? 900 : null,
      height: photo.height > photo.width ? 900 : null,
    );
    result = img.encodeJpg(photo, quality: 70);
  }
  if (result.length > 1500000) {
    throw const InventoryException('Ảnh quá lớn. Hãy chọn ảnh nhỏ hơn.');
  }
  return Uint8List.fromList(result);
}

Future<Uint8List?> pickProductPhoto(BuildContext context) async {
  XFile? selected;
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Chụp ảnh sản phẩm'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Chọn ảnh có sẵn'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return null;
    selected = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1800,
      maxHeight: 1800,
      imageQuality: 90,
    );
  } else {
    selected = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Ảnh sản phẩm',
          extensions: ['jpg', 'jpeg', 'png', 'webp'],
          mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
        ),
      ],
    );
  }
  if (selected == null) return null;
  if (await selected.length() > 25 * 1024 * 1024) {
    throw const InventoryException('Chọn ảnh nhỏ hơn 25 MB.');
  }
  return compute(_compressPhoto, await selected.readAsBytes());
}

Future<void> printUnitLabels(
  BuildContext context,
  List<StockUnit> units,
  List<Product> products,
) async {
  if (units.isEmpty) {
    throw const InventoryException('Chọn ít nhất một đơn vị để in tem.');
  }
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
  );
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: bold),
  );
  final productMap = {for (final product in products) product.id: product};
  const mm = PdfPageFormat.mm;
  for (var pageStart = 0; pageStart < units.length; pageStart += 24) {
    final pageUnits = units.skip(pageStart).take(24).toList();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(12 * mm),
        build: (context) => pw.Column(
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'KHO HOA GIA ĐÌNH · TEM TỪNG ĐƠN VỊ',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  '${pageStart + 1}–${pageStart + pageUnits.length}',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ],
            ),
            pw.SizedBox(height: 5 * mm),
            for (var row = 0; row < (pageUnits.length / 3).ceil(); row++) ...[
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (var column = 0; column < 3; column++) ...[
                    if (column > 0) pw.SizedBox(width: 3 * mm),
                    if (row * 3 + column < pageUnits.length)
                      _label(pageUnits[row * 3 + column], productMap, mm)
                    else
                      pw.SizedBox(width: 60 * mm),
                  ],
                ],
              ),
              pw.SizedBox(height: 2 * mm),
            ],
          ],
        ),
      ),
    );
  }
  final bytes = await doc.save();
  await Printing.layoutPdf(
    name: 'Tem-QR-Kho-Hoa.pdf',
    format: PdfPageFormat.a4,
    dynamicLayout: false,
    onLayout: (_) async => bytes,
  );
}

pw.Widget _label(StockUnit unit, Map<String, Product> products, double mm) {
  final product = products[unit.productId];
  return pw.Container(
    width: 60 * mm,
    height: 30 * mm,
    padding: pw.EdgeInsets.all(2 * mm),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey400, width: 0.4),
    ),
    child: pw.Row(
      children: [
        pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: unit.id,
          width: 21 * mm,
          height: 21 * mm,
          drawText: false,
        ),
        pw.SizedBox(width: 2 * mm),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text(
                product?.name ?? unit.productId,
                maxLines: 2,
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                'SKU: ${product?.sku ?? ''}',
                style: const pw.TextStyle(fontSize: 7),
              ),
              pw.Text(unit.code, style: const pw.TextStyle(fontSize: 7)),
            ],
          ),
        ),
      ],
    ),
  );
}

String _cell(Object? value) {
  var text = value?.toString() ?? '';
  // Text beginning with spreadsheet formula prefixes stays literal in Excel.
  if (value is String && RegExp(r'^[=+@\-\t\r]').hasMatch(text)) {
    text = "'$text";
  }
  return '"${text.replaceAll('"', '""')}"';
}

Future<void> exportInventory(
  BuildContext context,
  InventoryController controller,
) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Xuất dữ liệu kho'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, 'stock'),
          child: const ListTile(
            leading: Icon(Icons.table_chart_outlined),
            title: Text('Tồn kho theo sản phẩm (CSV)'),
            subtitle: Text('Mở được bằng Excel'),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, 'units'),
          child: const ListTile(
            leading: Icon(Icons.qr_code_2),
            title: Text('Danh sách từng UID (CSV)'),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, 'backup'),
          child: const ListTile(
            leading: Icon(Icons.backup_outlined),
            title: Text('Sao lưu đầy đủ thiết bị (JSON)'),
            subtitle: Text(
              'Gồm phiếu chưa đồng bộ và ảnh, không chứa khóa thiết bị',
            ),
          ),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  final stamp = DateFormat('yyyyMMdd-HHmmss').format(DateTime.now());
  if (choice == 'backup') {
    await _saveOrShare(
      context,
      Uint8List.fromList(utf8.encode(controller.exportBackup())),
      'KhoHoa-SaoLuu-$stamp.json',
      'application/json',
      'json',
    );
    return;
  }
  final rows = <List<Object?>>[];
  if (choice == 'stock') {
    rows.add([
      'SKU',
      'Tên sản phẩm',
      'Nhóm',
      'Đơn vị',
      'Tồn xác nhận',
      'Biến động chờ',
      'Tồn dự kiến',
      'Đang cắm',
      'Giá bán (VND)',
    ]);
    for (final p in controller.products) {
      final s = controller.stockFor(p.id);
      rows.add([
        p.sku,
        p.name,
        p.category,
        p.unit,
        s.confirmed,
        s.pending,
        s.projected,
        s.reserved,
        p.salePrice,
      ]);
    }
  } else {
    final products = {for (final p in controller.products) p.id: p};
    rows.add([
      'UID',
      'Mã trên tem',
      'SKU',
      'Sản phẩm',
      'Trạng thái',
      'Vị trí',
      'Lô nhập',
      'Ngày nhập',
      'Giá vốn (VND)',
      'Phiếu cắm',
    ]);
    for (final u in controller.units) {
      rows.add([
        u.id,
        u.code,
        products[u.productId]?.sku,
        products[u.productId]?.name,
        u.statusLabel,
        u.location,
        u.batchId,
        u.receivedAt.toLocal().toIso8601String(),
        u.cost,
        u.assemblyId,
      ]);
    }
  }
  final data =
      '\ufeff${rows.map((row) => row.map(_cell).join(',')).join('\r\n')}\r\n';
  final name = 'KhoHoa-${choice == 'stock' ? 'TonKho' : 'UID'}-$stamp.csv';
  final bytes = Uint8List.fromList(utf8.encode(data));
  await _saveOrShare(context, bytes, name, 'text/csv', 'csv');
}

Future<void> _saveOrShare(
  BuildContext context,
  Uint8List bytes,
  String name,
  String mimeType,
  String extension,
) async {
  if (!kIsWeb &&
      const [
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      ].contains(defaultTargetPlatform)) {
    final target = await getSaveLocation(
      suggestedName: name,
      acceptedTypeGroups: [
        XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
      ],
    );
    if (target != null) {
      await XFile.fromData(
        bytes,
        name: name,
        mimeType: mimeType,
      ).saveTo(target.path);
    }
  } else {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: name, mimeType: mimeType)],
        fileNameOverrides: [name],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }
}

Future<void> restoreInventory(
  BuildContext context,
  InventoryController controller,
) async {
  final file = await openFile(
    acceptedTypeGroups: [
      const XTypeGroup(
        label: 'Bản sao lưu Kho Hoa',
        extensions: ['json'],
        mimeTypes: ['application/json'],
      ),
    ],
  );
  if (file == null || !context.mounted) return;
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Khôi phục dữ liệu thiết bị'),
      content: const Text(
        'Chỉ thực hiện trên kho cục bộ trống. Nếu thay điện thoại hoặc máy tính, hãy ngừng dùng thiết bị cũ. Sau khi khôi phục, nhập lại khóa thiết bị để đồng bộ.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Khôi phục'),
        ),
      ],
    ),
  );
  if (accepted != true) return;
  await controller.restoreBackup(await file.readAsString());
}
