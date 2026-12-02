import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import 'components.dart';
import 'theme.dart';

IconData eventIcon(String kind) {
  if (kind.contains('receive') || kind.contains('receipt')) {
    return Icons.move_to_inbox_outlined;
  }
  if (kind.contains('assembly')) return Icons.spa_outlined;
  if (kind.contains('sale')) return Icons.outbox_outlined;
  if (kind.contains('stocktake') || kind.contains('adjust')) {
    return Icons.fact_check_outlined;
  }
  return Icons.receipt_long_outlined;
}

class EventTile extends StatelessWidget {
  const EventTile({
    super.key,
    required this.event,
    this.onTap,
    this.compact = false,
  });
  final StockEvent event;
  final VoidCallback? onTap;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final isProblem = event.status == 'conflict';
    final color = isProblem
        ? AppColors.red
        : event.kind.contains('assembly')
        ? AppColors.purple
        : AppColors.green;
    return ListTile(
      contentPadding: EdgeInsets.symmetric(
        horizontal: compact ? 0 : 12,
        vertical: 5,
      ),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: isProblem
              ? AppColors.blush
              : event.kind.contains('assembly')
              ? AppColors.purpleLight
              : AppColors.greenLight,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(eventIcon(event.kind), color: color, size: 18),
      ),
      title: Text(
        event.label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          shortDate(event.createdAt, time: true),
          style: const TextStyle(fontSize: 10, color: AppColors.muted),
        ),
      ),
      trailing: compact
          ? Icon(Icons.chevron_right_rounded, size: 17, color: AppColors.muted)
          : eventStatus(event.status),
      onTap: onTap,
    );
  }
}

Widget eventStatus(String status) => switch (status) {
  'confirmed' => const StatusPill('Đã xác nhận', compact: true),
  'conflict' => const StatusPill(
    'Cần đối soát',
    color: AppColors.red,
    background: AppColors.blush,
    compact: true,
  ),
  'cancelled' => const StatusPill(
    'Đã hủy',
    color: AppColors.muted,
    background: Color(0xFFEDF0EE),
    compact: true,
  ),
  _ => const StatusPill(
    'Chờ đồng bộ',
    color: AppColors.amber,
    background: AppColors.amberLight,
    compact: true,
  ),
};

void showEventDetail(BuildContext context, StockEvent event) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(event.label),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              eventStatus(event.status),
              const SizedBox(height: 16),
              SelectableText(
                'Mã giao dịch\n${event.id}',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              Text('Thời điểm: ${shortDate(event.createdAt, time: true)}'),
              if (event.meta['customer'] != null &&
                  event.meta['customer'].toString().isNotEmpty)
                Text('Khách hàng: ${event.meta['customer']}'),
              if (event.meta['total'] != null)
                Text('Giá trị: ${money(event.meta['total'] as num?)}'),
              if (event.meta['note'] != null)
                Text('Ghi chú: ${event.meta['note']}'),
              if (event.error != null) ...[
                const SizedBox(height: 16),
                InfoNotice(message: event.error!, error: true),
              ],
              const SizedBox(height: 16),
              const Text(
                'Các đơn vị liên quan',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (event.unitIds.isEmpty)
                const Text(
                  'Giao dịch danh mục / vật tư theo số lượng.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ...event.changes
                  .where((e) => e.collection == 'units')
                  .map(
                    (e) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Text(
                        '${e.data['code'] ?? e.id}  ·  ${uiUnitStatusLabel(e.data['status']?.toString() ?? '')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
            ],
          ),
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
}
