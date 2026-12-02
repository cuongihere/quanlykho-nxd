import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../application/inventory_controller.dart';
import '../domain/models.dart';
import 'components.dart';
import 'operations.dart' show chooseQuantityLine;
import 'products.dart' show askText;
import 'scanner.dart';
import 'services.dart';
import 'theme.dart';

class AssembliesPage extends StatefulWidget {
  const AssembliesPage({
    super.key,
    required this.controller,
    required this.navigate,
    required this.services,
    this.openNew = false,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  final UiServices services;
  final bool openNew;
  @override
  State<AssembliesPage> createState() => _AssembliesPageState();
}

class _AssembliesPageState extends State<AssembliesPage> {
  String _filter = 'all';
  @override
  void initState() {
    super.initState();
    if (widget.openNew) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final id = await showAssemblyEditor(
          context,
          widget.controller,
          widget.services,
        );
        if (mounted) {
          widget.navigate(id == null ? '/assemblies' : '/assemblies/$id');
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final rows = c.assemblies
        .where(
          (a) =>
              _filter == 'all' ||
              (_filter == 'active' && a.isEditable) ||
              a.status == _filter,
        )
        .toList();
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: 'Cắm hoa & thành phẩm',
            subtitle: 'Từ nguyên liệu riêng lẻ đến một bình hoa có mã riêng.',
            actions: [
              OutlinedButton.icon(
                onPressed: () => widget.navigate('/templates'),
                icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 17),
                label: const Text('Theo mẫu'),
              ),
              FilledButton.icon(
                key: const ValueKey('new-assembly'),
                onPressed: () async {
                  final id = await showAssemblyEditor(
                    context,
                    c,
                    widget.services,
                  );
                  if (id != null) widget.navigate('/assemblies/$id');
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Tạo bình hoa'),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                const {
                      'all': 'Tất cả',
                      'active': 'Đang thực hiện',
                      'completed': 'Hoàn thành',
                      'dismantled': 'Đã tháo bình',
                    }.entries
                    .map(
                      (e) => ChoiceChip(
                        label: Text(e.value),
                        selected: _filter == e.key,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _filter = e.key),
                      ),
                    )
                    .toList(),
          ),
          const SizedBox(height: 18),
          if (rows.isEmpty)
            Panel(
              child: EmptyState(
                title: 'Chưa có phiếu cắm hoa',
                message: 'Tạo bình tự do, quét nguyên liệu thực tế hoặc chọn một mẫu để bắt đầu.',
                icon: Icons.spa_outlined,
                action: FilledButton(
                  onPressed: () async {
                    final id = await showAssemblyEditor(
                      context,
                      c,
                      widget.services,
                    );
                    if (id != null) widget.navigate('/assemblies/$id');
                  },
                  child: const Text('Tạo bình hoa đầu tiên'),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 1100
                    ? 3
                    : box.maxWidth >= 660
                    ? 2
                    : 1;
                return Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: rows.map((a) {
                    final cost = c.assemblyCost(a);
                    return SizedBox(
                      width: (box.maxWidth - (columns - 1) * 16) / columns,
                      child: Material(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: AppColors.line),
                        ),
                        child: InkWell(
                          onTap: () => widget.navigate('/assemblies/${a.id}'),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    ProductArt(
                                      name: a.name,
                                      category: 'Thành phẩm',
                                      size: 76,
                                      imageBytes: c.imageBytes(a.imageId),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            a.name,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          _assemblyPill(a.status),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  '${a.unitIds.length} UID nguyên liệu · ${a.quantityLines.length} loại vật tư',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Divider(),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Giá vốn',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          money(cost),
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: cost == null
                                                ? AppColors.amber
                                                : AppColors.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        const Text(
                                          'Giá bán',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          money(a.salePrice),
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.green,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }
}

Widget _assemblyPill(String status) => StatusPill(
  assemblyStatusLabel(status),
  color: status == 'completed'
      ? AppColors.green
      : status == 'dismantled'
      ? AppColors.muted
      : AppColors.amber,
  background: status == 'completed'
      ? AppColors.greenLight
      : status == 'dismantled'
      ? const Color(0xFFEDF0EE)
      : AppColors.amberLight,
);

Future<String?> showAssemblyEditor(
  BuildContext context,
  InventoryController controller,
  UiServices services, {
  FlowerAssembly? assembly,
}) => showDialog<String>(
  context: context,
  builder: (_) => _AssemblyEditor(
    controller: controller,
    services: services,
    assembly: assembly,
  ),
);

class _AssemblyEditor extends StatefulWidget {
  const _AssemblyEditor({
    required this.controller,
    required this.services,
    this.assembly,
  });
  final InventoryController controller;
  final UiServices services;
  final FlowerAssembly? assembly;
  @override
  State<_AssemblyEditor> createState() => _AssemblyEditorState();
}

class _AssemblyEditorState extends State<_AssemblyEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _labor, _sale;
  String? _productId;
  Uint8List? _photo;
  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.assembly?.name ?? '');
    _labor = TextEditingController(
      text: (widget.assembly?.laborCost ?? 0).toString(),
    );
    _sale = TextEditingController(
      text: (widget.assembly?.salePrice ?? 0).toString(),
    );
    _productId = widget.assembly?.productId;
  }

  @override
  void dispose() {
    _name.dispose();
    _labor.dispose();
    _sale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = widget.controller.products
        .where(
          (p) =>
              p.isSerialized &&
              (p.category == 'Thành phẩm' || p.id == _productId),
        )
        .toList();
    return AlertDialog(
      title: Text(
        widget.assembly == null ? 'Tạo bình hoa mới' : 'Thông tin bình hoa',
      ),
      content: SizedBox(
        width: 550,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Tên bình hoa *',
                    hintText: 'Bình hoa hồng mix',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Nhập tên thành phẩm'
                      : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _productId ?? '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Chủng loại thành phẩm',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Tạo SKU mới khi hoàn thành'),
                    ),
                    ...products.map(
                      (p) => DropdownMenuItem(
                        value: p.id,
                        child: Text(
                          '${p.sku} · ${p.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: widget.assembly == null
                      ? (v) => setState(() => _productId = v == '' ? null : v)
                      : null,
                ),
                const SizedBox(height: 16),
                FormColumns(
                  children: [
                    TextFormField(
                      controller: _labor,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Công cắm (VND)',
                      ),
                      validator: _moneyValidation,
                    ),
                    TextFormField(
                      controller: _sale,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Giá bán (VND)',
                      ),
                      validator: _moneyValidation,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    ProductArt(
                      name: _name.text,
                      category: 'Thành phẩm',
                      size: 80,
                      imageBytes:
                          _photo ??
                          widget.controller.imageBytes(
                            widget.assembly?.imageId,
                          ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ảnh thành phẩm',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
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
                const SizedBox(height: 18),
                const InfoNotice(
                  message: 'Tạo phiếu trước, sau đó quét đúng từng UID lấy ra cắm. Nguyên liệu sẽ được giữ riêng cho phiếu này.',
                ),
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
          label: widget.assembly == null ? 'Tạo phiếu cắm' : 'Lưu thông tin',
          icon: Icons.save_outlined,
          onPressed: () async {
            if (!_form.currentState!.validate()) return;
            String id;
            if (widget.assembly == null) {
              id = await widget.controller.createAssembly(
                name: _name.text.trim(),
                productId: _productId,
                laborCost: int.parse(_labor.text),
                salePrice: int.parse(_sale.text),
              );
            } else {
              id = widget.assembly!.id;
              await widget.controller.updateAssembly(
                widget.assembly!.copyWith(
                  name: _name.text.trim(),
                  laborCost: int.parse(_labor.text),
                  salePrice: int.parse(_sale.text),
                ),
              );
            }
            if (_photo != null) {
              await widget.controller.attachAssemblyImage(
                assemblyId: id,
                bytes: _photo!,
                mimeType: 'image/jpeg',
              );
            }
            if (context.mounted) Navigator.pop(context, id);
          },
        ),
      ],
    );
  }

  String? _moneyValidation(String? v) =>
      int.tryParse(v ?? '') == null || int.parse(v!) < 0
      ? 'Nhập số tiền không âm'
      : null;
}

class AssemblyDetailPage extends StatefulWidget {
  const AssemblyDetailPage({
    super.key,
    required this.controller,
    required this.assemblyId,
    required this.navigate,
    required this.services,
  });
  final InventoryController controller;
  final String assemblyId;
  final void Function(String) navigate;
  final UiServices services;
  @override
  State<AssemblyDetailPage> createState() => _AssemblyDetailPageState();
}

class _AssemblyDetailPageState extends State<AssemblyDetailPage> {
  final _scan = TextEditingController();
  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  Future<void> _reserve(String raw) async {
    final c = widget.controller;
    final unit = c.unitByCode(raw);
    if (unit == null) {
      showFeedback(
        context,
        'Không tìm thấy UID. Vật tư số lượng thêm bằng nút riêng.',
        error: true,
      );
      return;
    }
    try {
      await c.reserveUnits(assemblyId: widget.assemblyId, unitIds: [unit.id]);
      _scan.clear();
      if (mounted) showFeedback(context, 'Đã lấy ${unit.code} cho phiếu cắm.');
    } catch (e) {
      if (mounted) showFeedback(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final a = c.assemblyById(widget.assemblyId);
    if (a == null) {
      return const EmptyState(
        title: 'Không tìm thấy phiếu cắm',
        message: 'Đồng bộ lại dữ liệu hoặc mở một phiếu từ danh sách.',
      );
    }
    final units = a.unitIds.map(c.unitById).whereType<StockUnit>().toList();
    final cost = c.assemblyCost(a);
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: a.name,
            subtitle: 'Phiếu cắm hoa · Thành phần thực tế theo từng UID',
            onBack: () => widget.navigate('/assemblies'),
            actions: [
              if (a.isEditable)
                OutlinedButton.icon(
                  onPressed: () => showAssemblyEditor(
                    context,
                    c,
                    widget.services,
                    assembly: a,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Chỉnh sửa'),
                ),
              if (a.outputUnitId != null)
                OutlinedButton.icon(
                  onPressed: () => widget.navigate('/units/${a.outputUnitId}'),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                  label: const Text('Xem mã thành phẩm'),
                ),
            ],
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 900;
              final main = Column(
                children: [
                  Panel(
                    child: Row(
                      children: [
                        ProductArt(
                          name: a.name,
                          category: 'Thành phẩm',
                          size: 96,
                          imageBytes: c.imageBytes(a.imageId),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _assemblyPill(a.status),
                              const SizedBox(height: 10),
                              Text(
                                a.productId == null
                                    ? 'Tạo mã chủng loại khi hoàn thành'
                                    : 'SKU: ${c.productById(a.productId!)?.sku ?? ''}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${a.unitIds.length} UID đã lấy',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (a.isEditable &&
                                  widget.services.pickImage != null)
                                TextButton.icon(
                                  onPressed: () async {
                                    final bytes = await widget
                                        .services
                                        .pickImage!(context);
                                    if (bytes != null) {
                                      await c.attachAssemblyImage(
                                        assemblyId: a.id,
                                        bytes: bytes,
                                        mimeType: 'image/jpeg',
                                      );
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.add_a_photo_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('Ảnh thành phẩm'),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (a.templateLines.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Panel(
                      color: const Color(0xFFFAFCF8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeading(
                            title: 'Công thức mẫu tham khảo',
                            subtitle: 'Chọn đúng UID thực tế; có thể thêm bớt theo bình đang cắm.',
                          ),
                          const SizedBox(height: 10),
                          ...a.templateLines.map((line) {
                            final p = c.productById(line.productId);
                            final actual = p?.isSerialized == true
                                ? units
                                      .where(
                                        (u) => u.productId == line.productId,
                                      )
                                      .length
                                      .toDouble()
                                : a.quantityLines
                                      .where(
                                        (q) => q.productId == line.productId,
                                      )
                                      .fold<double>(
                                        0,
                                        (sum, q) => sum + q.quantity,
                                      );
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      p?.name ?? line.productId,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  Text(
                                    '${formatNumber(actual)} / ${formatNumber(line.quantity)} ${p?.unit.toLowerCase() ?? ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: actual >= line.quantity
                                          ? AppColors.green
                                          : AppColors.amber,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                  if (a.isEditable) ...[
                    const SizedBox(height: 16),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeading(title: 'Lấy nguyên liệu để cắm'),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _scan,
                                  onSubmitted: _reserve,
                                  decoration: InputDecoration(
                                    labelText: 'Quét hoặc nhập UID nguyên liệu',
                                    prefixIcon: const Icon(
                                      Icons.qr_code_2_rounded,
                                    ),
                                    suffixIcon: IconButton(
                                      onPressed: () => _reserve(_scan.text),
                                      icon: const Icon(Icons.add_rounded),
                                      tooltip: 'Lấy UID',
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: () async {
                                  final code = await scanCode(context);
                                  if (code != null && mounted) {
                                    await _reserve(code);
                                  }
                                },
                                icon: const Icon(Icons.qr_code_scanner_rounded),
                                tooltip: 'Quét camera',
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _pickUnits(context, c, a),
                                icon: const Icon(
                                  Icons.checklist_rounded,
                                  size: 17,
                                ),
                                label: const Text('Chọn UID'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final line = await chooseQuantityLine(
                                    context,
                                    c,
                                    quantityOnly: true,
                                  );
                                  if (line == null) return;
                                  final latest = c.assemblyById(a.id)!;
                                  if (latest.quantityLines.any(
                                    (q) => q.productId == line.productId,
                                  )) {
                                    if (context.mounted) {
                                      showFeedback(
                                        context,
                                        'Vật tư đã có trong phiếu. Xóa dòng cũ để sửa lượng.',
                                        error: true,
                                      );
                                    }
                                    return;
                                  }
                                  try {
                                    await c.updateAssembly(
                                      latest.copyWith(
                                        quantityLines: [
                                          ...latest.quantityLines,
                                          line,
                                        ],
                                      ),
                                    );
                                  } catch (e) {
                                    if (context.mounted) {
                                      showFeedback(
                                        context,
                                        e.toString(),
                                        error: true,
                                      );
                                    }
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
                          const SizedBox(height: 14),
                          const Text(
                            'Quét một UID hai lần sẽ bị chặn. Hàng đã lấy không còn khả dụng cho phiếu khác.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionHeading(title: 'Thành phần thực tế'),
                        const SizedBox(height: 14),
                        if (units.isEmpty && a.quantityLines.isEmpty)
                          const EmptyState(
                            title: 'Chưa lấy nguyên liệu',
                            message: 'Quét bình, từng cành hoa và phụ kiện để ghi lại thành phần thực tế.',
                            icon: Icons.spa_outlined,
                          ),
                        ...units.map((u) {
                          final p = c.productById(u.productId);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: ProductArt(
                              name: p?.name ?? '',
                              category: p?.category ?? '',
                              size: 38,
                              imageBytes: c.imageBytes(p?.imageId),
                            ),
                            title: Text(
                              p?.name ?? u.productId,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${u.code} · SL 1',
                              style: const TextStyle(fontSize: 10),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  money(u.cost),
                                  style: const TextStyle(fontSize: 11),
                                ),
                                if (a.isEditable)
                                  IconButton(
                                    onPressed: () async {
                                      try {
                                        await c.releaseUnits(
                                          assemblyId: a.id,
                                          unitIds: [u.id],
                                        );
                                        if (context.mounted) {
                                          showFeedback(
                                            context,
                                            'Đã trả ${u.code} về kho.',
                                          );
                                        }
                                      } catch (e) {
                                        if (context.mounted) {
                                          showFeedback(
                                            context,
                                            e.toString(),
                                            error: true,
                                          );
                                        }
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.undo_rounded,
                                      size: 17,
                                    ),
                                    tooltip: 'Trả nguyên liệu thừa',
                                  ),
                              ],
                            ),
                          );
                        }),
                        ...a.quantityLines.map((q) {
                          final p = c.productById(q.productId);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.category_outlined,
                              color: AppColors.green,
                            ),
                            title: Text(
                              p?.name ?? q.productId,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${formatNumber(q.quantity)} ${p?.unit.toLowerCase() ?? ''} · Trừ khi hoàn thành',
                              style: const TextStyle(fontSize: 10),
                            ),
                            trailing: a.isEditable
                                ? IconButton(
                                    onPressed: () async {
                                      try {
                                        await c.updateAssembly(
                                          a.copyWith(
                                            quantityLines: a.quantityLines
                                                .where(
                                                  (x) =>
                                                      x.productId !=
                                                      q.productId,
                                                )
                                                .toList(),
                                          ),
                                        );
                                      } catch (e) {
                                        if (context.mounted) {
                                          showFeedback(
                                            context,
                                            e.toString(),
                                            error: true,
                                          );
                                        }
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                    ),
                                    tooltip: 'Bỏ vật tư',
                                  )
                                : null,
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              );
              final summary = Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeading(title: 'Giá vốn thành phẩm'),
                    const SizedBox(height: 20),
                    _CostRow(
                      'Nguyên vật liệu',
                      money(cost == null ? null : cost - a.laborCost),
                    ),
                    const SizedBox(height: 13),
                    _CostRow('Công cắm', money(a.laborCost)),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 18),
                      child: Divider(),
                    ),
                    _CostRow('Tổng giá vốn', money(cost), strong: true),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.greenLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Giá bán',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.green,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            money(a.salePrice),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 24,
                              color: AppColors.green,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (cost == null) ...[
                      const SizedBox(height: 16),
                      const InfoNotice(
                        warning: true,
                        message: 'Có nguyên liệu chưa có giá vốn. Không dùng 0 để tính lợi nhuận.',
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (a.isEditable) ...[
                      SizedBox(
                        width: double.infinity,
                        child: AsyncActionButton(
                          label: 'Hoàn thành cắm hoa',
                          icon: Icons.check_circle_outline_rounded,
                          onPressed: a.unitIds.isEmpty
                              ? null
                              : () async {
                                  final ok = await confirmAction(
                                    context,
                                    title: 'Hoàn thành bình hoa?',
                                    message: 'Ghi nhận nguyên liệu thực tế, trừ vật tư theo số lượng và tạo UID thành phẩm trong một giao dịch.',
                                    confirmLabel: 'Hoàn thành',
                                  );
                                  if (!ok) return;
                                  final output = await c.completeAssembly(a.id);
                                  if (context.mounted) {
                                    showFeedback(
                                      context,
                                      'Đã tạo thành phẩm ${output.code}.',
                                    );
                                  }
                                },
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Phiếu và nguyên liệu đã lấy được lưu tự động.',
                        style: TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                    ],
                    if (a.unitIds.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _saveTemplate(context, c, a),
                            icon: const Icon(
                              Icons.bookmark_add_outlined,
                              size: 17,
                            ),
                            label: const Text('Lưu thành mẫu cắm'),
                          ),
                        ),
                      ),
                    if (a.status == 'completed')
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _dismantle(context, c, a),
                            icon: const Icon(Icons.undo_rounded, size: 17),
                            label: const Text('Tháo bình / thu hồi'),
                          ),
                        ),
                      ),
                  ],
                ),
              );
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: main),
                        const SizedBox(width: 22),
                        Expanded(flex: 3, child: summary),
                      ],
                    )
                  : Column(
                      children: [main, const SizedBox(height: 18), summary],
                    );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickUnits(
    BuildContext context,
    InventoryController c,
    FlowerAssembly a,
  ) async {
    final selected = <String>{};
    final available = c.units.where((u) => u.isAvailable).toList();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Chọn đúng nguyên liệu thực tế'),
          content: SizedBox(
            width: 480,
            height: 360,
            child: available.isEmpty
                ? const Center(child: Text('Chưa có UID khả dụng.'))
                : ListView.builder(
                    itemCount: available.length,
                    itemBuilder: (context, index) {
                      final u = available[index];
                      return CheckboxListTile(
                        value: selected.contains(u.id),
                        onChanged: (v) => setLocal(() {
                          if (v == true) {
                            selected.add(u.id);
                          } else {
                            selected.remove(u.id);
                          }
                        }),
                        title: Text(
                          u.code,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${c.productById(u.productId)?.name ?? ''} · ${u.location}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: selected.isEmpty
                  ? null
                  : () => Navigator.pop(context, selected.toList()),
              child: Text('Lấy ${selected.length} UID'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      try {
        await c.reserveUnits(assemblyId: a.id, unitIds: result);
      } catch (e) {
        if (context.mounted) showFeedback(context, e.toString(), error: true);
      }
    }
  }

  Future<void> _saveTemplate(
    BuildContext context,
    InventoryController c,
    FlowerAssembly a,
  ) async {
    final name = await askText(
      context,
      title: 'Lưu công thức thành mẫu',
      label: 'Tên mẫu',
      initial: a.name,
    );
    if (name == null) return;
    final counts = <String, double>{};
    for (final id in a.unitIds) {
      final u = c.unitById(id);
      if (u != null) counts[u.productId] = (counts[u.productId] ?? 0) + 1;
    }
    for (final line in a.quantityLines) {
      counts[line.productId] = (counts[line.productId] ?? 0) + line.quantity;
    }
    try {
      await c.saveTemplate(
        AssemblyTemplate(
          name: name,
          lines: counts.entries
              .map((e) => QuantityLine(productId: e.key, quantity: e.value))
              .toList(),
          laborCost: a.laborCost,
          salePrice: a.salePrice,
        ),
      );
      if (context.mounted) showFeedback(context, 'Đã lưu mẫu cắm.');
    } catch (e) {
      if (context.mounted) showFeedback(context, e.toString(), error: true);
    }
  }

  Future<void> _dismantle(
    BuildContext context,
    InventoryController c,
    FlowerAssembly a,
  ) async {
    final damaged = <String>{};
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Tháo bình và thu hồi'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chọn các UID hư hỏng. Các UID còn lại được trả về kho với mã cũ. Vật tư tiêu hao không tự hoàn lại.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  ...a.unitIds.map((id) {
                    final u = c.unitById(id)!;
                    return CheckboxListTile(
                      value: damaged.contains(id),
                      onChanged: (v) => setLocal(() {
                        if (v == true) {
                          damaged.add(id);
                        } else {
                          damaged.remove(id);
                        }
                      }),
                      title: Text(u.code, style: const TextStyle(fontSize: 12)),
                      subtitle: Text(
                        c.productById(u.productId)?.name ?? '',
                        style: const TextStyle(fontSize: 11),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Tháo bình'),
            ),
          ],
        ),
      ),
    );
    if (result == true) {
      try {
        await c.disassemble(assemblyId: a.id, damagedUnitIds: damaged.toList());
        if (context.mounted) {
          showFeedback(
            context,
            'Đã tháo bình và ghi nhận nguyên liệu thu hồi.',
          );
        }
      } catch (e) {
        if (context.mounted) showFeedback(context, e.toString(), error: true);
      }
    }
  }
}

class _CostRow extends StatelessWidget {
  const _CostRow(this.label, this.value, {this.strong = false});
  final String label, value;
  final bool strong;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: strong ? AppColors.ink : AppColors.muted,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: strong ? 16 : 12,
            fontWeight: FontWeight.w600,
            color: strong ? AppColors.green : AppColors.ink,
          ),
        ),
      ),
    ],
  );
}

class TemplatesPage extends StatelessWidget {
  const TemplatesPage({
    super.key,
    required this.controller,
    required this.navigate,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: 'Mẫu cắm hoa',
            subtitle: 'Công thức theo SKU; khi cắm vẫn quét các UID thực tế.',
            actions: [
              FilledButton.icon(
                onPressed: () => _edit(context, c),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Tạo mẫu'),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (c.templates.isEmpty)
            const Panel(
              child: EmptyState(
                title: 'Chưa lưu mẫu cắm',
                message: 'Tạo công thức mới hoặc chọn “Lưu thành mẫu cắm” từ một phiếu đã có nguyên liệu.',
                icon: Icons.auto_awesome_mosaic_outlined,
              ),
            ),
          ...c.templates.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeading(
                      title: t.name,
                      subtitle: '${t.lines.length} loại nguyên liệu',
                      action: IconButton(
                        onPressed: () => _edit(context, c, template: t),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        tooltip: 'Sửa mẫu',
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...t.lines.map((line) {
                      final p = c.productById(line.productId);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                p?.name ?? line.productId,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Text(
                              '${formatNumber(line.quantity)} ${p?.unit.toLowerCase() ?? ''}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 20,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Công cắm: ${money(t.laborCost)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                        Text(
                          'Giá bán: ${money(t.salePrice)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.green,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        AsyncActionButton(
                          label: 'Cắm theo mẫu',
                          icon: Icons.spa_outlined,
                          onPressed: () async {
                            final id = await c.createFromTemplate(t.id);
                            navigate('/assemblies/$id');
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    InventoryController c, {
    AssemblyTemplate? template,
  }) => showDialog<void>(
    context: context,
    builder: (_) => _TemplateDialog(controller: c, template: template),
  );
}

class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({required this.controller, this.template});
  final InventoryController controller;
  final AssemblyTemplate? template;
  @override
  State<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<_TemplateDialog> {
  late final TextEditingController _name, _labor, _price;
  late final List<QuantityLine> _lines;
  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.template?.name);
    _labor = TextEditingController(
      text: (widget.template?.laborCost ?? 0).toString(),
    );
    _price = TextEditingController(
      text: (widget.template?.salePrice ?? 0).toString(),
    );
    _lines = List.of(widget.template?.lines ?? []);
  }

  @override
  void dispose() {
    _name.dispose();
    _labor.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.template == null ? 'Tạo công thức mẫu' : 'Sửa công thức mẫu',
    ),
    content: SizedBox(
      width: 540,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Tên mẫu *'),
            ),
            const SizedBox(height: 16),
            FormColumns(
              children: [
                TextField(
                  controller: _labor,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Công cắm (VND)',
                  ),
                ),
                TextField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Giá bán (VND)'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ..._lines.map((l) {
              final p = widget.controller.productById(l.productId);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  p?.name ?? l.productId,
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text(
                  '${formatNumber(l.quantity)} ${p?.unit ?? ''}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: IconButton(
                  onPressed: () => setState(() => _lines.remove(l)),
                  icon: const Icon(Icons.close_rounded, size: 17),
                  tooltip: 'Bỏ nguyên liệu',
                ),
              );
            }),
            OutlinedButton.icon(
              onPressed: () async {
                final line = await chooseQuantityLine(
                  context,
                  widget.controller,
                );
                if (line != null) {
                  if (_lines.any((l) => l.productId == line.productId)) {
                    if (context.mounted) {
                      showFeedback(
                        context,
                        'Nguyên liệu đã có. Xóa dòng cũ để nhập định mức mới.',
                        error: true,
                      );
                    }
                    return;
                  }
                  setState(() => _lines.add(line));
                }
              },
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Thêm nguyên liệu'),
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
      AsyncActionButton(
        label: 'Lưu mẫu',
        icon: Icons.save_outlined,
        onPressed: () async {
          final labor = int.tryParse(_labor.text),
              price = int.tryParse(_price.text);
          if (labor == null || price == null || labor < 0 || price < 0) {
            throw const InventoryException(
              'Tiền công và giá bán phải là số không âm.',
            );
          }
          await widget.controller.saveTemplate(
            AssemblyTemplate(
              id: widget.template?.id ?? '',
              name: _name.text.trim(),
              lines: List.of(_lines),
              laborCost: labor,
              salePrice: price,
              revision: widget.template?.revision ?? 0,
            ),
          );
          if (context.mounted) Navigator.pop(context);
        },
      ),
    ],
  );
}
