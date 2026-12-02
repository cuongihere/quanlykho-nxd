import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../application/inventory_controller.dart';
import 'components.dart';
import 'event_widgets.dart';
import 'services.dart';
import 'theme.dart';
import 'app.dart' show SyncBadge;

class SyncPage extends StatelessWidget {
  const SyncPage({super.key, required this.controller, required this.navigate});
  final InventoryController controller;
  final void Function(String) navigate;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pending = c.pendingTransactions
        .where((t) => t.status == 'pending')
        .toList();
    final conflicts = c.pendingTransactions
        .where((t) => t.status == 'conflict')
        .toList();
    final acknowledged = c.events.where((e) => e.status == 'confirmed').length;
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            title: 'Đồng bộ dữ liệu',
            subtitle:
                'Theo dõi giao dịch giữa máy này và kho chung trên Google.',
            actions: [
              AsyncActionButton(
                label: 'Đồng bộ ngay',
                icon: Icons.sync_rounded,
                onPressed: c.isSyncing
                    ? null
                    : () async {
                        await c.syncNow();
                        if (context.mounted) {
                          showFeedback(
                            context,
                            c.lastError ?? 'Đã kết thúc lượt đồng bộ.',
                            error: c.lastError != null,
                          );
                        }
                      },
              ),
            ],
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 165,
                child: KpiCard(
                  label: 'Giao dịch đã xác nhận',
                  value: formatNumber(acknowledged),
                  icon: Icons.cloud_done_outlined,
                ),
              ),
              SizedBox(
                width: 165,
                child: KpiCard(
                  label: 'Giao dịch đang chờ',
                  value: '${pending.length}',
                  icon: Icons.cloud_upload_outlined,
                  color: AppColors.amber,
                  background: AppColors.amberLight,
                ),
              ),
              SizedBox(
                width: 165,
                child: KpiCard(
                  label: 'Giao dịch cần đối soát',
                  value: '${conflicts.length}',
                  icon: Icons.error_outline_rounded,
                  color: AppColors.red,
                  background: AppColors.blush,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SyncBadge(controller: c),
                const SizedBox(height: 12),
                Text(
                  'Lần cập nhật: ${shortDate(c.lastSync, time: true)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 7),
                SelectableText(
                  'Thiết bị: ${c.settings.deviceId}',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
                if (c.isSyncing) ...[
                  const SizedBox(height: 18),
                  const LinearProgressIndicator(minHeight: 3),
                ],
                if (c.lastError != null) ...[
                  const SizedBox(height: 16),
                  InfoNotice(
                    title: 'Chưa hoàn tất đồng bộ',
                    message: c.lastError!,
                    warning: true,
                  ),
                ],
                if (!c.settings.isConfigured && !c.isDemo) ...[
                  const SizedBox(height: 16),
                  InfoNotice(
                    title: 'Chưa kết nối Google',
                    message: 'Nhập URL Apps Script và khóa thiết bị trong Cài đặt. Giao dịch hiện được giữ an toàn trên máy này.',
                    warning: true,
                    action: TextButton(
                      onPressed: () => navigate('/settings'),
                      child: const Text('Mở cài đặt kết nối'),
                    ),
                  ),
                ],
                if (c.isDemo) ...[
                  const SizedBox(height: 16),
                  const InfoNotice(
                    message: 'Kho trải nghiệm sử dụng dữ liệu mẫu riêng. Không gửi ảnh hoặc giao dịch mẫu lên Google.',
                  ),
                ],
              ],
            ),
          ),
          if (conflicts.isNotEmpty) ...[
            const SizedBox(height: 24),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeading(
                    title: 'Cần đối soát',
                    subtitle: 'Giao dịch bị từ chối chưa làm thay đổi tồn kho xác nhận.',
                  ),
                  const SizedBox(height: 16),
                  ...conflicts.map(
                    (tx) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8FA),
                          border: Border.all(color: const Color(0xFFF0CCD4)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tx.label,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              tx.error ??
                                  'Dữ liệu trên thiết bị và máy chủ khác nhau.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.red,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              shortDate(tx.occurredAt, time: true),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ...tx.mutations
                                .where((m) => m.collection == 'units')
                                .map((m) {
                                  final current = c.unitById(m.id);
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Text(
                                      '${m.data['code'] ?? m.id}: muốn ${uiUnitStatusLabel(m.data['status']?.toString() ?? '')} · Hiện tại: ${current?.statusLabel ?? 'chưa có'}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  );
                                }),
                            const SizedBox(height: 10),
                            AsyncActionButton(
                              label: 'Đã kiểm tra · Đóng phiếu lỗi',
                              outlined: true,
                              icon: Icons.done_all_rounded,
                              onPressed: () async {
                                final ok = await confirmAction(
                                  context,
                                  title: 'Đóng phiếu cần đối soát?',
                                  message: 'Phiếu này không được áp dụng vào kho chung. Sau khi kiểm tra hàng thực tế, đóng phiếu và tạo giao dịch mới nếu vẫn cần. Lịch sử lỗi được giữ lại.',
                                  confirmLabel: 'Đóng phiếu lỗi',
                                );
                                if (ok) await c.dismissConflict(tx.id);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeading(
                  title: 'Giao dịch chờ đồng bộ',
                  subtitle:
                      '${pending.length} phiếu · Gửi lại cùng mã để chống ghi trùng',
                ),
                const SizedBox(height: 12),
                if (pending.isEmpty)
                  const EmptyState(
                    title: 'Không có giao dịch đang chờ',
                    message: 'Các thay đổi mới sẽ xuất hiện tại đây cho đến khi được xác nhận.',
                    icon: Icons.cloud_done_outlined,
                  ),
                ...c.events
                    .where((e) => e.status == 'pending')
                    .map(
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
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.controller,
    required this.navigate,
    required this.services,
  });
  final InventoryController controller;
  final void Function(String) navigate;
  final UiServices services;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _url;
  final _token = TextEditingController();
  bool _showToken = false;
  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: widget.controller.settings.url);
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeading(
            title: 'Cài đặt',
            subtitle: 'Kết nối, sao lưu và quản lý dữ liệu trên thiết bị.',
          ),
          const SizedBox(height: 22),
          if (widget.services.configurePrinter != null) ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeading(
                    title: 'Máy in tem',
                    subtitle:
                        'Khổ tem, máy in hệ thống hoặc máy in trong mạng LAN.',
                  ),
                  const SizedBox(height: 16),
                  AsyncActionButton(
                    label: 'Cài đặt máy in tem',
                    icon: Icons.print_outlined,
                    outlined: true,
                    onPressed: () => widget.services.configurePrinter!(context),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Lưu riêng trên thiết bị này. In tem tại Nhập kho, Từng đơn vị hoặc chi tiết sản phẩm.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeading(
                  title: 'Kho chung trên Google',
                  subtitle: 'Apps Script + Google Sheets + Google Drive',
                ),
                const SizedBox(height: 18),
                if (kIsWeb)
                  const InfoNotice(
                    warning: true,
                    message: 'Bản xem trước trên trình duyệt chỉ dùng kho mẫu trong phiên hiện tại. Dùng ứng dụng Windows / Android để lưu kho thật và kết nối Google.',
                  )
                else if (c.isDemo)
                  const InfoNotice(
                    warning: true,
                    message: 'Thoát kho trải nghiệm để cấu hình kết nối dữ liệu thật.',
                  )
                else ...[
                  InfoNotice(
                    title: 'Cấu hình một lần cho mỗi thiết bị',
                    message: 'Triển khai backend trong tài khoản Google của gia đình, đăng ký ID thiết bị bên dưới và nhập khóa truy cập được cấp. Không cần bật PC liên tục.',
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'URL Google Apps Script',
                      hintText: 'https://script.google.com/macros/s/…/exec',
                      prefixIcon: Icon(Icons.link_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _token,
                    obscureText: !_showToken,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: c.settings.hasToken
                          ? 'Khóa thiết bị (nhập lại khi đổi kết nối)'
                          : 'Khóa thiết bị',
                      hintText: 'Tối thiểu 32 ký tự, lấy từ backend',
                      prefixIcon: const Icon(Icons.key_outlined),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _showToken = !_showToken),
                        icon: Icon(
                          _showToken
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        tooltip: _showToken ? 'Ẩn khóa' : 'Hiện khóa',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SelectableText(
                    'ID thiết bị: ${c.settings.deviceId}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: c.settings.deviceId),
                      );
                      showFeedback(context, 'Đã sao chép ID thiết bị.');
                    },
                    icon: const Icon(Icons.copy_outlined, size: 16),
                    label: const Text('Sao chép ID thiết bị'),
                  ),
                  const SizedBox(height: 12),
                  AsyncActionButton(
                    label: 'Lưu và kiểm tra kết nối',
                    icon: Icons.cloud_sync_outlined,
                    onPressed: () async {
                      await c.configureSync(url: _url.text, token: _token.text);
                      _token.clear();
                      if (context.mounted) {
                        showFeedback(
                          context,
                          'Đã lưu cấu hình. Xem trạng thái tại Đồng bộ.',
                        );
                      }
                    },
                  ),
                ],
                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 16),
                const Text(
                  'Hướng dẫn thiết lập Google',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 7),
                const Text(
                  '1. Tạo Apps Script, thêm các file backend trong repo.\n2. Chạy hàm khởi tạo và tạo khóa cho ID thiết bị.\n3. Deploy Web app, dán URL /exec và khóa vào app.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    height: 1.8,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      const ClipboardData(
                        text: 'https://github.com/cuongihere/quanlykho-nxd/blob/main/docs/GOOGLE_SETUP.md',
                      ),
                    );
                    showFeedback(context, 'Đã sao chép liên kết hướng dẫn.');
                  },
                  icon: const Icon(Icons.copy_outlined, size: 16),
                  label: const Text('Sao chép link hướng dẫn'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeading(
                  title: 'Sao lưu & xuất dữ liệu',
                  subtitle:
                      'Giữ một bản sao ngoài thiết bị để phục hồi khi cần.',
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (widget.services.exportData != null)
                      AsyncActionButton(
                        label: 'Xuất dữ liệu / sao lưu',
                        icon: Icons.file_download_outlined,
                        outlined: true,
                        onPressed: () => widget.services.exportData!(context),
                      ),
                    if (widget.services.restoreData != null)
                      AsyncActionButton(
                        label: 'Khôi phục bản sao lưu',
                        icon: Icons.restore_rounded,
                        outlined: true,
                        onPressed:
                            !kIsWeb &&
                                !c.isDemo &&
                                c.products.isEmpty &&
                                c.pendingCount == 0
                            ? () => widget.services.restoreData!(context)
                            : null,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Khôi phục chỉ áp dụng khi kho trên thiết bị đang trống. File sao lưu không chứa khóa truy cập Google.',
                  style: TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeading(
                  title: 'Dữ liệu trải nghiệm',
                  subtitle:
                      'Thử nhập hàng, quét mã và cắm hoa với dữ liệu mẫu.',
                ),
                const SizedBox(height: 16),
                if (kIsWeb)
                  const InfoNotice(
                    message: 'Đang dùng bản xem trước. Dữ liệu mẫu chỉ tồn tại trong phiên hiện tại.',
                  )
                else
                  AsyncActionButton(
                    label: c.isDemo ? 'Trở lại kho thật' : 'Mở kho trải nghiệm',
                    icon: Icons.science_outlined,
                    outlined: true,
                    onPressed: () async {
                      if (c.isDemo) {
                        await c.exitDemo();
                      } else {
                        await c.loadDemo();
                      }
                      widget.navigate('/dashboard');
                    },
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Kho mẫu tách riêng khỏi dữ liệu thật và không đồng bộ lên Google.',
                  style: TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Kho Hoa Gia Đình · NXD\nWindows & Android · Mỗi UID là một đơn vị vật lý.',
            style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.7),
          ),
        ],
      ),
    );
  }
}
