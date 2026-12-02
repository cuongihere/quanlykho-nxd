import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../application/inventory_controller.dart';
import '../domain/models.dart';
import 'components.dart';
import 'event_widgets.dart';
import 'scanner.dart';
import 'services.dart';
import 'theme.dart';

class ProductsPage extends StatefulWidget {
  const ProductsPage({
    super.key,
    required this.controller,
    required this.navigate,
    required this.services,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  final UiServices services;
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  String _query = '', _category = 'Tất cả';
  bool _archived = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final all = c.allProducts.where((p) => p.archived == _archived).toList();
    final rows = all
        .where(
          (p) =>
              (_category == 'Tất cả' || p.category == _category) &&
              '${p.name} ${p.sku}'.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: 'Sản phẩm',
            subtitle: 'Danh mục chủng loại và tồn kho của gia đình.',
            actions: [
              FilledButton.icon(
                key: const ValueKey('add-product'),
                onPressed: () => editProduct(context, c, widget.services),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Thêm sản phẩm'),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Panel(
            child: Column(
              children: [
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'Tìm theo tên hoặc mã SKU…',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilterChip(
                    label: const Text('Sản phẩm đã ngừng sử dụng'),
                    selected: _archived,
                    onSelected: (value) => setState(() {
                      _archived = value;
                      _category = 'Tất cả';
                    }),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: ['Tất cả', ...all.map((p) => p.category).toSet()]
                        .map(
                          (category) => ChoiceChip(
                            label: Text(
                              category,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: _category == category,
                            onSelected: (_) =>
                                setState(() => _category = category),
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
          if (rows.isEmpty)
            Panel(
              child: EmptyState(
                title: _archived
                    ? 'Không có sản phẩm ngừng sử dụng'
                    : all.isEmpty
                    ? 'Chưa có sản phẩm'
                    : 'Không có kết quả',
                message: _archived && all.isEmpty
                    ? 'Các SKU đã ngừng sử dụng sẽ xuất hiện tại đây.'
                    : all.isEmpty
                    ? 'Thêm mã sản phẩm đầu tiên trước khi nhập hàng.'
                    : 'Thử từ khóa khác hoặc thay bộ lọc.',
                action: all.isEmpty && !_archived
                    ? FilledButton(
                        onPressed: () =>
                            editProduct(context, c, widget.services),
                        child: const Text('Thêm sản phẩm'),
                      )
                    : null,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, box) {
                if (box.maxWidth < 700) {
                  return Column(
                    children: rows.map((p) {
                      final s = c.stockFor(p.id);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Panel(
                          padding: const EdgeInsets.all(14),
                          child: InkWell(
                            onTap: () => widget.navigate('/products/${p.id}'),
                            child: Row(
                              children: [
                                ProductArt(
                                  name: p.name,
                                  category: p.category,
                                  size: 62,
                                  imageBytes: c.imageBytes(p.imageId),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${p.sku} · ${p.category}',
                                        style: const TextStyle(
                                          color: AppColors.muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                      const SizedBox(height: 7),
                                      Text(
                                        money(p.salePrice),
                                        style: const TextStyle(
                                          color: AppColors.green,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      formatNumber(s.confirmed),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 22,
                                        color: AppColors.green,
                                      ),
                                    ),
                                    Text(
                                      p.unit,
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                    if (s.pending != 0)
                                      Text(
                                        '${s.pending > 0 ? '+' : ''}${formatNumber(s.pending)} chờ',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: AppColors.amber,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                }
                return Panel(
                  padding: EdgeInsets.zero,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: box.maxWidth - 2),
                      child: DataTable(
                        showCheckboxColumn: false,
                        columns: const [
                          DataColumn(label: Text('Sản phẩm')),
                          DataColumn(label: Text('SKU')),
                          DataColumn(label: Text('Quản lý')),
                          DataColumn(label: Text('Giá bán'), numeric: true),
                          DataColumn(label: Text('Xác nhận'), numeric: true),
                          DataColumn(label: Text('Chờ'), numeric: true),
                          DataColumn(label: Text('Dự kiến'), numeric: true),
                          DataColumn(label: Text('')),
                        ],
                        rows: rows.map((p) {
                          final s = c.stockFor(p.id);
                          return DataRow(
                            onSelectChanged: (_) =>
                                widget.navigate('/products/${p.id}'),
                            cells: [
                              DataCell(
                                Row(
                                  children: [
                                    ProductArt(
                                      name: p.name,
                                      category: p.category,
                                      size: 40,
                                      imageBytes: c.imageBytes(p.imageId),
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          p.category,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              DataCell(Text(p.sku)),
                              DataCell(
                                Text(
                                  p.isSerialized ? 'Từng UID' : 'Số lượng',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                              DataCell(Text(money(p.salePrice))),
                              DataCell(
                                Text(
                                  '${formatNumber(s.confirmed)} ${p.unit.toLowerCase()}',
                                  style: const TextStyle(
                                    color: AppColors.green,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  s.pending == 0
                                      ? '—'
                                      : '${s.pending > 0 ? '+' : ''}${formatNumber(s.pending)}',
                                  style: const TextStyle(
                                    color: AppColors.amber,
                                  ),
                                ),
                              ),
                              DataCell(Text(formatNumber(s.projected))),
                              DataCell(
                                IconButton(
                                  onPressed: () => editProduct(
                                    context,
                                    c,
                                    widget.services,
                                    product: p,
                                  ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 17,
                                  ),
                                  tooltip: 'Chỉnh sửa',
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: 20),
          Text(
            '${rows.length} / ${all.length} chủng loại · Chọn sản phẩm để xem từng đơn vị UID.',
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

Future<void> editProduct(
  BuildContext context,
  InventoryController c,
  UiServices services, {
  Product? product,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      _ProductDialog(controller: c, services: services, product: product),
);

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({
    required this.controller,
    required this.services,
    this.product,
  });
  final InventoryController controller;
  final UiServices services;
  final Product? product;
  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name,
      _sku,
      _price,
      _unit,
      _low,
      _description;
  late String _category, _mode;
  Uint8List? _photo;
  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name);
    _sku = TextEditingController(text: p?.sku);
    _price = TextEditingController(text: (p?.salePrice ?? 0).toString());
    _unit = TextEditingController(text: p?.unit ?? 'Cành');
    _low = TextEditingController(text: (p?.lowStock ?? 5).toString());
    _description = TextEditingController(text: p?.description);
    _category = p?.category ?? 'Hoa giả';
    _mode = p?.trackingMode ?? 'serialized';
  }

  @override
  void dispose() {
    for (final c in [_name, _sku, _price, _unit, _low, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Vui lòng nhập thông tin' : null;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.product == null ? 'Thêm sản phẩm' : 'Chỉnh sửa sản phẩm',
    ),
    content: SizedBox(
      width: 600,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProductArt(
                    name: _name.text,
                    category: _category,
                    size: 76,
                    imageBytes:
                        _photo ??
                        widget.controller.imageBytes(widget.product?.imageId),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ảnh sản phẩm',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'Dùng ảnh rõ từng loại hoa / bình.',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                        if (widget.services.pickImage != null)
                          TextButton.icon(
                            onPressed: () async {
                              final bytes = await widget.services.pickImage!(
                                context,
                              );
                              if (bytes != null && mounted) {
                                setState(() => _photo = bytes);
                              }
                            },
                            icon: const Icon(
                              Icons.add_a_photo_outlined,
                              size: 17,
                            ),
                            label: const Text('Chọn ảnh'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _name,
                validator: _required,
                decoration: const InputDecoration(
                  labelText: 'Tên sản phẩm *',
                  hintText: 'Hoa hồng trắng',
                ),
              ),
              const SizedBox(height: 16),
              FormColumns(
                children: [
                  TextFormField(
                    controller: _sku,
                    validator: _required,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Mã chủng loại (SKU) *',
                      hintText: 'HHT',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Nhóm sản phẩm',
                    ),
                    items:
                        {
                              'Hoa giả',
                              'Bình hoa',
                              'Phụ kiện',
                              'Thành phẩm',
                              _category,
                            }
                            .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)),
                            )
                            .toList(),
                    onChanged: (v) => setState(() => _category = v!),
                  ),
                  TextFormField(
                    controller: _unit,
                    validator: _required,
                    decoration: const InputDecoration(
                      labelText: 'Đơn vị tính *',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _mode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Cách quản lý',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'serialized',
                        child: Text('Từng đơn vị (UID)'),
                      ),
                      DropdownMenuItem(
                        value: 'quantity',
                        child: Text('Theo số lượng'),
                      ),
                    ],
                    onChanged: widget.product != null
                        ? null
                        : (v) => setState(() => _mode = v!),
                  ),
                  TextFormField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    validator: (v) =>
                        int.tryParse(v ?? '') == null || int.parse(v!) < 0
                        ? 'Nhập số tiền không âm'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Giá bán (VND)',
                    ),
                  ),
                  TextFormField(
                    controller: _low,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (v) =>
                        double.tryParse((v ?? '').replaceAll(',', '.')) == null
                        ? 'Nhập số lượng hợp lệ'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Cảnh báo tồn thấp',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _description,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú / màu / kích thước',
                ),
              ),
              if (widget.product == null) ...[
                const SizedBox(height: 16),
                const InfoNotice(
                  message: 'Sau khi tạo chủng loại, vào Nhập kho để sinh UID cho từng sản phẩm thực tế.',
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      AsyncActionButton(
        label: 'Lưu sản phẩm',
        icon: Icons.save_outlined,
        onPressed: () async {
          if (!_form.currentState!.validate()) return;
          final original = widget.product;
          final p = Product(
            id: original?.id ?? '',
            sku: _sku.text.trim().toUpperCase(),
            name: _name.text.trim(),
            category: _category,
            unit: _unit.text.trim(),
            trackingMode: _mode,
            salePrice: int.parse(_price.text),
            lowStock: double.parse(_low.text.replaceAll(',', '.')),
            description: _description.text.trim(),
            imageId: original?.imageId,
            archived: original?.archived ?? false,
            revision: original?.revision ?? 0,
          );
          await widget.controller.saveProduct(p);
          if (_photo != null) {
            final saved = widget.controller.allProducts.firstWhere(
              (v) => v.sku == p.sku,
            );
            await widget.controller.attachProductImage(
              productId: saved.id,
              bytes: _photo!,
              mimeType: 'image/jpeg',
            );
          }
          if (context.mounted) {
            Navigator.pop(context);
            showFeedback(context, 'Đã lưu sản phẩm.');
          }
        },
      ),
    ],
  );
}

class ProductDetailPage extends StatefulWidget {
  const ProductDetailPage({
    super.key,
    required this.controller,
    required this.productId,
    required this.navigate,
    required this.services,
  });
  final InventoryController controller;
  final String productId;
  final void Function(String) navigate;
  final UiServices services;
  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  int _tab = 0;
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = c.productById(widget.productId);
    if (p == null) {
      return const EmptyState(
        title: 'Không tìm thấy sản phẩm',
        message: 'Sản phẩm có thể chưa được đồng bộ về thiết bị.',
      );
    }
    final s = c.stockFor(p.id);
    final units = c.unitsFor(p.id);
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: 'Chi tiết sản phẩm',
            subtitle: 'Danh mục / ${p.sku}',
            onBack: () => widget.navigate('/products'),
            actions: [
              OutlinedButton.icon(
                onPressed: () =>
                    editProduct(context, c, widget.services, product: p),
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: const Text('Chỉnh sửa'),
              ),
              AsyncActionButton(
                label: p.archived ? 'Sử dụng lại' : 'Ngừng sử dụng',
                icon: p.archived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined,
                outlined: true,
                onPressed:
                    !p.archived &&
                        (s.projected > 0 || s.reserved > 0 || s.assembled > 0)
                    ? null
                    : () async {
                        final ok = await confirmAction(
                          context,
                          title: p.archived
                              ? 'Sử dụng lại sản phẩm?'
                              : 'Ngừng sử dụng sản phẩm?',
                          message:
                              '${p.sku} · ${p.name}\nLịch sử và UID cũ được giữ nguyên.',
                          confirmLabel: p.archived
                              ? 'Sử dụng lại'
                              : 'Ngừng sử dụng',
                        );
                        if (!ok) return;
                        await c.saveProduct(p.copyWith(archived: !p.archived));
                        if (context.mounted) widget.navigate('/products');
                      },
              ),
            ],
          ),
          const SizedBox(height: 22),
          Panel(
            child: LayoutBuilder(
              builder: (context, box) {
                final photo = ProductArt(
                  name: p.name,
                  category: p.category,
                  size: box.maxWidth < 550 ? 110 : 156,
                  imageBytes: c.imageBytes(p.imageId),
                );
                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        StatusPill(p.category),
                        if (p.archived)
                          const StatusPill(
                            'Đã ngừng sử dụng',
                            color: AppColors.muted,
                            background: Color(0xFFEDF0EE),
                          ),
                        StatusPill(
                          p.isSerialized ? 'Theo từng UID' : 'Theo số lượng',
                          color: AppColors.muted,
                          background: const Color(0xFFEDF0EE),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'SKU: ${p.sku}   ·   Đơn vị: ${p.unit}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    if (p.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(p.description, style: const TextStyle(fontSize: 12)),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 30,
                      runSpacing: 14,
                      children: [
                        _DetailNumber('Giá bán', money(p.salePrice)),
                        _DetailNumber(
                          'Tồn xác nhận',
                          '${formatNumber(s.confirmed)} ${p.unit.toLowerCase()}',
                        ),
                        _DetailNumber(
                          'Đang giữ / cắm',
                          formatNumber(s.reserved),
                        ),
                        if (s.pending != 0)
                          _DetailNumber(
                            'Biến động chờ',
                            '${s.pending > 0 ? '+' : ''}${formatNumber(s.pending)}',
                            color: AppColors.amber,
                          ),
                      ],
                    ),
                  ],
                );
                return box.maxWidth < 550
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [photo, const SizedBox(height: 18), details],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          photo,
                          const SizedBox(width: 26),
                          Expanded(child: details),
                        ],
                      );
              },
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final code = await scanCode(context);
                  if (code != null) {
                    final unit = c.unitByCode(code);
                    if (unit != null) {
                      widget.navigate('/units/${unit.id}');
                    } else if (context.mounted) {
                      showFeedback(context, 'Không tìm thấy UID.', error: true);
                    }
                  }
                },
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                label: const Text('Quét mã'),
              ),
              OutlinedButton.icon(
                onPressed: p.archived
                    ? null
                    : () => widget.navigate('/receive?product=${p.id}'),
                icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
                label: const Text('Nhập kho'),
              ),
              OutlinedButton.icon(
                onPressed: p.archived ? null : () => widget.navigate('/sales'),
                icon: const Icon(Icons.outbox_outlined, size: 18),
                label: const Text('Xuất kho'),
              ),
              FilledButton.icon(
                onPressed: p.archived
                    ? null
                    : () => widget.navigate('/assemblies'),
                icon: const Icon(Icons.spa_outlined, size: 18),
                label: const Text('Dùng để cắm hoa'),
              ),
              if (p.isSerialized && widget.services.printUnits != null)
                OutlinedButton.icon(
                  onPressed: !units.any((u) => u.isAvailable)
                      ? null
                      : () => widget.services.printUnits!(
                          context,
                          units.where((u) => u.isAvailable).toList(),
                        ),
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: const Text('In tem trong kho'),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < 3; i++)
                          ChoiceChip(
                            label: Text(
                              ['Danh sách UID', 'Thống kê', 'Lịch sử'][i],
                            ),
                            selected: _tab == i,
                            onSelected: (_) => setState(() => _tab = i),
                            showCheckmark: false,
                          ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
                if (_tab == 0) ...[
                  if (p.isSerialized) ...[
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        decoration: const InputDecoration(
                          hintText: 'Tìm UID, vị trí hoặc lô nhập…',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                      ),
                    ),
                    UnitRows(
                      controller: c,
                      units: units
                          .where(
                            (u) => '${u.code} ${u.location} ${u.batchId}'
                                .toLowerCase()
                                .contains(_query.toLowerCase()),
                          )
                          .toList(),
                      navigate: widget.navigate,
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const InfoNotice(
                            message: 'Vật tư này được quản lý theo số lượng. Không sinh UID cho từng phần nhỏ.',
                          ),
                          const SizedBox(height: 20),
                          _DetailNumber(
                            'Tồn dự kiến',
                            '${formatNumber(s.projected)} ${p.unit.toLowerCase()}',
                          ),
                        ],
                      ),
                    ),
                ] else if (_tab == 1)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Wrap(
                      spacing: 32,
                      runSpacing: 22,
                      children: [
                        _DetailNumber(
                          'Trong kho (dự kiến)',
                          formatNumber(s.projected),
                        ),
                        _DetailNumber('Đang cắm', formatNumber(s.reserved)),
                        _DetailNumber(
                          'Thuộc thành phẩm',
                          formatNumber(s.assembled),
                        ),
                        _DetailNumber(
                          'Đã bán',
                          formatNumber(
                            units.where((u) => u.status == 'sold').length,
                          ),
                        ),
                        _DetailNumber(
                          'Tồn xác nhận',
                          formatNumber(s.confirmed),
                        ),
                        _DetailNumber(
                          'Ngưỡng cảnh báo',
                          formatNumber(p.lowStock),
                        ),
                      ],
                    ),
                  )
                else
                  ...c.events
                      .where(
                        (e) => e.changes.any(
                          (x) =>
                              x.data['productId'] == p.id ||
                              (x.collection == 'products' && x.id == p.id),
                        ),
                      )
                      .map(
                        (e) => EventTile(
                          event: e,
                          onTap: () => showEventDetail(context, e),
                        ),
                      ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailNumber extends StatelessWidget {
  const _DetailNumber(this.label, this.value, {this.color = AppColors.green});
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      const SizedBox(height: 5),
      Text(
        value,
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    ],
  );
}

class UnitsPage extends StatefulWidget {
  const UnitsPage({
    super.key,
    required this.controller,
    required this.navigate,
    required this.services,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  final UiServices services;
  @override
  State<UnitsPage> createState() => _UnitsPageState();
}

class _UnitsPageState extends State<UnitsPage> {
  String _query = '', _status = 'all';
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final units = c.units
        .where(
          (u) =>
              (_status == 'all' || u.status == _status) &&
              '${u.code} ${c.productById(u.productId)?.name ?? ''} ${u.location}'
                  .toLowerCase()
                  .contains(_query.toLowerCase()),
        )
        .toList();
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: 'Từng đơn vị sản phẩm',
            subtitle: 'Mỗi cành hoa, bình hoa có một ID riêng trong toàn bộ vòng đời.',
            actions: [
              if (widget.services.printUnits != null)
                OutlinedButton.icon(
                  onPressed: units.isEmpty
                      ? null
                      : () => widget.services.printUnits!(context, units),
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: const Text('In tem danh sách'),
                ),
            ],
          ),
          const SizedBox(height: 22),
          Panel(
            child: Column(
              children: [
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'Tìm UID, tên sản phẩm hoặc vị trí…',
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
                        [
                              'all',
                              'available',
                              'reserved',
                              'assembled',
                              'sold',
                              'damaged',
                              'disposed',
                            ]
                            .map(
                              (v) => ChoiceChip(
                                label: Text(
                                  v == 'all' ? 'Tất cả' : uiUnitStatusLabel(v),
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: _status == v,
                                onSelected: (_) => setState(() => _status = v),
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
            padding: EdgeInsets.zero,
            child: UnitRows(
              controller: c,
              units: units,
              navigate: widget.navigate,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${units.length} đơn vị',
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class UnitRows extends StatelessWidget {
  const UnitRows({
    super.key,
    required this.controller,
    required this.units,
    required this.navigate,
  });
  final InventoryController controller;
  final List<StockUnit> units;
  final void Function(String) navigate;
  @override
  Widget build(BuildContext context) {
    if (units.isEmpty) {
      return const EmptyState(
        title: 'Chưa có đơn vị phù hợp',
        message: 'Nhập hàng để tạo các UID mới, hoặc thay bộ lọc.',
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 650) {
          return Column(
            children: units
                .map(
                  (u) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 7,
                    ),
                    leading: const Icon(
                      Icons.qr_code_2_rounded,
                      color: AppColors.green,
                    ),
                    title: Text(
                      u.code,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${controller.productById(u.productId)?.name ?? ''}\n${u.location.isEmpty ? 'Chưa có vị trí' : u.location}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 122),
                      child: StatusPill.unit(u.status),
                    ),
                    onTap: () => navigate('/units/${u.id}'),
                  ),
                )
                .toList(),
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth - 2),
            child: DataTable(
              showCheckboxColumn: false,
              columns: const [
                DataColumn(label: Text('UID / Mã tem')),
                DataColumn(label: Text('Sản phẩm')),
                DataColumn(label: Text('Trạng thái')),
                DataColumn(label: Text('Ngày nhập')),
                DataColumn(label: Text('Vị trí')),
                DataColumn(label: Text('Giá vốn'), numeric: true),
              ],
              rows: units
                  .map(
                    (u) => DataRow(
                      onSelectChanged: (_) => navigate('/units/${u.id}'),
                      cells: [
                        DataCell(
                          Text(
                            u.code,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            controller.productById(u.productId)?.name ??
                                u.productId,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        DataCell(StatusPill.unit(u.status)),
                        DataCell(
                          Text(
                            shortDate(u.receivedAt),
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                        DataCell(
                          Text(
                            u.location.isEmpty ? '—' : u.location,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                        DataCell(
                          Text(
                            money(u.cost),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(),
            ),
          ),
        );
      },
    );
  }
}

class UnitDetailPage extends StatelessWidget {
  const UnitDetailPage({
    super.key,
    required this.controller,
    required this.unitId,
    required this.navigate,
    required this.services,
  });
  final InventoryController controller;
  final String unitId;
  final void Function(String) navigate;
  final UiServices services;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final unit = c.units.where((u) => u.id == unitId).firstOrNull;
    if (unit == null) {
      return const EmptyState(
        title: 'Không tìm thấy UID',
        message: 'Đồng bộ dữ liệu và thử quét lại mã.',
      );
    }
    final product = c.productById(unit.productId);
    final events = c.events.where((e) => e.unitIds.contains(unit.id)).toList();
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: 'Chi tiết đơn vị',
            subtitle: 'Một ID duy nhất cho sản phẩm thực tế.',
            onBack: () => navigate('/units'),
            actions: [
              if (services.printUnits != null)
                OutlinedButton.icon(
                  onPressed: () => services.printUnits!(context, [unit]),
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: const Text('In lại tem'),
                ),
            ],
          ),
          const SizedBox(height: 22),
          Panel(
            child: LayoutBuilder(
              builder: (context, box) {
                final qr = Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    QrImageView(
                      data: unit.id,
                      size: 150,
                      backgroundColor: Colors.white,
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      unit.code,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                );
                final detail = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product?.name ?? 'Sản phẩm',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'SKU: ${product?.sku ?? ''}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    StatusPill.unit(unit.status),
                    const SizedBox(height: 14),
                    SelectableText(
                      'ID: ${unit.id}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: unit.id));
                        showFeedback(context, 'Đã sao chép ID.');
                      },
                      icon: const Icon(Icons.copy_outlined, size: 15),
                      label: const Text('Sao chép ID'),
                    ),
                  ],
                );
                return box.maxWidth < 500
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(child: qr),
                          const SizedBox(height: 18),
                          detail,
                        ],
                      )
                    : Row(
                        children: [
                          qr,
                          const SizedBox(width: 28),
                          Expanded(child: detail),
                          if (product != null)
                            ProductArt(
                              name: product.name,
                              category: product.category,
                              size: 110,
                              imageBytes: c.imageBytes(product.imageId),
                            ),
                        ],
                      );
              },
            ),
          ),
          const SizedBox(height: 18),
          Panel(
            child: Column(
              children: [
                _InfoRow(
                  'Ngày nhập',
                  shortDate(unit.receivedAt, time: true),
                  Icons.calendar_today_outlined,
                ),
                _InfoRow(
                  'Lô nhập',
                  unit.batchId.isEmpty ? 'Chưa ghi nhận' : unit.batchId,
                  Icons.layers_outlined,
                ),
                _InfoRow('Giá vốn', money(unit.cost), Icons.payments_outlined),
                _InfoRow(
                  'Vị trí',
                  unit.location.isEmpty ? 'Chưa có vị trí' : unit.location,
                  Icons.location_on_outlined,
                ),
                if (unit.assemblyId != null)
                  _InfoRow(
                    'Phiếu cắm hoa',
                    c.assemblies
                            .where((a) => a.id == unit.assemblyId)
                            .firstOrNull
                            ?.name ??
                        unit.assemblyId!,
                    Icons.spa_outlined,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: unit.isAvailable
                    ? () => navigate(
                        '/sales?unit=${Uri.encodeComponent(unit.code)}',
                      )
                    : null,
                icon: const Icon(Icons.outbox_outlined, size: 18),
                label: const Text('Xuất kho / Bán'),
              ),
              OutlinedButton.icon(
                onPressed: unit.isAvailable
                    ? () => _useForAssembly(context, c, unit)
                    : null,
                icon: const Icon(Icons.spa_outlined, size: 18),
                label: const Text('Dùng để cắm'),
              ),
              OutlinedButton.icon(
                onPressed: unit.isAvailable
                    ? () => _move(context, c, unit)
                    : null,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Đổi vị trí'),
              ),
              if (unit.assemblyId != null)
                OutlinedButton.icon(
                  onPressed: () => navigate('/assemblies/${unit.assemblyId}'),
                  icon: const Icon(Icons.spa_outlined, size: 18),
                  label: const Text('Xem bình hoa'),
                ),
              OutlinedButton.icon(
                onPressed: unit.isAvailable
                    ? () => _damage(context, c, unit)
                    : null,
                icon: const Icon(Icons.broken_image_outlined, size: 18),
                label: const Text('Báo hư hỏng'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeading(title: 'Lịch sử vòng đời'),
                const SizedBox(height: 14),
                if (events.isEmpty)
                  const Text(
                    'Chưa có giao dịch của đơn vị này trên thiết bị.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ...events.map(
                  (e) => EventTile(
                    event: e,
                    onTap: () => showEventDetail(context, e),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _useForAssembly(
    BuildContext context,
    InventoryController c,
    StockUnit unit,
  ) async {
    final drafts = c.assemblies.where((a) => a.isEditable).toList();
    var target = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Giữ UID cho phiếu cắm'),
        content: SizedBox(
          width: 430,
          child: drafts.isEmpty
              ? const Text(
                  'Chưa có phiếu cắm đang làm. Tạo phiếu mới để giữ riêng đơn vị này.',
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: drafts.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, index) {
                      final a = drafts[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.spa_outlined,
                          color: AppColors.green,
                        ),
                        title: Text(a.name),
                        subtitle: Text('${a.unitIds.length} UID đã giữ'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.pop(context, a.id),
                      );
                    },
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, '__new__'),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Tạo phiếu cắm mới'),
          ),
        ],
      ),
    );
    if (target == null || !context.mounted) return;
    try {
      if (target == '__new__') {
        final name = await askText(
          context,
          title: 'Tạo phiếu cắm',
          label: 'Tên bình hoa',
        );
        if (name == null || !context.mounted) return;
        target = await c.createAssembly(name: name);
      }
      await c.reserveUnits(assemblyId: target, unitIds: [unit.id]);
      if (context.mounted) navigate('/assemblies/$target');
    } catch (error) {
      if (context.mounted) showFeedback(context, error.toString(), error: true);
    }
  }

  Future<void> _move(
    BuildContext context,
    InventoryController c,
    StockUnit unit,
  ) async {
    final value = await askText(
      context,
      title: 'Điều chuyển vị trí',
      label: 'Vị trí mới',
      initial: unit.location,
    );
    if (value != null) {
      try {
        await c.moveUnit(unitId: unit.id, location: value);
        if (context.mounted) showFeedback(context, 'Đã lưu vị trí mới.');
      } catch (e) {
        if (context.mounted) showFeedback(context, e.toString(), error: true);
      }
    }
  }

  Future<void> _damage(
    BuildContext context,
    InventoryController c,
    StockUnit unit,
  ) async {
    final value = await askText(
      context,
      title: 'Ghi nhận hư hỏng',
      label: 'Lý do',
      hint: 'Ví dụ: gãy cành, vỡ bình',
    );
    if (value != null) {
      try {
        await c.markDamaged(unitId: unit.id, reason: value);
        if (context.mounted) showFeedback(context, 'Đã ghi nhận hư hỏng.');
      } catch (e) {
        if (context.mounted) showFeedback(context, e.toString(), error: true);
      }
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, this.icon);
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.muted),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? hint,
}) async {
  final controller = TextEditingController(text: initial);
  final form = GlobalKey<FormState>();
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 400,
        child: Form(
          key: form,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            validator: (v) => v == null || v.trim().isEmpty
                ? 'Vui lòng nhập thông tin'
                : null,
            decoration: InputDecoration(labelText: label, hintText: hint),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, controller.text.trim());
            }
          },
          child: const Text('Xác nhận'),
        ),
      ],
    ),
  );
  // Let the dialog route dispose its fields before disposing the controller.
  Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
  return value;
}
