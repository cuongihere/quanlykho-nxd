import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../printing/label_models.dart';
import '../printing/label_printing_service.dart';
import 'components.dart';
import 'theme.dart';

/// Printing uses the existing UID; opening this dialog never changes stock.
Future<void> showLabelPrintDialog(
  BuildContext context,
  List<StockUnit> units,
  List<Product> products, {
  required LabelPrintingService service,
}) async {
  final productMap = {for (final product in products) product.id: product};
  // One checkbox per physical item, even if a caller repeats it in a list.
  final unitMap = {for (final unit in units) unit.id: unit};
  final labels = unitMap.values.map((unit) {
    final product = productMap[unit.productId];
    return LabelItem(
      uid: unit.id,
      code: unit.code,
      name: product?.name ?? unit.productId,
      sku: product?.sku ?? '',
    );
  }).toList();
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => LabelPrintDialog(service: service, labels: labels),
  );
}

Future<void> showPrinterSettingsDialog(
  BuildContext context, {
  required LabelPrintingService service,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => LabelPrintDialog(service: service, settingsOnly: true),
);

class LabelPrintDialog extends StatefulWidget {
  const LabelPrintDialog({
    super.key,
    required this.service,
    this.labels = const [],
    this.settingsOnly = false,
  });

  final LabelPrintingService service;
  final List<LabelItem> labels;
  final bool settingsOnly;

  @override
  State<LabelPrintDialog> createState() => _LabelPrintDialogState();
}

class _LabelPrintDialogState extends State<LabelPrintDialog> {
  final _width = TextEditingController(text: '50');
  final _height = TextEditingController(text: '30');
  final _gap = TextEditingController(text: '2');
  final _host = TextEditingController();
  final _port = TextEditingController(text: '9100');
  final _copies = TextEditingController(text: '1');
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _listScroll = ScrollController();
  late final Set<String> _selected;
  LabelPrintMethod _method = LabelPrintMethod.system;
  LabelPaper _paper = LabelPaper.roll;
  int _dpi = 203;
  bool _loading = true, _busy = false, _previewing = false;
  String? _error, _message, _previewError;
  LabelBitmap? _bitmap;
  Timer? _previewTimer;
  int _previewVersion = 0;

  bool get _lan => _method != LabelPrintMethod.system;
  List<LabelItem> get _chosen =>
      widget.labels.where((label) => _selected.contains(label.uid)).toList();
  int get _copyCount => int.tryParse(_copies.text.trim()) ?? 0;
  int get _total => _selected.length * _copyCount;
  bool get _canPrint =>
      !_loading &&
      !_busy &&
      _selected.isNotEmpty &&
      _copyCount >= 1 &&
      _copyCount <= 20 &&
      _total <= 500;

  @override
  void initState() {
    super.initState();
    _selected = widget.labels.map((label) => label.uid).toSet();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final settings = await widget.service.loadSettings();
      if (!mounted) return;
      _width.text = _number(settings.widthMm);
      _height.text = _number(settings.heightMm);
      _gap.text = _number(settings.gapMm);
      _host.text = settings.host;
      _port.text = '${settings.port}';
      _method = settings.method;
      _paper = settings.paper;
      _dpi = settings.dpi;
    } catch (error) {
      if (!mounted) return;
      _error = error.toString();
    }
    if (!mounted) return;
    setState(() => _loading = false);
    _schedulePreview(immediate: true);
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    for (final controller in [
      _width,
      _height,
      _gap,
      _host,
      _port,
      _copies,
      _search,
    ]) {
      controller.dispose();
    }
    _scroll.dispose();
    _listScroll.dispose();
    super.dispose();
  }

  static String _number(num value) =>
      value == value.roundToDouble() ? '${value.toInt()}' : '$value';

  double _millimeters(TextEditingController controller, String label) {
    final value = double.tryParse(controller.text.trim().replaceAll(',', '.'));
    if (value == null || !value.isFinite) {
      throw InventoryException('Nhập $label bằng milimét.');
    }
    return value;
  }

  LabelPrinterSettings _readSettings({bool requireConnection = false}) {
    final port = int.tryParse(_port.text.trim());
    if (_lan && port == null) {
      throw const InventoryException(
        'Cổng máy in phải là một số từ 1 đến 65535.',
      );
    }
    final settings = LabelPrinterSettings(
      method: _method,
      paper: _lan ? LabelPaper.roll : _paper,
      widthMm: _millimeters(_width, 'chiều rộng tem'),
      heightMm: _millimeters(_height, 'chiều cao tem'),
      gapMm: _millimeters(_gap, 'khe hở giữa hai tem'),
      dpi: _dpi,
      host: _host.text.trim(),
      port: port ?? 9100,
    );
    settings.validate(requireConnection: requireConnection);
    return settings;
  }

  void _schedulePreview({bool immediate = false}) {
    _previewTimer?.cancel();
    final version = ++_previewVersion;
    if (widget.settingsOnly || _loading) return;
    setState(() {
      _bitmap = null;
      _previewError = null;
      _previewing = _selected.isNotEmpty;
    });
    if (_selected.isEmpty) return;
    if (immediate) {
      unawaited(_makePreview(version));
    } else {
      _previewTimer = Timer(
        const Duration(milliseconds: 250),
        () => unawaited(_makePreview(version)),
      );
    }
  }

  Future<void> _makePreview(int version) async {
    try {
      final labels = _chosen;
      if (labels.isEmpty) return;
      final bitmap = await widget.service.preview(
        labels.first,
        _readSettings(),
      );
      if (!mounted || version != _previewVersion) return;
      setState(() => _bitmap = bitmap);
    } catch (error) {
      if (!mounted || version != _previewVersion) return;
      setState(() => _previewError = error.toString());
    } finally {
      if (mounted && version == _previewVersion) {
        setState(() => _previewing = false);
      }
    }
  }

  Future<void> _perform(Future<String?> Function() operation) async {
    if (_busy || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
      _error = null;
    });
    try {
      final message = await operation();
      if (mounted) setState(() => _message = message);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_scroll.hasClients) {
          unawaited(
            _scroll.animateTo(
              0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            ),
          );
        }
      }
    }
  }

  Future<void> _save() => _perform(() async {
    await widget.service.saveSettings(_readSettings(requireConnection: _lan));
    return 'Đã lưu cấu hình máy in trên thiết bị này.';
  });

  Future<void> _probe() => _perform(() async {
    final settings = _readSettings(requireConnection: true);
    await widget.service.testConnection(settings);
    return 'Đã kết nối ${settings.host}:${settings.port}. '
        '${widget.settingsOnly ? 'Mở In tem từ danh sách hàng để in thử 1 tem.' : 'Bấm In thử 1 tem để kiểm tra đúng loại máy và khổ giấy.'}';
  });

  Future<void> _print({bool single = false}) => _perform(() async {
    final chosen = _chosen;
    if (chosen.isEmpty) {
      throw const InventoryException('Chọn ít nhất một đơn vị để in tem.');
    }
    final copies = single ? 1 : _copyCount;
    if (copies < 1 ||
        copies > 20 ||
        (!single && chosen.length * copies > 500)) {
      throw const InventoryException(
        'Mỗi UID từ 1–20 bản, tối đa 500 tem mỗi lượt.',
      );
    }
    final result = await widget.service.printLabels(
      single ? [chosen.first] : chosen,
      _readSettings(requireConnection: _lan),
      copies: copies,
    );
    if (result.cancelled) return 'Đã đóng hộp thoại in. Chưa gửi lệnh in.';
    return result.viaSystem
        ? 'Đã chuyển ${result.labelCount} tem tới hệ thống in. Kiểm tra tem thực tế.'
        : 'Đã gửi ${result.labelCount} tem tới máy in. Kiểm tra tem thực tế.';
  });

  void _setSelection(void Function() change) {
    setState(change);
    _schedulePreview();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        insetPadding: EdgeInsets.all(screen.width < 600 ? 8 : 24),
        backgroundColor: AppColors.background,
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 1040,
          height: math.min(
            850.0,
            screen.height - (screen.width < 600 ? 16 : 48),
          ),
          child: Column(
            children: [
              _header(),
              if (_busy) const LinearProgressIndicator(minHeight: 3),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : Scrollbar(
                        controller: _scroll,
                        child: SingleChildScrollView(
                          key: const ValueKey('label-dialog-scroll'),
                          controller: _scroll,
                          padding: EdgeInsets.all(screen.width < 600 ? 12 : 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_error != null) ...[
                                InfoNotice(error: true, message: _error!),
                                const SizedBox(height: 14),
                              ],
                              if (_message != null) ...[
                                InfoNotice(message: _message!),
                                const SizedBox(height: 14),
                              ],
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  if (widget.settingsOnly) {
                                    return _configuration();
                                  }
                                  if (constraints.maxWidth < 730) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _preview(),
                                        const SizedBox(height: 16),
                                        _configuration(),
                                        const SizedBox(height: 16),
                                        _selection(),
                                      ],
                                    );
                                  }
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 6,
                                        child: Column(
                                          children: [
                                            _configuration(),
                                            const SizedBox(height: 16),
                                            _selection(),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 18),
                                      Expanded(flex: 5, child: _preview()),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() => Material(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
      child: Row(
        children: [
          const Icon(Icons.print_outlined, color: AppColors.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.settingsOnly ? 'Cài đặt máy in tem' : 'In tem QR',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  widget.settingsOnly
                      ? 'Lưu riêng trên thiết bị này'
                      : 'Mỗi tem gắn với một UID có sẵn',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('close-label-dialog'),
            tooltip: 'Đóng',
            onPressed: _busy ? null : () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    ),
  );

  Widget _configuration() => Panel(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading(title: 'Máy in & khổ tem'),
        const SizedBox(height: 16),
        DropdownButtonFormField<LabelPrintMethod>(
          key: ValueKey('label-method-${_method.name}'),
          initialValue: _method,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Cách in'),
          items: const [
            DropdownMenuItem(
              value: LabelPrintMethod.system,
              child: Text('Máy in hệ thống / PDF'),
            ),
            DropdownMenuItem(
              value: LabelPrintMethod.tspl,
              child: Text('LAN trực tiếp · TSPL'),
            ),
            DropdownMenuItem(
              value: LabelPrintMethod.zpl,
              child: Text('LAN trực tiếp · ZPL'),
            ),
          ],
          onChanged: _busy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() {
                    _method = value;
                    if (_lan) _paper = LabelPaper.roll;
                  });
                  _schedulePreview();
                },
        ),
        const SizedBox(height: 12),
        Text(
          _lan
              ? 'Chọn TSPL hoặc ZPL đúng theo máy in. Điện thoại/PC phải cùng mạng với máy in.'
              : 'Chọn máy in LAN đã thêm vào Windows trong hộp thoại in. Android dùng dịch vụ in tương thích của máy.',
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.muted,
            height: 1.5,
          ),
        ),
        if (_lan) ...[
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('label-host'),
            controller: _host,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'IP hoặc tên máy in',
              hintText: 'Ví dụ: 192.168.1.50',
              prefixIcon: Icon(Icons.router_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('label-port'),
            controller: _port,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Cổng TCP',
              hintText: '9100',
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('test-printer-connection'),
              onPressed: _busy ? null : _probe,
              icon: const Icon(Icons.lan_outlined, size: 18),
              label: const Text('Kiểm tra kết nối'),
            ),
          ),
          const SizedBox(height: 8),
        ] else ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<LabelPaper>(
            key: ValueKey('label-paper-${_paper.name}'),
            initialValue: _paper,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Giấy in'),
            items: const [
              DropdownMenuItem(
                value: LabelPaper.roll,
                child: Text('Tem cuộn · mỗi trang một tem'),
              ),
              DropdownMenuItem(
                value: LabelPaper.a4,
                child: Text('Giấy A4 · nhiều tem trên trang'),
              ),
            ],
            onChanged: _busy
                ? null
                : (value) {
                    if (value == null) return;
                    setState(() => _paper = value);
                    _schedulePreview();
                  },
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Khổ tem phổ biến',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 7,
          runSpacing: 6,
          children: [(40, 30), (50, 30), (60, 40)]
              .map(
                (size) => ActionChip(
                  label: Text('${size.$1} × ${size.$2} mm'),
                  onPressed: _busy
                      ? null
                      : () {
                          _width.text = '${size.$1}';
                          _height.text = '${size.$2}';
                          _schedulePreview();
                        },
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: _dimension(_width, 'Rộng (mm)', 'label-width')),
            const SizedBox(width: 10),
            Expanded(child: _dimension(_height, 'Cao (mm)', 'label-height')),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _dimension(
                _gap,
                'Khe tem (mm)',
                'label-gap',
                enabled: _paper == LabelPaper.roll,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('label-dpi-$_dpi'),
                initialValue: _dpi,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Độ nét'),
                items: const [
                  DropdownMenuItem(value: 203, child: Text('203 dpi')),
                  DropdownMenuItem(value: 300, child: Text('300 dpi')),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value == null) return;
                        setState(() => _dpi = value);
                        _schedulePreview();
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _lan
              ? _method == LabelPrintMethod.zpl
                    ? 'Dùng tem một cột. Máy ZPL cần được căn chỉnh cảm biến theo cuộn tem; khe tem lớn hơn 0 chọn giấy có khe. Đặt đúng độ phân giải của máy.'
                    : 'Dùng tem một cột. Đặt đúng khe hở giữa hai tem và độ phân giải ghi trên máy in.'
              : _paper == LabelPaper.a4
              ? 'Giấy A4 dùng lề 10 mm, các tem cách nhau 2 mm. Chọn tỉ lệ 100% khi in.'
              : 'Trong hộp thoại in, chọn đúng khổ giấy và tỉ lệ 100%; tắt co giãn vừa trang.',
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.muted,
            height: 1.5,
          ),
        ),
      ],
    ),
  );

  Widget _dimension(
    TextEditingController controller,
    String label,
    String key, {
    bool enabled = true,
  }) => TextField(
    key: ValueKey(key),
    controller: controller,
    enabled: !_busy && enabled,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
    onChanged: (_) => _schedulePreview(),
    decoration: InputDecoration(labelText: label),
  );

  Widget _selection() {
    final query = _search.text.trim().toLowerCase();
    final visible = widget.labels
        .where(
          (label) => '${label.name} ${label.sku} ${label.code} ${label.uid}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            title: 'Chọn đơn vị in tem',
            subtitle:
                '${_selected.length}/${widget.labels.length} UID được chọn',
          ),
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('label-unit-search'),
            controller: _search,
            enabled: !_busy,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Tên sản phẩm, SKU hoặc UID…',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                key: const ValueKey('select-all-labels'),
                onPressed: _busy
                    ? null
                    : () => _setSelection(
                        () =>
                            _selected.addAll(visible.map((label) => label.uid)),
                      ),
                child: Text(
                  query.isEmpty
                      ? 'Chọn tất cả'
                      : 'Chọn kết quả (${visible.length})',
                ),
              ),
              TextButton(
                key: const ValueKey('clear-label-selection'),
                onPressed: _busy || _selected.isEmpty
                    ? null
                    : () => _setSelection(_selected.clear),
                child: const Text('Bỏ chọn tất cả'),
              ),
            ],
          ),
          if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Không có đơn vị phù hợp.',
                textAlign: TextAlign.center,
              ),
            )
          else
            SizedBox(
              height: math.min(250.0, visible.length * 82.0),
              child: Scrollbar(
                controller: _listScroll,
                child: ListView.separated(
                  key: const ValueKey('label-unit-list'),
                  controller: _listScroll,
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final label = visible[index];
                    return CheckboxListTile(
                      key: ValueKey('label-select-${label.uid}'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _selected.contains(label.uid),
                      title: Text(
                        label.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        label.code,
                        style: const TextStyle(fontSize: 11),
                        softWrap: true,
                      ),
                      onChanged: _busy
                          ? null
                          : (value) => _setSelection(() {
                              if (value == true) {
                                _selected.add(label.uid);
                              } else {
                                _selected.remove(label.uid);
                              }
                            }),
                    );
                  },
                ),
              ),
            ),
          const Divider(height: 28),
          TextField(
            key: const ValueKey('label-copies'),
            controller: _copies,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Số bản cho mỗi UID',
              helperText: '1–20 bản / UID; tối đa 500 tem mỗi lượt.',
              helperMaxLines: 2,
              errorText: _copyCount < 1 || _copyCount > 20
                  ? 'Nhập từ 1 đến 20.'
                  : _total > 500
                  ? 'Đang chọn $_total tem. Giảm còn tối đa 500.'
                  : null,
              errorMaxLines: 2,
            ),
          ),
          if (_copyCount > 1) ...[
            const SizedBox(height: 10),
            const Text(
              'Các bản in thêm của cùng UID cùng chỉ một món hàng. Dán lên đúng món đó.',
              style: TextStyle(fontSize: 11, color: AppColors.amber),
            ),
          ],
        ],
      ),
    );
  }

  Widget _preview() {
    final first = _chosen.firstOrNull;
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeading(title: 'Xem trước tem'),
          const SizedBox(height: 14),
          Container(
            constraints: const BoxConstraints(minHeight: 150),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: _previewing
                ? const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : _bitmap != null
                ? Image.memory(
                    _bitmap!.png,
                    key: const ValueKey('label-raster-preview'),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none,
                    gaplessPlayback: true,
                    semanticLabel: 'Tem QR của ${first?.name ?? ''}',
                  )
                : Center(
                    child: Text(
                      _previewError ?? 'Chọn một đơn vị để xem tem.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: _previewError != null
                            ? AppColors.red
                            : AppColors.muted,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          Text(
            '${_width.text} × ${_height.text} mm · $_dpi dpi',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          const Text(
            'Ảnh trên là nội dung được gửi in, phóng to để dễ xem. QR chứa UID đầy đủ của món hàng.',
            style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.5),
          ),
          if (first != null) ...[
            const SizedBox(height: 12),
            SelectableText(
              'UID: ${first.uid}',
              style: const TextStyle(fontSize: 11),
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'Nên in thử 1 tem và quét lại trước khi in cả lượt.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _footer() => Material(
    color: Colors.white,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.settingsOnly) ...[
              Text(
                '${_selected.length} UID × $_copyCount bản = $_total tem',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: _total > 500 ? AppColors.red : AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('save-label-settings'),
                  onPressed: _busy || _loading ? null : _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Lưu cấu hình'),
                ),
                if (!widget.settingsOnly) ...[
                  OutlinedButton(
                    key: const ValueKey('print-one-label'),
                    onPressed: _busy || _loading || _selected.isEmpty
                        ? null
                        : () => _print(single: true),
                    child: const Text('In thử 1 tem'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('print-selected-labels'),
                    onPressed: _canPrint ? () => _print() : null,
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: Text('In $_total tem'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
