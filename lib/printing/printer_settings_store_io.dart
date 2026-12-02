import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/models.dart';
import 'label_models.dart';
import 'printer_settings_store.dart';

PrinterSettingsStore createPlatformPrinterSettingsStore() =>
    FilePrinterSettingsStore();

/// Independent, device-local settings with flushed staging and previous-copy
/// recovery. No existing inventory files or secure-storage keys are opened.
class FilePrinterSettingsStore implements PrinterSettingsStore {
  FilePrinterSettingsStore({String? path}) : _providedPath = path;

  final String? _providedPath;
  Future<String>? _resolvedPath;
  static final _pending = <String, Future<void>>{};
  static const _maxFileBytes = 64 * 1024;

  Future<String> _path() => _resolvedPath ??= () async {
    final directory = _providedPath == null
        ? (await getApplicationSupportDirectory()).path
        : null;
    return p.normalize(
      p.absolute(
        _providedPath ?? p.join(directory!, 'nxd_printer_settings.json'),
      ),
    );
  }();

  Future<T> _serialized<T>(Future<T> Function(File file) action) async {
    final path = await _path();
    final key = Platform.isWindows ? path.toLowerCase() : path;
    final predecessor = _pending[key];
    final gate = Completer<void>();
    final future = gate.future;
    _pending[key] = future;
    try {
      await predecessor;
      return await action(File(path));
    } finally {
      gate.complete();
      if (identical(_pending[key], future)) _pending.remove(key);
    }
  }

  Future<LabelPrinterSettings> _decode(File file) async {
    if (await file.length() > _maxFileBytes) {
      throw const FormatException('Printer settings are too large.');
    }
    final json = jsonDecode(await file.readAsString());
    if (json is! Map<String, dynamic> ||
        json['schemaVersion'] != 1 ||
        json['settings'] is! Map<String, dynamic>) {
      throw const FormatException('Unsupported printer settings schema.');
    }
    final settings = LabelPrinterSettings.fromJson(
      json['settings'] as Map<String, dynamic>,
    );
    settings.validate();
    return settings;
  }

  @override
  Future<LabelPrinterSettings> load() => _serialized((file) async {
    try {
      if (!await file.exists()) {
        final backup = File('${file.path}.previous');
        // If replacement was interrupted after removal of the destination,
        // the last complete settings copy remains usable on the next start.
        if (await backup.exists()) return await _decode(backup);
        return const LabelPrinterSettings();
      }
      return await _decode(file);
    } on FileSystemException {
      throw const InventoryException(
        'Không đọc được cấu hình máy in trên thiết bị. '
        'Kiểm tra quyền truy cập thư mục dữ liệu ứng dụng.',
      );
    } catch (_) {
      throw const InventoryException(
        'Cấu hình máy in trên thiết bị bị hỏng hoặc khác phiên bản. '
        'Hãy nhập lại và lưu cấu hình máy in. Dữ liệu kho vẫn được giữ nguyên.',
      );
    }
  });

  @override
  Future<void> save(LabelPrinterSettings settings) => _serialized((file) async {
    settings.validate();
    final suffix =
        '$pid-${DateTime.now().microsecondsSinceEpoch}-'
        '${Random.secure().nextInt(1 << 30)}';
    final staging = File('${file.path}.$suffix.tmp');
    final backupStaging = File('${file.path}.$suffix.previous.tmp');
    final backup = File('${file.path}.previous');
    var backedUp = false;
    try {
      await file.parent.create(recursive: true);
      await staging.writeAsString(
        jsonEncode({'schemaVersion': 1, 'settings': settings.toJson()}),
        flush: true,
      );
      // Decode our staged file before replacing a previously usable profile.
      await _decode(staging);
      if (await file.exists()) {
        await backupStaging.writeAsBytes(await file.readAsBytes(), flush: true);
        await backupStaging.rename(backup.path);
        backedUp = true;
      }
      try {
        // The source lives in the same directory/filesystem as the target.
        // File.rename replaces a file on both Windows and Android.
        await staging.rename(file.path);
      } catch (_) {
        if (backedUp && !await file.exists()) {
          await file.writeAsBytes(await backup.readAsBytes(), flush: true);
        }
        rethrow;
      }
    } catch (_) {
      throw const InventoryException(
        'Chưa lưu được cấu hình máy in. Kiểm tra dung lượng và quyền ghi '
        'thư mục dữ liệu ứng dụng; cấu hình trước vẫn được giữ lại.',
      );
    } finally {
      for (final temporary in [staging, backupStaging]) {
        try {
          if (await temporary.exists()) await temporary.delete();
        } on FileSystemException {
          // A temporary cleanup failure cannot invalidate a saved profile.
        }
      }
    }
  });
}
