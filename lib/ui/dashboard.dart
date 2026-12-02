import 'package:material_ui/material_ui.dart';

import '../application/inventory_controller.dart';
import 'components.dart';
import 'event_widgets.dart';
import 'theme.dart';
import 'app.dart' show SyncBadge;

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.controller,
    required this.navigate,
    required this.onScan,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  final VoidCallback onScan;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final c = controller;
      final mobile = box.maxWidth < 600;
      final products = c.products.where((p) => !p.archived).toList();
      final low = products
          .where((p) => c.stockFor(p.id).projected <= p.lowStock)
          .toList();
      final ready = c.units.where((u) => u.status == 'available').length;
      final completed = c.assemblies
          .where((a) => a.status == 'completed')
          .length;
      return SingleChildScrollView(
        padding: EdgeInsets.all(mobile ? 16 : 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeading(
              title: 'Tổng quan kho hoa',
              subtitle:
                  'Mỗi sản phẩm rõ nguồn gốc. Mỗi thay đổi đều được ghi lại.',
              actions: mobile
                  ? []
                  : [
                      OutlinedButton.icon(
                        onPressed: () => navigate('/assemblies'),
                        icon: const Icon(Icons.spa_outlined, size: 18),
                        label: const Text('Cắm hoa'),
                      ),
                      FilledButton.icon(
                        onPressed: () => navigate('/receive'),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Nhập hàng'),
                      ),
                    ],
            ),
            const SizedBox(height: 22),
            if (mobile) ...[
              SyncBadge(controller: c),
              const SizedBox(height: 18),
              Row(
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _QuickAction(
                        label: [
                          'Quét mã',
                          'Nhập kho',
                          'Xuất kho',
                          'Cắm hoa',
                        ][i],
                        icon: [
                          Icons.qr_code_scanner_rounded,
                          Icons.move_to_inbox_outlined,
                          Icons.outbox_outlined,
                          Icons.spa_outlined,
                        ][i],
                        color: i == 3 ? AppColors.purple : AppColors.green,
                        background: i == 3
                            ? AppColors.blush
                            : AppColors.greenLight,
                        onTap: [
                          onScan,
                          () => navigate('/receive'),
                          () => navigate('/sales'),
                          () => navigate('/assemblies'),
                        ][i],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 20),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final count = constraints.maxWidth < 650 ? 2 : 5;
                final width = (constraints.maxWidth - (count - 1) * 12) / count;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: width,
                      child: KpiCard(
                        label: 'Chủng loại sản phẩm',
                        value: formatNumber(products.length),
                        icon: Icons.local_florist_outlined,
                        onTap: () => navigate('/products'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: KpiCard(
                        label: 'Đơn vị đã định danh',
                        value: formatNumber(c.units.length),
                        icon: Icons.qr_code_2_rounded,
                        onTap: () => navigate('/units'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: KpiCard(
                        label: 'UID khả dụng dự kiến',
                        value: formatNumber(ready),
                        icon: Icons.inventory_2_outlined,
                        onTap: () => navigate('/units'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: KpiCard(
                        label: 'Giao dịch chờ đồng bộ',
                        value: formatNumber(c.pendingCount + c.conflictCount),
                        icon: Icons.cloud_upload_outlined,
                        color: AppColors.amber,
                        background: AppColors.amberLight,
                        onTap: () => navigate('/sync'),
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: KpiCard(
                        label: 'Bình hoa đã hoàn thành',
                        value: formatNumber(completed),
                        icon: Icons.spa_outlined,
                        background: AppColors.blush,
                        color: AppColors.purple,
                        onTap: () => navigate('/assemblies'),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (c.conflictCount > 0) ...[
              const SizedBox(height: 18),
              InfoNotice(
                title: 'Có ${c.conflictCount} giao dịch cần kiểm tra',
                message:
                    'Đối soát trước khi tiếp tục xuất các mã hàng liên quan.',
                error: true,
                action: TextButton(
                  onPressed: () => navigate('/sync'),
                  child: const Text('Mở đối soát'),
                ),
              ),
            ],
            if (!c.isDemo && !c.settings.isConfigured) ...[
              const SizedBox(height: 18),
              InfoNotice(
                title: 'Kết nối dữ liệu chung',
                message: 'Thêm đường dẫn Google Apps Script và mã thiết bị để PC, Android dùng cùng kho. Dữ liệu hiện lưu trên máy này.',
                warning: true,
                action: TextButton(
                  onPressed: () => navigate('/settings'),
                  child: const Text('Thiết lập đồng bộ'),
                ),
              ),
            ],
            const SizedBox(height: 24),
            if (products.isEmpty)
              Panel(
                child: EmptyState(
                  title: 'Bắt đầu với những sản phẩm đầu tiên',
                  message: 'Tạo mã chủng loại, nhập số lượng thực tế và in tem riêng cho từng cành hoa, bình hoa.',
                  icon: Icons.local_florist_outlined,
                  action: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: () => navigate('/products'),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Thêm sản phẩm'),
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          await c.loadDemo();
                        },
                        child: const Text('Khám phá kho mẫu'),
                      ),
                    ],
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 950;
                  final table = Panel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
                          child: SectionHeading(
                            title: 'Tồn kho theo sản phẩm',
                            subtitle: 'Số đã xác nhận và biến động đang chờ',
                            action: TextButton.icon(
                              onPressed: () => navigate('/products'),
                              iconAlignment: IconAlignment.end,
                              icon: const Icon(
                                Icons.arrow_forward_rounded,
                                size: 15,
                              ),
                              label: const Text('Xem tất cả'),
                            ),
                          ),
                        ),
                        if (mobile)
                          ...products.take(5).map((p) {
                            final stock = c.stockFor(p.id);
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              leading: ProductArt(
                                name: p.name,
                                category: p.category,
                                imageBytes: c.imageBytes(p.imageId),
                              ),
                              title: Text(
                                p.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${p.sku} · ${p.unit}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatNumber(stock.confirmed),
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.green,
                                    ),
                                  ),
                                  if (stock.pending != 0)
                                    Text(
                                      '${stock.pending > 0 ? '+' : ''}${formatNumber(stock.pending)} chờ',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: AppColors.amber,
                                      ),
                                    ),
                                ],
                              ),
                              onTap: () => navigate('/products/${p.id}'),
                            );
                          })
                        else
                          LayoutBuilder(
                            builder: (context, tableBox) => SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minWidth: tableBox.maxWidth,
                                ),
                                child: DataTable(
                                  showCheckboxColumn: false,
                                  columns: const [
                                    DataColumn(label: Text('Sản phẩm')),
                                    DataColumn(label: Text('SKU')),
                                    DataColumn(
                                      label: Text('Xác nhận'),
                                      numeric: true,
                                    ),
                                    DataColumn(
                                      label: Text('Chờ'),
                                      numeric: true,
                                    ),
                                    DataColumn(
                                      label: Text('Dự kiến'),
                                      numeric: true,
                                    ),
                                  ],
                                  rows: products.take(6).map((p) {
                                    final stock = c.stockFor(p.id);
                                    return DataRow(
                                      onSelectChanged: (_) =>
                                          navigate('/products/${p.id}'),
                                      cells: [
                                        DataCell(
                                          Row(
                                            children: [
                                              ProductArt(
                                                name: p.name,
                                                category: p.category,
                                                size: 38,
                                                imageBytes: c.imageBytes(
                                                  p.imageId,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    p.name,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                  Text(
                                                    p.unit,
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
                                        DataCell(
                                          Text(
                                            p.sku,
                                            style: const TextStyle(
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            formatNumber(stock.confirmed),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.green,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            stock.pending == 0
                                                ? '—'
                                                : '${stock.pending > 0 ? '+' : ''}${formatNumber(stock.pending)}',
                                            style: TextStyle(
                                              color: stock.pending == 0
                                                  ? AppColors.muted
                                                  : AppColors.amber,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            formatNumber(stock.projected),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                      ],
                    ),
                  );
                  final side = Column(
                    children: [
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SectionHeading(
                              title: 'Giao dịch gần đây',
                              action: IconButton(
                                onPressed: () => navigate('/transactions'),
                                icon: const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 17,
                                ),
                                tooltip: 'Tất cả giao dịch',
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (c.events.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Text(
                                  'Chưa có giao dịch.',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ...c.events
                                .take(4)
                                .map(
                                  (e) => EventTile(
                                    event: e,
                                    compact: true,
                                    onTap: () => showEventDetail(context, e),
                                  ),
                                ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeading(title: 'Trạng thái đồng bộ'),
                            const SizedBox(height: 14),
                            SyncBadge(controller: c),
                            const SizedBox(height: 12),
                            Text(
                              'Lần cập nhật: ${shortDate(c.lastSync, time: true)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: c.isSyncing
                                    ? null
                                    : () => c.syncNow(),
                                icon: const Icon(Icons.sync_rounded, size: 17),
                                label: const Text('Đồng bộ ngay'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: table),
                        const SizedBox(width: 20),
                        Expanded(flex: 3, child: side),
                      ],
                    );
                  }
                  return Column(
                    children: [table, const SizedBox(height: 20), side],
                  );
                },
              ),
            if (low.isNotEmpty) ...[
              const SizedBox(height: 22),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeading(
                      title: 'Cần bổ sung hàng',
                      subtitle:
                          '${low.length} chủng loại đang bằng hoặc dưới ngưỡng cảnh báo',
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: low
                          .take(6)
                          .map(
                            (p) => ActionChip(
                              avatar: const Icon(
                                Icons.warning_amber_rounded,
                                size: 16,
                                color: AppColors.amber,
                              ),
                              label: Text(
                                '${p.name} · ${formatNumber(c.stockFor(p.id).projected)} ${p.unit.toLowerCase()}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              onPressed: () =>
                                  navigate('/receive?product=${p.id}'),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
        ),
      );
    },
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.background,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color, background;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: background,
    borderRadius: BorderRadius.circular(11),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 3),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
