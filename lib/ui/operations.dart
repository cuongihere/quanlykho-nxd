import 'package:material_ui/material_ui.dart';

import '../application/inventory_controller.dart';
import '../domain/models.dart';
import 'components.dart';
import 'event_widgets.dart';
import 'products.dart' show askText;
import 'scanner.dart';
import 'services.dart';
import 'theme.dart';

class ReceivePage extends StatefulWidget {
  const ReceivePage({
    super.key,
    required this.controller,
    required this.navigate,
    required this.services,
    this.initialProductId,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  final UiServices services;
  final String? initialProductId;
  @override
  State<ReceivePage> createState() => _ReceivePageState();
}

class _ReceivePageState extends State<ReceivePage> {
  final _form = GlobalKey<FormState>();
  final _qty = TextEditingController(text: '1'),
      _cost = TextEditingController(),
      _location = TextEditingController(),
      _batch = TextEditingController(),
      _note = TextEditingController();
  String? _productId;
  List<StockUnit> _received = [];
  bool _saved = false;
  @override
  void initState() {
    super.initState();
    _productId = widget.initialProductId;
  }

  @override
  void dispose() {
    for (final c in [_qty, _cost, _location, _batch, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final product = _productId == null ? null : c.productById(_productId!);
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeading(
            title: 'Nhập kho',
            subtitle: 'Ghi nhận hàng thực tế và tạo tem cho từng đơn vị.',
          ),
          const SizedBox(height: 22),
          if (c.products.isEmpty)
            Panel(
              child: EmptyState(
                title: 'Tạo danh mục trước khi nhập hàng',
                message: 'Mỗi loại hoa, bình hoặc phụ kiện cần một mã chủng loại SKU.',
                action: FilledButton(
                  onPressed: () => widget.navigate('/products'),
                  child: const Text('Tạo sản phẩm'),
                ),
              ),
            )
          else
            Panel(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeading(title: 'Thông tin phiếu nhập'),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<String>(
                      initialValue: _productId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Sản phẩm *',
                        prefixIcon: Icon(Icons.local_florist_outlined),
                      ),
                      items: c.products
                          .map(
                            (p) => DropdownMenuItem(
                              value: p.id,
                              child: Text(
                                '${p.sku} · ${p.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      validator: (v) =>
                          v == null ? 'Chọn sản phẩm cần nhập' : null,
                      onChanged: (v) => setState(() {
                        _productId = v;
                        _saved = false;
                      }),
                    ),
                    const SizedBox(height: 18),
                    FormColumns(
                      children: [
                        TextFormField(
                          key: const ValueKey('receive-quantity'),
                          controller: _qty,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText:
                                'Số lượng ${product?.unit.toLowerCase() ?? ''} *',
                          ),
                          validator: (v) {
                            final n = double.tryParse(
                              (v ?? '').replaceAll(',', '.'),
                            );
                            if (n == null || n <= 0) {
                              return 'Số lượng phải lớn hơn 0';
                            }
                            if (product?.isSerialized == true &&
                                n != n.roundToDouble()) {
                              return 'Hàng UID phải nhập số nguyên';
                            }
                            return null;
                          },
                        ),
                        TextFormField(
                          controller: _cost,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Giá vốn mỗi đơn vị (VND)',
                            hintText: 'Để trống nếu chưa biết',
                          ),
                          validator: (v) => v == null || v.isEmpty
                              ? null
                              : int.tryParse(v) == null || int.parse(v) < 0
                              ? 'Nhập số tiền không âm'
                              : null,
                        ),
                        TextFormField(
                          controller: _location,
                          decoration: const InputDecoration(
                            labelText: 'Vị trí',
                            hintText: 'Kệ A-01',
                          ),
                        ),
                        TextFormField(
                          controller: _batch,
                          decoration: const InputDecoration(
                            labelText: 'Mã lô nhập',
                            hintText: 'Tự tạo nếu để trống',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: _note,
                      minLines: 2,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Ghi chú / nhà cung cấp',
                      ),
                    ),
                    const SizedBox(height: 20),
                    InfoNotice(
                      message: product?.isSerialized == false
                          ? 'Vật tư này quản lý theo số lượng, không sinh tem từng đơn vị.'
                          : 'Mỗi đơn vị nhập kho sẽ có một UID và mã QR riêng. Bình đã cắm từ trước được nhập trực tiếp, không trừ nguyên liệu lần nữa.',
                    ),
                    const SizedBox(height: 20),
                    AsyncActionButton(
                      key: const ValueKey('receive-submit'),
                      label: 'Xác nhận nhập kho',
                      icon: Icons.move_to_inbox_outlined,
                      onPressed: _saved
                          ? null
                          : () async {
                              if (!_form.currentState!.validate()) return;
                              final p = c.productById(_productId!)!;
                              final quantity = double.parse(
                                _qty.text.replaceAll(',', '.'),
                              );
                              final ok = await confirmAction(
                                context,
                                title: 'Nhập hàng vào kho?',
                                message:
                                    '${formatNumber(quantity)} ${p.unit.toLowerCase()} · ${p.name}\n${_cost.text.isEmpty ? 'Giá vốn chưa xác định.' : 'Giá vốn mỗi đơn vị: ${money(int.parse(_cost.text))}'}',
                                confirmLabel: 'Nhập kho',
                              );
                              if (!ok) return;
                              if (p.isSerialized) {
                                final units = await c.receiveStock(
                                  productId: p.id,
                                  quantity: quantity.toInt(),
                                  unitCost: int.tryParse(_cost.text),
                                  location: _location.text.trim(),
                                  batchId: _batch.text.trim(),
                                  note: _note.text.trim(),
                                );
                                if (context.mounted) {
                                  setState(() {
                                    _received = units;
                                    _saved = true;
                                  });
                                }
                              } else {
                                await c.receiveQuantity(
                                  productId: p.id,
                                  quantity: quantity,
                                  unitCost: int.tryParse(_cost.text),
                                  note: _note.text.trim(),
                                );
                                if (mounted) {
                                  setState(() {
                                    _received = [];
                                    _saved = true;
                                  });
                                }
                              }
                              if (context.mounted) {
                                showFeedback(
                                  context,
                                  'Đã ghi nhận phiếu nhập trên thiết bị.',
                                );
                              }
                            },
                    ),
                  ],
                ),
              ),
            ),
          if (_saved) ...[
            const SizedBox(height: 20),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeading(
                    title: 'Đã ghi nhận phiếu nhập',
                    subtitle: _received.isEmpty
                        ? 'Tồn vật tư đã được cập nhật trên thiết bị.'
                        : '${_received.length} UID mới. In tem và dán lên đúng sản phẩm.',
                    action:
                        _received.isNotEmpty &&
                            widget.services.printUnits != null
                        ? OutlinedButton.icon(
                            onPressed: () =>
                                widget.services.printUnits!(context, _received),
                            icon: const Icon(Icons.print_outlined, size: 18),
                            label: const Text('In tem'),
                          )
                        : null,
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _saved = false;
                      _received = [];
                      _qty.text = '1';
                      _batch.clear();
                      _note.clear();
                    }),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Tạo phiếu nhập tiếp theo'),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _received
                        .take(40)
                        .map(
                          (u) => ActionChip(
                            label: Text(
                              u.code,
                              style: const TextStyle(fontSize: 11),
                            ),
                            onPressed: () => widget.navigate('/units/${u.id}'),
                          ),
                        )
                        .toList(),
                  ),
                  if (_received.length > 40)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Và ${_received.length - 40} UID khác. Nút In tem bao gồm toàn bộ phiếu.',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class SalesPage extends StatefulWidget {
  const SalesPage({
    super.key,
    required this.controller,
    required this.navigate,
    this.initialUnitCode,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  final String? initialUnitCode;
  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
  final _scan = TextEditingController(),
      _customer = TextEditingController(),
      _total = TextEditingController(text: '0');
  final List<String> _unitIds = [];
  final List<QuantityLine> _quantities = [];
  @override
  void initState() {
    super.initState();
    if (widget.initialUnitCode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addCode(widget.initialUnitCode!);
      });
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    _customer.dispose();
    _total.dispose();
    super.dispose();
  }

  void _suggestTotal() {
    final c = widget.controller;
    var amount = 0;
    for (final id in _unitIds) {
      final u = c.unitById(id);
      amount += u == null ? 0 : c.productById(u.productId)?.salePrice ?? 0;
    }
    for (final line in _quantities) {
      amount +=
          ((c.productById(line.productId)?.salePrice ?? 0) * line.quantity)
              .round();
    }
    _total.text = amount.toString();
  }

  void _addCode(String code) {
    final c = widget.controller;
    final unit = c.unitByCode(code);
    if (unit == null) {
      showFeedback(
        context,
        'Không tìm thấy UID. Với vật tư theo số lượng, dùng Thêm vật tư.',
        error: true,
      );
      return;
    }
    if (_unitIds.contains(unit.id)) {
      showFeedback(context, '${unit.code} đã có trong phiếu.', error: true);
      return;
    }
    if (!unit.isAvailable) {
      showFeedback(
        context,
        '${unit.code}: ${unit.statusLabel}. Không thể xuất.',
        error: true,
      );
      return;
    }
    setState(() {
      _unitIds.add(unit.id);
      _scan.clear();
      _suggestTotal();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final units = _unitIds.map(c.unitById).whereType<StockUnit>().toList();
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeading(
            title: 'Xuất kho / Bán hàng',
            subtitle: 'Quét đúng UID của sản phẩm giao cho khách.',
          ),
          const SizedBox(height: 22),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeading(title: 'Thêm hàng vào phiếu'),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('sale-scan'),
                        controller: _scan,
                        onSubmitted: _addCode,
                        decoration: InputDecoration(
                          labelText: 'Quét hoặc nhập UID',
                          hintText: 'Đầu đọc USB: quét rồi Enter',
                          prefixIcon: const Icon(Icons.qr_code_2_rounded),
                          suffixIcon: IconButton(
                            onPressed: () => _addCode(_scan.text),
                            icon: const Icon(Icons.add_rounded),
                            tooltip: 'Thêm UID',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filled(
                      onPressed: () async {
                        final code = await scanCode(context);
                        if (code != null && mounted) _addCode(code);
                      },
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      tooltip: 'Mở camera quét mã',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _pickUnit(context, c),
                      icon: const Icon(Icons.checklist_rounded, size: 17),
                      label: const Text('Chọn UID'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final line = await chooseQuantityLine(
                          context,
                          c,
                          quantityOnly: true,
                        );
                        if (line != null) {
                          if (_quantities.any(
                            (q) => q.productId == line.productId,
                          )) {
                            if (context.mounted) {
                              showFeedback(
                                context,
                                'Vật tư đã có trong phiếu. Xóa dòng cũ để nhập lại.',
                                error: true,
                              );
                            }
                            return;
                          }
                          setState(() {
                            _quantities.add(line);
                            _suggestTotal();
                          });
                        }
                      },
                      icon: const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 17,
                      ),
                      label: const Text('Thêm vật tư'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeading(
                  title: 'Hàng đã chọn',
                  subtitle:
                      '${units.length} đơn vị riêng biệt · ${_quantities.length} loại vật tư',
                ),
                const SizedBox(height: 12),
                if (units.isEmpty && _quantities.isEmpty)
                  const EmptyState(
                    title: 'Phiếu chưa có hàng',
                    message: 'Quét mã trên từng cành hoa hoặc bình thành phẩm để bắt đầu.',
                    icon: Icons.qr_code_scanner_rounded,
                  ),
                ...units.map((u) {
                  final p = c.productById(u.productId);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ProductArt(
                      name: p?.name ?? '',
                      category: p?.category ?? '',
                      size: 40,
                      imageBytes: c.imageBytes(p?.imageId),
                    ),
                    title: Text(
                      p?.name ?? u.productId,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${u.code} · 1 ${p?.unit.toLowerCase() ?? ''}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          money(p?.salePrice),
                          style: const TextStyle(fontSize: 12),
                        ),
                        IconButton(
                          onPressed: () => setState(() {
                            _unitIds.remove(u.id);
                            _suggestTotal();
                          }),
                          icon: const Icon(Icons.close_rounded, size: 17),
                          tooltip: 'Bỏ khỏi phiếu',
                        ),
                      ],
                    ),
                  );
                }),
                ..._quantities.map((q) {
                  final p = c.productById(q.productId);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.category_outlined,
                      color: AppColors.green,
                    ),
                    title: Text(
                      p?.name ?? q.productId,
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      '${formatNumber(q.quantity)} ${p?.unit ?? ''}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: IconButton(
                      onPressed: () => setState(() {
                        _quantities.remove(q);
                        _suggestTotal();
                      }),
                      icon: const Icon(Icons.close_rounded, size: 17),
                      tooltip: 'Bỏ vật tư',
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeading(title: 'Thông tin bán hàng'),
                const SizedBox(height: 18),
                FormColumns(
                  children: [
                    TextField(
                      controller: _customer,
                      decoration: const InputDecoration(
                        labelText: 'Khách hàng / ghi chú',
                      ),
                    ),
                    TextField(
                      controller: _total,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Tổng tiền thực thu (VND)',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const InfoNotice(
                  message: 'Phiếu ghi local trước, tồn kho chung được xác nhận khi đồng bộ. Một UID không thể xuất hai lần.',
                ),
                const SizedBox(height: 20),
                AsyncActionButton(
                  key: const ValueKey('sale-submit'),
                  label: 'Xác nhận xuất bán',
                  icon: Icons.check_rounded,
                  onPressed: units.isEmpty && _quantities.isEmpty
                      ? null
                      : () async {
                          final total = int.tryParse(_total.text);
                          if (total == null || total < 0) {
                            throw const InventoryException(
                              'Nhập số tiền không âm.',
                            );
                          }
                          final ok = await confirmAction(
                            context,
                            title: 'Xác nhận xuất bán?',
                            message:
                                '${units.length} UID và ${_quantities.length} loại vật tư sẽ được xuất.\nTổng thực thu: ${money(total)}',
                            confirmLabel: 'Xuất bán',
                          );
                          if (!ok) return;
                          await c.sellUnits(
                            unitIds: List.of(_unitIds),
                            total: total,
                            customer: _customer.text.trim(),
                            quantityLines: List.of(_quantities),
                          );
                          if (context.mounted) {
                            setState(() {
                              _unitIds.clear();
                              _quantities.clear();
                              _total.text = '0';
                              _customer.clear();
                            });
                            showFeedback(
                              context,
                              'Đã ghi nhận phiếu bán. Xem trạng thái tại Đồng bộ.',
                            );
                          }
                        },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickUnit(BuildContext context, InventoryController c) async {
    final available = c.units
        .where((u) => u.isAvailable && !_unitIds.contains(u.id))
        .toList();
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Chọn đúng đơn vị thực tế'),
        content: SizedBox(
          width: 480,
          height: 360,
          child: available.isEmpty
              ? const Center(child: Text('Không có UID khả dụng.'))
              : ListView.builder(
                  itemCount: available.length,
                  itemBuilder: (context, index) {
                    final u = available[index];
                    return ListTile(
                      title: Text(
                        u.code,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        '${c.productById(u.productId)?.name ?? ''} · ${u.location}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      onTap: () => Navigator.pop(context, u.code),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
    if (selected != null && mounted) _addCode(selected);
  }
}

Future<QuantityLine?> chooseQuantityLine(
  BuildContext context,
  InventoryController c, {
  bool quantityOnly = false,
  bool allowZero = false,
}) => showDialog<QuantityLine>(
  context: context,
  builder: (_) => _QuantityDialog(
    controller: c,
    quantityOnly: quantityOnly,
    allowZero: allowZero,
  ),
);

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({
    required this.controller,
    required this.quantityOnly,
    required this.allowZero,
  });
  final InventoryController controller;
  final bool quantityOnly;
  final bool allowZero;
  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  String? _id;
  final _qty = TextEditingController(text: '1');
  final _form = GlobalKey<FormState>();
  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = widget.controller.products
        .where((p) => !widget.quantityOnly || !p.isSerialized)
        .toList();
    return AlertDialog(
      title: Text(
        widget.allowZero
            ? 'Tồn vật tư đếm thực tế'
            : widget.quantityOnly
            ? 'Thêm vật tư theo số lượng'
            : 'Thêm định mức nguyên liệu',
      ),
      content: SizedBox(
        width: 430,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (products.isEmpty)
                const Text('Chưa có sản phẩm phù hợp.')
              else
                DropdownButtonFormField<String>(
                  initialValue: _id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Sản phẩm *'),
                  items: products
                      .map(
                        (p) => DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            '${p.sku} · ${p.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  validator: (v) => v == null ? 'Chọn sản phẩm' : null,
                  onChanged: (v) => setState(() => _id = v),
                ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Số lượng *'),
                validator: (v) {
                  final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                  if (n == null ||
                      !n.isFinite ||
                      (widget.allowZero ? n < 0 : n <= 0)) {
                    return widget.allowZero
                        ? 'Nhập số từ 0 trở lên'
                        : 'Nhập số lớn hơn 0';
                  }
                  if (_id != null &&
                      widget.controller.productById(_id!)!.isSerialized &&
                      n != n.roundToDouble()) {
                    return 'UID cần số nguyên';
                  }
                  return null;
                },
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
          onPressed: products.isEmpty
              ? null
              : () {
                  if (_form.currentState!.validate()) {
                    Navigator.pop(
                      context,
                      QuantityLine(
                        productId: _id!,
                        quantity: double.parse(_qty.text.replaceAll(',', '.')),
                      ),
                    );
                  }
                },
          child: Text(widget.allowZero ? 'Tiếp tục' : 'Thêm'),
        ),
      ],
    );
  }
}

class StocktakePage extends StatefulWidget {
  const StocktakePage({
    super.key,
    required this.controller,
    required this.navigate,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  @override
  State<StocktakePage> createState() => _StocktakePageState();
}

class _StocktakePageState extends State<StocktakePage> {
  final _location = TextEditingController(),
      _scan = TextEditingController(),
      _reason = TextEditingController();
  Set<String>? _expected;
  final Set<String> _scanned = {};
  @override
  void dispose() {
    _location.dispose();
    _scan.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _add(String value) {
    final u = widget.controller.unitByCode(value);
    if (u == null) {
      showFeedback(
        context,
        'UID chưa có trong hệ thống. Kiểm tra tem hoặc nhập tồn đầu kỳ.',
        error: true,
      );
      return;
    }
    if (!['available', 'damaged'].contains(u.status)) {
      showFeedback(
        context,
        '${u.code}: ${u.statusLabel}. Xử lý theo phiếu gốc trước khi kiểm kê.',
        error: true,
      );
      return;
    }
    if (_scanned.contains(u.id)) {
      showFeedback(
        context,
        'Đã quét ${u.code}. Không tính lần hai.',
        error: true,
      );
      return;
    }
    if (u.isAvailable && !_expected!.contains(u.id)) {
      showFeedback(
        context,
        'UID này ngoài phạm vi kiểm kê. Kiểm tra vị trí thực tế.',
        error: true,
      );
      return;
    }
    setState(() {
      _scanned.add(u.id);
      _scan.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final missing = _expected?.difference(_scanned) ?? <String>{};
    final found = _scanned.difference(_expected ?? {});
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: 'Kiểm kê kho',
            subtitle: 'Quét từng UID để đối chiếu với hàng đang có thực tế.',
            actions: [
              OutlinedButton.icon(
                onPressed: () => _quantityStocktake(context, c),
                icon: const Icon(Icons.category_outlined, size: 18),
                label: const Text('Kiểm kê vật tư'),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (_expected == null)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeading(title: 'Bắt đầu phiên kiểm kê'),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _location,
                    decoration: const InputDecoration(
                      labelText: 'Phạm vi vị trí',
                      hintText: 'Để trống để kiểm toàn bộ hàng khả dụng',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const InfoNotice(
                    message: 'Chỉ kiểm hàng đang trong kho. Nguyên liệu đã giữ cho phiếu cắm hoặc thuộc thành phẩm không tính là hàng rời.',
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => setState(() {
                      _expected = c.units
                          .where(
                            (u) =>
                                u.isAvailable &&
                                (_location.text.trim().isEmpty ||
                                    u.location == _location.text.trim()),
                          )
                          .map((u) => u.id)
                          .toSet();
                      _scanned.clear();
                    }),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Bắt đầu kiểm kê'),
                  ),
                ],
              ),
            )
          else ...[
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 150,
                  child: KpiCard(
                    label: 'Theo sổ',
                    value: '${_expected!.length}',
                    icon: Icons.inventory_2_outlined,
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: KpiCard(
                    label: 'Đã quét',
                    value: '${_scanned.length}',
                    icon: Icons.qr_code_scanner_rounded,
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: KpiCard(
                    label: 'Chưa tìm thấy',
                    value: '${missing.length}',
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.amber,
                    background: AppColors.amberLight,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _scan,
                          onSubmitted: _add,
                          decoration: InputDecoration(
                            labelText: 'Quét hoặc nhập UID',
                            prefixIcon: const Icon(Icons.qr_code_2_rounded),
                            suffixIcon: IconButton(
                              onPressed: () => _add(_scan.text),
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: () async {
                          final code = await scanCode(context);
                          if (code != null && mounted) _add(code);
                        },
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        tooltip: 'Camera',
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _scanned.map((id) {
                      final u = c.unitById(id)!;
                      return InputChip(
                        label: Text(
                          u.code,
                          style: const TextStyle(fontSize: 11),
                        ),
                        onDeleted: () => setState(() => _scanned.remove(id)),
                        backgroundColor: found.contains(id)
                            ? AppColors.amberLight
                            : AppColors.greenLight,
                      );
                    }).toList(),
                  ),
                  if (_scanned.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'Các UID đã quét sẽ xuất hiện ở đây.',
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeading(
                    title: 'Đối soát chênh lệch',
                    subtitle:
                        '${missing.length} thiếu · ${found.length} tìm thấy từ nhóm hư hỏng',
                  ),
                  const SizedBox(height: 16),
                  if (missing.isNotEmpty) ...[
                    const InfoNotice(
                      warning: true,
                      message: 'UID thiếu sẽ chuyển sang nhóm không khả dụng (hư hỏng / thiếu kiểm kê), giữ nguyên lịch sử. Kiểm tra danh sách trước khi xác nhận.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: missing
                          .take(60)
                          .map(
                            (id) => Chip(
                              label: Text(
                                c.unitById(id)?.code ?? id,
                                style: const TextStyle(fontSize: 10),
                              ),
                              backgroundColor: AppColors.amberLight,
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _reason,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Lý do chênh lệch / ghi chú *',
                    ),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton(
                        onPressed: () => setState(() => _expected = null),
                        child: const Text('Kết thúc phiên'),
                      ),
                      AsyncActionButton(
                        label: 'Lưu phiếu điều chỉnh',
                        onPressed: missing.isEmpty && found.isEmpty
                            ? null
                            : () async {
                                if (_reason.text.trim().isEmpty) {
                                  throw const InventoryException(
                                    'Cần ghi chú lý do kiểm kê.',
                                  );
                                }
                                final ok = await confirmAction(
                                  context,
                                  title: 'Điều chỉnh sau kiểm kê?',
                                  message:
                                      '${missing.length} UID thiếu sẽ không còn khả dụng. ${found.length} UID tìm thấy được đưa lại vào kho.',
                                  confirmLabel: 'Lưu điều chỉnh',
                                );
                                if (!ok) return;
                                await c.reconcileStocktake(
                                  missingUnitIds: missing.toList(),
                                  foundUnitIds: found.toList(),
                                  note: _reason.text.trim(),
                                );
                                if (context.mounted) {
                                  setState(() {
                                    _expected = null;
                                    _scanned.clear();
                                    _reason.clear();
                                  });
                                  showFeedback(
                                    context,
                                    'Đã lưu phiếu đối soát kiểm kê.',
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _quantityStocktake(
    BuildContext context,
    InventoryController c,
  ) async {
    final line = await chooseQuantityLine(
      context,
      c,
      quantityOnly: true,
      allowZero: true,
    );
    if (line == null || !context.mounted) return;
    final reason = await askText(
      context,
      title: 'Lý do kiểm kê vật tư',
      label: 'Ghi chú đối soát',
    );
    if (reason == null) return;
    try {
      await c.adjustQuantity(
        productId: line.productId,
        actualQuantity: line.quantity,
        reason: reason,
      );
      if (context.mounted) showFeedback(context, 'Đã điều chỉnh tồn vật tư.');
    } catch (e) {
      if (context.mounted) showFeedback(context, e.toString(), error: true);
    }
  }
}

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({
    super.key,
    required this.controller,
    required this.navigate,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  String _filter = 'all', _query = '';
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final events = c.events
        .where(
          (e) =>
              (_filter == 'all' || e.kind == _filter) &&
              '${e.label} ${e.id}'.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeading(
            title: 'Lịch sử giao dịch',
            subtitle: 'Nhật ký nhập, xuất, cắm hoa và điều chỉnh kho.',
          ),
          const SizedBox(height: 22),
          Panel(
            child: Column(
              children: [
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'Tìm nội dung hoặc mã giao dịch…',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children:
                        const {
                              'all': 'Tất cả',
                              'receipt': 'Nhập kho',
                              'sale': 'Bán hàng',
                              'assembly': 'Cắm hoa',
                              'stocktake': 'Kiểm kê',
                              'return': 'Hoàn hàng',
                            }.entries
                            .map(
                              (e) => ChoiceChip(
                                label: Text(
                                  e.value,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: _filter == e.key,
                                onSelected: (_) =>
                                    setState(() => _filter = e.key),
                                showCheckmark: false,
                              ),
                            )
                            .toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Column(
              children: [
                if (events.isEmpty)
                  const EmptyState(
                    title: 'Chưa có giao dịch phù hợp',
                    message: 'Giao dịch mới sẽ được lưu tự động tại đây.',
                    icon: Icons.receipt_long_outlined,
                  ),
                ...events.map(
                  (e) => Column(
                    children: [
                      EventTile(
                        event: e,
                        onTap: () => showEventDetail(context, e),
                      ),
                      if (e.kind == 'sale' && e.status == 'confirmed')
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () async {
                              final ok = await confirmAction(
                                context,
                                title: 'Hoàn toàn bộ phiếu bán?',
                                message: 'Chỉ xác nhận khi đã nhận lại hàng thực tế. Các UID hợp lệ được đưa trở lại kho.',
                                confirmLabel: 'Hoàn hàng',
                              );
                              if (!ok) return;
                              try {
                                await c.returnSale(e.id);
                                if (context.mounted) {
                                  showFeedback(
                                    context,
                                    'Đã ghi phiếu hoàn hàng.',
                                  );
                                }
                              } catch (error) {
                                if (context.mounted) {
                                  showFeedback(
                                    context,
                                    error.toString(),
                                    error: true,
                                  );
                                }
                              }
                            },
                            icon: const Icon(Icons.undo_rounded, size: 15),
                            label: const Text(
                              'Hoàn phiếu bán',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      const Divider(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
