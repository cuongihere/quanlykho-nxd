import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr/qr.dart';

import '../domain/models.dart';
import 'label_models.dart';

/// A single monochrome raster is used for preview, PDF and printer languages.
/// The QR contains the original immutable UID, never a SKU or shortened code.
class LabelRenderer {
  static Future<void>? _fonts;
  static const _fontFamily = 'NXDLabel';

  Future<void> _loadFonts() => _fonts ??= _loadFontsOnce();

  static Future<void> _loadFontsOnce() async {
    try {
      final loader = FontLoader(_fontFamily)
        ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
      await loader.load();
    } catch (_) {
      _fonts = null;
      rethrow;
    }
  }

  Future<LabelBitmap> render(
    LabelItem item,
    LabelPrinterSettings settings,
  ) async {
    settings.validate();
    item.validate();
    await _loadFonts();
    final width = settings.widthDots;
    final height = settings.heightDots;
    final scale = settings.dpi / 25.4;
    final margin = (1.5 * scale).round();
    final contentWidth = width - 2 * margin;
    final contentHeight = height - 2 * margin;
    final spacing = math.max(3, (0.8 * scale).round());
    final qrCode = QrCode.fromData(
      data: item.uid,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);
    final qrModules = qrImage.moduleCount + 2 * LabelQrGeometry.quietModules;

    // The title spans the label, leaving a square QR and full code below it.
    final title = _text(
      item.name.trim().isEmpty ? item.sku : item.name,
      fontSize:
          math.min(8.5, settings.heightMm < 25 ? 6.5 : 8.5) * settings.dpi / 72,
      width: contentWidth.toDouble(),
      bold: true,
      maxLines: 2,
      ellipsis: '…',
    );
    final titleHeight = title.height.ceil();
    final bodyTop = margin + titleHeight + spacing;
    final bodyHeight = contentHeight - titleHeight - spacing;
    final desiredQr = math.min(bodyHeight, (contentWidth * 0.53).floor());
    final modulePixels = desiredQr ~/ qrModules;
    if (modulePixels < 2) {
      title.dispose();
      throw const InventoryException(
        'Tem quá nhỏ để in rõ toàn bộ QR. Hãy tăng chiều rộng hoặc chiều cao tem.',
      );
    }
    final qrSize = qrModules * modulePixels;
    final qrLeft = margin;
    final qrTop = bodyTop + (bodyHeight - qrSize) ~/ 2;
    final textLeft = margin + qrSize + spacing;
    final textWidth = width - margin - textLeft;
    late (TextPainter, TextPainter) paragraphs;
    try {
      paragraphs = _fitIdentity(
        item,
        textWidth.toDouble(),
        bodyHeight.toDouble(),
        settings.dpi,
      );
    } catch (_) {
      title.dispose();
      rethrow;
    }

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
    title.paint(canvas, ui.Offset(margin.toDouble(), margin.toDouble()));
    final black = ui.Paint()
      ..color = const ui.Color(0xff000000)
      ..isAntiAlias = false;
    final quiet = LabelQrGeometry.quietModules * modulePixels;
    for (var row = 0; row < qrImage.moduleCount; row++) {
      for (var column = 0; column < qrImage.moduleCount; column++) {
        if (!qrImage.isDark(row, column)) {
          continue;
        }
        canvas.drawRect(
          ui.Rect.fromLTWH(
            (qrLeft + quiet + column * modulePixels).toDouble(),
            (qrTop + quiet + row * modulePixels).toDouble(),
            modulePixels.toDouble(),
            modulePixels.toDouble(),
          ),
          black,
        );
      }
    }
    var textTop =
        bodyTop +
        (bodyHeight - paragraphs.$1.height - paragraphs.$2.height - spacing) /
            2;
    paragraphs.$1.paint(canvas, ui.Offset(textLeft.toDouble(), textTop));
    textTop += paragraphs.$1.height + spacing;
    paragraphs.$2.paint(canvas, ui.Offset(textLeft.toDouble(), textTop));
    title.dispose();
    paragraphs.$1.dispose();
    paragraphs.$2.dispose();
    final picture = recorder.endRecording();
    final rendered = await picture.toImage(width, height);
    picture.dispose();
    final pixels = await rendered.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    rendered.dispose();
    if (pixels == null) {
      throw const InventoryException('Chưa tạo được ảnh tem. Hãy thử lại.');
    }
    final rgba = Uint8List.fromList(
      pixels.buffer.asUint8List(pixels.offsetInBytes, pixels.lengthInBytes),
    );
    // Threshold text antialiasing once; preview and each printer get these pixels.
    for (var i = 0; i < rgba.length; i += 4) {
      final value =
          rgba[i] * 299 + rgba[i + 1] * 587 + rgba[i + 2] * 114 < 128000
          ? 0
          : 255;
      rgba[i] = value;
      rgba[i + 1] = value;
      rgba[i + 2] = value;
      rgba[i + 3] = 255;
    }
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return LabelBitmap(
      width: width,
      height: height,
      rgba: rgba,
      png: Uint8List.fromList(img.encodePng(image)),
      qr: LabelQrGeometry(
        left: qrLeft,
        top: qrTop,
        moduleCount: qrImage.moduleCount,
        modulePixels: modulePixels,
      ),
    );
  }

  TextPainter _text(
    String value, {
    required double fontSize,
    required double width,
    bool bold = false,
    int? maxLines,
    String? ellipsis,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: _fontFamily,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          height: 1.15,
          color: const ui.Color(0xff000000),
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: ellipsis,
    )..layout(maxWidth: width);
    return painter;
  }

  (TextPainter, TextPainter) _fitIdentity(
    LabelItem item,
    double width,
    double height,
    int dpi,
  ) {
    // Zero-width opportunities wrap identifiers without dropping any character.
    String wrap(String text) =>
        text.runes.map(String.fromCharCode).join('\u200b');
    final spacing = math.max(3, (0.8 * dpi / 25.4).round());
    for (var pt = 7.0; pt >= 4.5; pt -= 0.25) {
      final sku = _text(
        'SKU: ${wrap(item.sku)}',
        fontSize: pt * dpi / 72,
        width: width,
        bold: true,
      );
      final code = _text(
        wrap(item.code),
        fontSize: pt * dpi / 72,
        width: width,
      );
      if (sku.height + code.height + spacing <= height &&
          sku.width <= width &&
          code.width <= width) {
        return (sku, code);
      }
      sku.dispose();
      code.dispose();
    }
    throw const InventoryException(
      'Mã tem quá dài cho khổ tem này. Chọn khổ lớn hơn để giữ nguyên mã đầy đủ.',
    );
  }

  Future<Uint8List> buildPdf(
    List<LabelItem> items,
    LabelPrinterSettings settings, {
    int copies = 1,
  }) async {
    settings.validate();
    validateLabelJob(items, copies);
    final document = pw.Document(
      title: 'Tem QR Kho Hoa',
      creator: 'Kho Hoa Gia Đình',
    );
    final labelWidth = settings.widthMm * PdfPageFormat.mm;
    final labelHeight = settings.heightMm * PdfPageFormat.mm;
    final labels = <pw.ImageProvider>[];
    for (final item in items) {
      final bitmap = await render(item, settings);
      final image = pw.MemoryImage(bitmap.png);
      for (var copy = 0; copy < copies; copy++) {
        labels.add(image);
      }
    }
    if (settings.paper == LabelPaper.roll) {
      for (final image in labels) {
        document.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(labelWidth, labelHeight, marginAll: 0),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(
              image,
              width: labelWidth,
              height: labelHeight,
              fit: pw.BoxFit.fill,
            ),
          ),
        );
      }
    } else {
      const margin = 10 * PdfPageFormat.mm;
      const gutter = 2 * PdfPageFormat.mm;
      final columns =
          ((PdfPageFormat.a4.width - 2 * margin + gutter) /
                  (labelWidth + gutter))
              .floor();
      final rows =
          ((PdfPageFormat.a4.height - 2 * margin + gutter) /
                  (labelHeight + gutter))
              .floor();
      if (columns < 1 || rows < 1) {
        throw const InventoryException('Khổ tem không vừa trang A4.');
      }
      final perPage = columns * rows;
      for (var start = 0; start < labels.length; start += perPage) {
        final pageImages = labels.skip(start).take(perPage).toList();
        document.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(margin),
            build: (_) => pw.Stack(
              children: [
                for (var i = 0; i < pageImages.length; i++)
                  pw.Positioned(
                    left: (i % columns) * (labelWidth + gutter),
                    top: (i ~/ columns) * (labelHeight + gutter),
                    child: pw.Image(
                      pageImages[i],
                      width: labelWidth,
                      height: labelHeight,
                      fit: pw.BoxFit.fill,
                    ),
                  ),
              ],
            ),
          ),
        );
      }
    }
    return document.save();
  }
}
