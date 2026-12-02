import 'label_models.dart';
import 'printer_settings_store_stub.dart'
    if (dart.library.io) 'printer_settings_store_io.dart'
    as platform;

/// Printer preferences belong to this device only. They never enter the
/// inventory snapshot, outbox, Google sync, or inventory backup.
abstract class PrinterSettingsStore {
  Future<LabelPrinterSettings> load();
  Future<void> save(LabelPrinterSettings settings);
}

PrinterSettingsStore createPrinterSettingsStore() =>
    platform.createPlatformPrinterSettingsStore();

class MemoryPrinterSettingsStore implements PrinterSettingsStore {
  MemoryPrinterSettingsStore([
    LabelPrinterSettings initial = const LabelPrinterSettings(),
  ]) : _settings = initial;

  LabelPrinterSettings _settings;

  @override
  Future<LabelPrinterSettings> load() async => _settings;

  @override
  Future<void> save(LabelPrinterSettings settings) async {
    settings.validate();
    _settings = settings;
  }
}
