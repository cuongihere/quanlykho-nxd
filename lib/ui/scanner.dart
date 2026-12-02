import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'components.dart';
import 'theme.dart';

Future<String?> scanCode(BuildContext context) =>
    showDialog<String>(context: context, builder: (_) => const _ScanDialog());

class _ScanDialog extends StatefulWidget {
  const _ScanDialog();
  @override
  State<_ScanDialog> createState() => _ScanDialogState();
}

class _ScanDialogState extends State<_ScanDialog> {
  final _text = TextEditingController();
  MobileScannerController? _camera;
  bool _done = false;
  bool _cameraEnabled =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  @override
  void initState() {
    super.initState();
    if (_cameraEnabled) {
      _camera = MobileScannerController(
        formats: [
          BarcodeFormat.qrCode,
          BarcodeFormat.code128,
          BarcodeFormat.code39,
          BarcodeFormat.ean13,
        ],
      );
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _camera?.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final value = raw.trim();
    if (value.isEmpty || _done) return;
    _done = true;
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Row(
      children: [
        const Icon(Icons.qr_code_scanner_rounded, color: AppColors.green),
        const SizedBox(width: 10),
        const Expanded(child: Text('Quét mã hàng')),
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Đóng',
        ),
      ],
    ),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_cameraEnabled && _camera != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 250,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _camera,
                        onDetect: (capture) {
                          for (final barcode in capture.barcodes) {
                            if (barcode.rawValue != null) {
                              _submit(barcode.rawValue!);
                              break;
                            }
                          }
                        },
                        errorBuilder: (context, error) => const ColoredBox(
                          color: AppColors.background,
                          child: Center(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child: Text(
                                'Chưa truy cập được camera. Cho phép camera trong cài đặt hoặc nhập mã bên dưới.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: Center(
                          child: Container(
                            width: 175,
                            height: 175,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white, width: 2),
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () {
                    _camera?.stop();
                    setState(() => _cameraEnabled = false);
                  },
                  icon: const Icon(Icons.keyboard_outlined, size: 18),
                  label: const Text('Nhập bằng bàn phím'),
                ),
              ),
            ] else
              const Padding(
                padding: EdgeInsets.only(bottom: 18),
                child: InfoNotice(
                  message: 'Quét bằng đầu đọc USB hoặc nhập mã UID in trên tem. Nhấn Enter để tra cứu.',
                ),
              ),
            TextField(
              controller: _text,
              autofocus: !_cameraEnabled,
              decoration: const InputDecoration(
                labelText: 'UID / mã trên tem',
                hintText: 'VD: HHT-000001',
                prefixIcon: Icon(Icons.qr_code_rounded),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: _submit,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () => _submit(_text.text),
        child: const Text('Tra cứu mã'),
      ),
    ],
  );
}
