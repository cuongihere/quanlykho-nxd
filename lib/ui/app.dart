import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../application/inventory_controller.dart';
import 'components.dart';
import 'dashboard.dart';
import 'products.dart';
import 'operations.dart';
import 'assemblies.dart';
import 'sync_settings.dart';
import 'scanner.dart';
import 'services.dart';
import 'theme.dart';

class KhoHoaApp extends StatelessWidget {
  const KhoHoaApp({
    super.key,
    required this.controller,
    this.services = const UiServices(),
    this.initialRoute = '/dashboard',
  });
  final InventoryController controller;
  final UiServices services;
  final String initialRoute;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Kho Hoa Gia Đình',
    debugShowCheckedModeBanner: false,
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildAppTheme(),
    home: InventoryShell(
      controller: controller,
      services: services,
      initialRoute: initialRoute,
    ),
  );
}

class InventoryShell extends StatefulWidget {
  const InventoryShell({
    super.key,
    required this.controller,
    required this.services,
    this.initialRoute = '/dashboard',
  });
  final InventoryController controller;
  final UiServices services;
  final String initialRoute;
  @override
  State<InventoryShell> createState() => _InventoryShellState();
}

class _InventoryShellState extends State<InventoryShell> {
  late String _route;
  final _search = TextEditingController();
  final _scaffold = GlobalKey<ScaffoldState>();
  static const _destinations = <(String, String, IconData)>[
    ('/dashboard', 'Tổng quan', Icons.dashboard_outlined),
    ('/products', 'Sản phẩm (SKU)', Icons.local_florist_outlined),
    ('/units', 'Từng đơn vị (UID)', Icons.qr_code_2_rounded),
    ('/receive', 'Nhập kho', Icons.move_to_inbox_outlined),
    ('/sales', 'Xuất kho / Bán hàng', Icons.outbox_outlined),
    ('/assemblies', 'Cắm hoa / Thành phẩm', Icons.spa_outlined),
    ('/templates', 'Mẫu cắm hoa', Icons.auto_awesome_mosaic_outlined),
    ('/stocktake', 'Kiểm kê', Icons.fact_check_outlined),
    ('/transactions', 'Lịch sử giao dịch', Icons.receipt_long_outlined),
    ('/sync', 'Đồng bộ dữ liệu', Icons.sync_rounded),
    ('/settings', 'Cài đặt', Icons.tune_rounded),
  ];
  InventoryController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    _route = widget.initialRoute;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _navigate(String route) {
    setState(() => _route = route);
    if (_scaffold.currentState?.isDrawerOpen ?? false) Navigator.pop(context);
  }

  Future<void> _scan() async {
    final code = await scanCode(context);
    if (code == null || !mounted) return;
    final unit = c.unitByCode(code);
    if (unit != null) {
      _navigate('/units/${unit.id}');
      return;
    }
    final products = c.products
        .where((p) => p.sku.toLowerCase() == code.toLowerCase())
        .toList();
    if (products.isNotEmpty) {
      _navigate('/products/${products.first.id}');
      return;
    }
    showFeedback(
      context,
      'Không tìm thấy mã "$code" trong kho trên thiết bị này.',
      error: true,
    );
  }

  void _searchNow(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return;
    final unit = c.unitByCode(query.trim());
    if (unit != null) {
      _navigate('/units/${unit.id}');
      return;
    }
    final matches = c.products
        .where((p) => '${p.name} ${p.sku}'.toLowerCase().contains(normalized))
        .toList();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Tìm kiếm: ${query.trim()}'),
        content: SizedBox(
          width: 480,
          child: matches.isEmpty
              ? const Text('Chưa có sản phẩm phù hợp.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: matches.length,
                  separatorBuilder: (_, index) => const Divider(),
                  itemBuilder: (context, index) {
                    final p = matches[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ProductArt(name: p.name, category: p.category),
                      title: Text(p.name),
                      subtitle: Text(p.sku),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        Navigator.pop(context);
                        _navigate('/products/${p.id}');
                      },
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
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 1000;
        final mobile = constraints.maxWidth < 600;
        final destination =
            _destinations
                .where((d) => _route == d.$1 || _route.startsWith('${d.$1}/'))
                .firstOrNull ??
            _destinations.first;
        return Scaffold(
          key: _scaffold,
          drawer: desktop
              ? null
              : Drawer(
                  width: 274,
                  backgroundColor: Colors.white,
                  child: SafeArea(child: _sidebar()),
                ),
          appBar: desktop
              ? null
              : AppBar(
                  title: Text(
                    _route == '/dashboard'
                        ? 'Kho Hoa Gia Đình'
                        : destination.$2,
                  ),
                  actions: [
                    IconButton(
                      onPressed: _scan,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      tooltip: 'Quét mã',
                    ),
                    IconButton(
                      onPressed: () => _navigate('/sync'),
                      icon: Badge(
                        isLabelVisible: c.pendingCount + c.conflictCount > 0,
                        label: Text('${c.pendingCount + c.conflictCount}'),
                        child: const Icon(Icons.sync_rounded),
                      ),
                      tooltip: 'Đồng bộ dữ liệu',
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
          body: Row(
            children: [
              if (desktop) SizedBox(width: 224, child: _sidebar()),
              Expanded(
                child: Column(
                  children: [
                    if (desktop) _header(),
                    if (c.isDemo) _demoBanner(),
                    Expanded(
                      child: KeyedSubtree(
                        key: ValueKey(_route),
                        child: _page(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: mobile
              ? NavigationBar(
                  selectedIndex:
                      _route.startsWith('/products') ||
                          _route.startsWith('/units')
                      ? 1
                      : _route.startsWith('/transactions')
                      ? 3
                      : _route == '/dashboard'
                      ? 0
                      : 4,
                  onDestinationSelected: (index) {
                    if (index == 2) {
                      _scan();
                    } else if (index == 4) {
                      _scaffold.currentState?.openDrawer();
                    } else {
                      _navigate(
                        [
                          '/dashboard',
                          '/products',
                          '/scan',
                          '/transactions',
                          '/settings',
                        ][index],
                      );
                    }
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: 'Tổng quan',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.local_florist_outlined),
                      selectedIcon: Icon(Icons.local_florist_rounded),
                      label: 'Sản phẩm',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.qr_code_scanner_rounded),
                      label: 'Quét mã',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.receipt_long_outlined),
                      label: 'Giao dịch',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.menu_rounded),
                      label: 'Khác',
                    ),
                  ],
                )
              : null,
        );
      },
    ),
  );
  Widget _sidebar() => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(right: BorderSide(color: AppColors.line)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 27, 14, 28),
          child: Row(
            children: [
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  color: AppColors.green,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.spa_outlined,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kho Hoa',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 21,
                        color: AppColors.green,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      'GIA ĐÌNH',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 2.2,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(22, 0, 16, 12),
          child: Text(
            'QUẢN LÝ CỬA HÀNG',
            style: TextStyle(
              fontSize: 9.5,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: _destinations.map((d) {
              final selected = _route == d.$1 || _route.startsWith('${d.$1}/');
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Material(
                  color: selected ? AppColors.green : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  child: ListTile(
                    key: ValueKey('nav${d.$1}'),
                    dense: true,
                    minLeadingWidth: 22,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                    leading: Icon(
                      d.$3,
                      size: 20,
                      color: selected ? Colors.white : AppColors.muted,
                    ),
                    title: Text(
                      d.$2,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: selected ? Colors.white : AppColors.ink,
                      ),
                    ),
                    onTap: () => _navigate(d.$1),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              children: [
                Icon(Icons.eco_outlined, color: AppColors.green, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Từng cành hoa.\nMột mã riêng.',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.45,
                      color: AppColors.green,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(22, 0, 16, 18),
          child: Text(
            'NXD · Phiên bản 0.1.0',
            style: TextStyle(fontSize: 10, color: AppColors.muted),
          ),
        ),
      ],
    ),
  );
  Widget _header() => Container(
    height: 72,
    padding: const EdgeInsets.symmetric(horizontal: 28),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: AppColors.line)),
    ),
    child: Row(
      children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 470),
            child: TextField(
              controller: _search,
              onSubmitted: _searchNow,
              decoration: InputDecoration(
                hintText: 'Tìm sản phẩm, SKU hoặc UID…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: IconButton(
                  onPressed: () => _searchNow(_search.text),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  tooltip: 'Tìm kiếm',
                ),
                isDense: true,
                fillColor: AppColors.background,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 24),
        InkWell(
          onTap: () => _navigate('/sync'),
          borderRadius: BorderRadius.circular(30),
          child: SyncBadge(controller: c),
        ),
        const SizedBox(width: 14),
        IconButton(
          onPressed: _scan,
          icon: const Icon(Icons.qr_code_scanner_rounded, size: 23),
          tooltip: 'Quét mã hàng',
        ),
        const SizedBox(width: 12),
        const CircleAvatar(
          radius: 17,
          backgroundColor: AppColors.greenLight,
          child: Icon(
            Icons.person_outline_rounded,
            color: AppColors.green,
            size: 20,
          ),
        ),
      ],
    ),
  );
  Widget _demoBanner() => Container(
    width: double.infinity,
    color: AppColors.amberLight,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
    child: Row(
      children: [
        const Icon(Icons.science_outlined, size: 16, color: AppColors.amber),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Kho trải nghiệm · Dữ liệu minh họa, không gửi lên Google',
            style: TextStyle(fontSize: 11, color: AppColors.amber),
          ),
        ),
        if (!kIsWeb)
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () async {
              await c.exitDemo();
              _navigate('/dashboard');
            },
            child: const Text('Về kho thật', style: TextStyle(fontSize: 11)),
          ),
      ],
    ),
  );
  Widget _page() {
    final path = _route.split('?').first;
    if (path == '/assemblies/new') {
      return AssembliesPage(
        key: const ValueKey('new-assembly-route'),
        controller: c,
        navigate: _navigate,
        services: widget.services,
        openNew: true,
      );
    }
    if (path.startsWith('/products/')) {
      return ProductDetailPage(
        controller: c,
        productId: path.substring('/products/'.length),
        navigate: _navigate,
        services: widget.services,
      );
    }
    if (path.startsWith('/units/')) {
      return UnitDetailPage(
        controller: c,
        unitId: path.substring('/units/'.length),
        navigate: _navigate,
        services: widget.services,
      );
    }
    if (path.startsWith('/assemblies/')) {
      return AssemblyDetailPage(
        controller: c,
        assemblyId: path.substring('/assemblies/'.length),
        navigate: _navigate,
        services: widget.services,
      );
    }
    return switch (path) {
      '/products' => ProductsPage(
        controller: c,
        navigate: _navigate,
        services: widget.services,
      ),
      '/units' => UnitsPage(
        controller: c,
        navigate: _navigate,
        services: widget.services,
      ),
      '/receive' => ReceivePage(
        controller: c,
        navigate: _navigate,
        services: widget.services,
        initialProductId: Uri.tryParse(_route)?.queryParameters['product'],
      ),
      '/sales' => SalesPage(
        controller: c,
        navigate: _navigate,
        initialUnitCode: Uri.tryParse(_route)?.queryParameters['unit'],
      ),
      '/assemblies' => AssembliesPage(
        controller: c,
        navigate: _navigate,
        services: widget.services,
      ),
      '/templates' => TemplatesPage(controller: c, navigate: _navigate),
      '/stocktake' => StocktakePage(controller: c, navigate: _navigate),
      '/transactions' => TransactionsPage(controller: c, navigate: _navigate),
      '/sync' => SyncPage(controller: c, navigate: _navigate),
      '/settings' => SettingsPage(
        controller: c,
        navigate: _navigate,
        services: widget.services,
      ),
      _ => DashboardPage(controller: c, navigate: _navigate, onScan: _scan),
    };
  }
}

class SyncBadge extends StatelessWidget {
  const SyncBadge({super.key, required this.controller});
  final InventoryController controller;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c.isDemo) {
      return const StatusPill(
        'Kho trải nghiệm',
        color: AppColors.amber,
        background: AppColors.amberLight,
        icon: Icons.science_outlined,
      );
    }
    if (c.isSyncing) {
      return const StatusPill(
        'Đang đồng bộ',
        color: AppColors.purple,
        background: AppColors.purpleLight,
        icon: Icons.sync_rounded,
      );
    }
    if (c.conflictCount > 0) {
      return StatusPill(
        '${c.conflictCount} cần đối soát',
        color: AppColors.red,
        background: AppColors.blush,
        icon: Icons.error_outline_rounded,
      );
    }
    if (c.pendingCount + c.pendingImageCount > 0) {
      return StatusPill(
        c.pendingImageCount > 0
            ? '${c.pendingCount} phiếu · ${c.pendingImageCount} ảnh chờ'
            : '${c.pendingCount} chờ đồng bộ',
        color: AppColors.amber,
        background: AppColors.amberLight,
        icon: Icons.cloud_upload_outlined,
      );
    }
    if (c.lastError != null) {
      return const StatusPill(
        'Chưa kết nối',
        color: AppColors.amber,
        background: AppColors.amberLight,
        icon: Icons.cloud_off_outlined,
      );
    }
    if (!c.settings.isConfigured || c.lastSync == null) {
      return StatusPill(
        c.settings.isConfigured ? 'Chưa đồng bộ' : 'Chưa kết nối Google',
        color: AppColors.muted,
        background: Color(0xFFEDF0EE),
        icon: Icons.cloud_outlined,
      );
    }
    return const StatusPill('Đã đồng bộ', icon: Icons.cloud_done_outlined);
  }
}
