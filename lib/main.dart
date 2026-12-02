import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'application/inventory_controller.dart';
import 'data/inventory_store.dart';
import 'data/platform_store.dart';
import 'platform/device_services.dart';
import 'printing/label_printing_service.dart';
import 'ui/app.dart';
import 'ui/label_print_dialog.dart';
import 'ui/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const InventoryBootstrap());
}

class InventoryBootstrap extends StatefulWidget {
  const InventoryBootstrap({super.key});
  @override
  State<InventoryBootstrap> createState() => _InventoryBootstrapState();
}

class _InventoryBootstrapState extends State<InventoryBootstrap>
    with WidgetsBindingObserver {
  InventoryController? _controller;
  String? _error;
  bool _starting = false;
  final _labelPrinting = LabelPrintingService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  Future<void> _open({bool demo = false}) async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    InventoryController? controller;
    try {
      final useDemo = demo || kIsWeb || const bool.fromEnvironment('DEMO_MODE');
      final store = useDemo
          ? MemoryInventoryStore()
          : await openInventoryStore();
      controller = InventoryController(
        store: store,
        tokenVault: useDemo ? MemoryTokenVault() : createTokenVault(),
        demo: useDemo,
      );
      await controller.initialize();
      if (!mounted) {
        controller.dispose();
        return;
      }
      _controller?.dispose();
      setState(() {
        _controller = controller;
        _starting = false;
      });
      unawaited(_sync());
    } catch (e) {
      controller?.dispose();
      if (mounted) {
        setState(() {
          _error = e.toString();
          _starting = false;
        });
      }
    }
  }

  Future<void> _sync() async {
    final c = _controller;
    if (c == null || c.isDemo || !c.settings.isConfigured) return;
    try {
      await c.syncNow();
    } catch (_) {
      // The controller retains outbox and exposes actionable sync errors.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _controller?.setForeground(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (c != null) {
      return KhoHoaApp(
        controller: c,
        services: UiServices(
          pickImage: pickProductPhoto,
          printUnits: (context, units) => showLabelPrintDialog(
            context,
            units,
            c.allProducts,
            service: _labelPrinting,
          ),
          configurePrinter: (context) =>
              showPrinterSettingsDialog(context, service: _labelPrinting),
          exportData: (context) => exportInventory(context, c),
          restoreData: (context) => restoreInventory(context, c),
        ),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Kho Hoa Gia Đình',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xff32783d),
        fontFamily: 'NotoSans',
      ),
      home: Scaffold(
        backgroundColor: const Color(0xfff5f7f5),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.local_florist_outlined,
                    size: 56,
                    color: Color(0xff32783d),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Kho Hoa Gia Đình',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 24),
                  if (_error == null) ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    const Text('Đang mở dữ liệu kho trên thiết bị…'),
                  ] else ...[
                    const Text(
                      'Chưa mở được dữ liệu. Dữ liệu hiện có được giữ nguyên.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    SelectableText(
                      _error!,
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _starting ? null : () => _open(),
                      child: const Text('Thử lại'),
                    ),
                    TextButton(
                      onPressed: _starting ? null : () => _open(demo: true),
                      child: const Text('Mở dữ liệu mẫu để xem giao diện'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
