import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';

class UiServices {
  const UiServices({
    this.pickImage,
    this.printUnits,
    this.configurePrinter,
    this.exportData,
    this.restoreData,
  });
  final Future<Uint8List?> Function(BuildContext context)? pickImage;
  final Future<void> Function(BuildContext context, List<StockUnit> units)?
  printUnits;
  final Future<void> Function(BuildContext context)? configurePrinter;
  final Future<void> Function(BuildContext context)? exportData;
  final Future<void> Function(BuildContext context)? restoreData;
}
