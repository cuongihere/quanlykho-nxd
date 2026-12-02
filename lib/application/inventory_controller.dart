import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/inventory_store.dart';
import '../data/sync_transport.dart';
import '../domain/models.dart';

/// The only writer of local inventory. Every business operation and its outbox
/// entry is saved in one SQLite transaction. Confirmed and pending stock remain
/// separate; reconnecting never overwrites a remote quantity snapshot.
class InventoryController extends ChangeNotifier {
  InventoryController({
    required InventoryStore store,
    TokenVault? tokenVault,
    SyncTransport? transport,
    bool demo = false,
  }) : _store = store,
       _productionStore = store,
       _vault = tokenVault ?? MemoryTokenVault(),
       _transport = transport ?? GoogleSyncTransport(),
       _isDemo = demo;
  InventoryStore _store;
  final InventoryStore _productionStore;
  final TokenVault _vault;
  final SyncTransport _transport;
  final Uuid _uuid = const Uuid();
  LocalSnapshot _state = LocalSnapshot();
  Future<void> _writeTail = Future<void>.value();
  Future<void>? _activeSync;
  Timer? _pollTimer;
  Timer? _retryTimer;
  int _failures = 0;
  bool _isDemo,
      _isSyncing = false,
      _lastStockSyncSucceeded = false,
      _disposed = false,
      _initialized = false,
      _foreground = true;
  String? _token, _lastError;

  bool get isDemo => _isDemo;
  bool get isSyncing => _isSyncing;
  bool get initialized => _initialized;
  String? get lastError => _lastError;
  DateTime? get lastSync => _state.lastSync;
  String get deviceId => _state.settings['deviceId'] as String? ?? '';
  AppSettings get settings => AppSettings.fromJson(
    _state.settings,
    hasToken: _token?.isNotEmpty == true,
  );
  int get pendingCount =>
      _state.outbox.where((e) => e.status == 'pending').length;
  int get conflictCount =>
      _state.outbox.where((e) => e.status == 'conflict').length;
  int get pendingImageCount =>
      _state.images.values.where((e) => (e as Map)['pending'] == true).length;
  int get confirmedCount => _state.events.length;
  List<InventoryTransaction> get pendingTransactions =>
      List.unmodifiable(_state.outbox);
  String get syncLabel {
    if (isDemo) return 'Dữ liệu mẫu';
    if (_isSyncing) return 'Đang đồng bộ';
    if (conflictCount > 0) return '$conflictCount cần đối soát';
    if (!settings.isConfigured) return 'Chưa kết nối Google';
    if (_lastError != null) return 'Chưa kết nối';
    if (pendingCount + pendingImageCount > 0) {
      return '$pendingCount giao dịch chờ';
    }
    if (lastSync == null) return 'Chưa đồng bộ';
    return 'Đã đồng bộ';
  }

  Map<String, EntityRecord> get _projected {
    final result = Map<String, EntityRecord>.from(_state.confirmed);
    for (final tx in _state.outbox.where((e) => e.status == 'pending')) {
      if (tx.mutations.every(
        (m) => (result[m.key]?.revision ?? 0) == m.baseRevision,
      )) {
        for (final m in tx.mutations) {
          result[m.key] = m.result;
        }
      }
    }
    return result;
  }

  Iterable<EntityRecord> _records(
    String collection, {
    bool confirmed = false,
  }) => (confirmed ? _state.confirmed : _projected).values.where(
    (e) => e.collection == collection,
  );
  List<Product> get allProducts =>
      _records('products')
          .map((e) => Product.fromJson(e.data, revision: e.revision))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
  List<Product> get products => allProducts.where((e) => !e.archived).toList();
  List<StockUnit> get units =>
      _records('units')
          .map((e) => StockUnit.fromJson(e.data, revision: e.revision))
          .toList()
        ..sort((a, b) => a.code.compareTo(b.code));
  List<FlowerAssembly> get assemblies =>
      _records('assemblies')
          .map((e) => FlowerAssembly.fromJson(e.data, revision: e.revision))
          .toList()
          .reversed
          .toList();
  List<AssemblyTemplate> get templates =>
      _records('templates')
          .map((e) => AssemblyTemplate.fromJson(e.data, revision: e.revision))
          .toList();
  List<StockEvent> get events =>
      <StockEvent>[..._state.events, ..._state.outbox.map(StockEvent.pending)]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  Product? productById(String id) {
    final e = _projected['products/$id'];
    return e == null ? null : Product.fromJson(e.data, revision: e.revision);
  }

  StockUnit? unitById(String id) {
    final e = _projected['units/$id'];
    return e == null ? null : StockUnit.fromJson(e.data, revision: e.revision);
  }

  StockUnit? unitByCode(String code) {
    var value = code.trim();
    if (value.startsWith('nxd:unit:')) value = value.substring(9);
    for (final u in units) {
      if (u.id == value || u.code.toLowerCase() == value.toLowerCase()) {
        return u;
      }
    }
    return null;
  }

  List<StockUnit> unitsFor(String productId) =>
      units.where((e) => e.productId == productId).toList();
  List<StockEvent> historyForUnit(String unitId) =>
      events.where((e) => e.unitIds.contains(unitId)).toList();
  FlowerAssembly? assemblyById(String id) {
    final e = _projected['assemblies/$id'];
    return e == null
        ? null
        : FlowerAssembly.fromJson(e.data, revision: e.revision);
  }

  StockSummary stockFor(String productId) {
    final p = productById(productId);
    if (p == null) return const StockSummary(confirmed: 0, projected: 0);
    if (!p.isSerialized) {
      return StockSummary(
        confirmed: doubleValue(
          _state.confirmed['stock/$productId']?.data['quantity'],
        ),
        projected: doubleValue(
          _projected['stock/$productId']?.data['quantity'],
        ),
      );
    }
    double count(Iterable<EntityRecord> source, String status) => source
        .where(
          (e) =>
              e.collection == 'units' &&
              e.data['productId'] == productId &&
              e.data['status'] == status,
        )
        .length
        .toDouble();
    final projection = _projected.values;
    return StockSummary(
      confirmed: count(_state.confirmed.values, 'available'),
      projected: count(projection, 'available'),
      reserved: count(projection, 'reserved'),
      assembled: count(projection, 'assembled'),
    );
  }

  int? assemblyCost(FlowerAssembly a) {
    if ((a.status == 'completed' || a.status == 'dismantled') &&
        a.outputUnitId != null) {
      // Historical cost belongs to the finished physical unit. Later receipts
      // change material averages without repricing the finished arrangement.
      return unitById(a.outputUnitId!)?.cost;
    }
    var result = a.laborCost;
    for (final id in a.unitIds) {
      final u = unitById(id);
      if (u?.cost == null) return null;
      result += u!.cost!;
    }
    for (final line in a.quantityLines) {
      final cost = _projected['stock/${line.productId}']?.data['cost'];
      if (cost == null) return null;
      result += (intValue(cost) * line.quantity).round();
    }
    return result;
  }

  int get knownInventoryValue =>
      units
          .where((e) => e.status == 'available' || e.status == 'reserved')
          .fold(0, (sum, u) => sum + (u.cost ?? 0)) +
      _records('stock').fold(
        0,
        (sum, e) =>
            sum +
            (doubleValue(e.data['quantity']) * intValue(e.data['cost']))
                .round(),
      );
  int get unknownCostUnits => units
      .where(
        (e) =>
            (e.status == 'available' || e.status == 'reserved') &&
            e.cost == null,
      )
      .length;

  int get unknownCostMaterials => _records('stock')
      .where(
        (e) => doubleValue(e.data['quantity']) > 0 && e.data['cost'] == null,
      )
      .length;

  Future<void> initialize() async {
    _state = await _store.load();
    if (deviceId.isEmpty) _state.settings['deviceId'] = _uuid.v4();
    try {
      _token = await _vault.readToken();
    } catch (_) {
      _lastError =
          'Chưa đọc được khóa kết nối đã lưu. Nhập lại khóa trong Cài đặt.';
    }
    if (_isDemo) {
      // Even a startup preview must never seed its production store. Leaving
      // demo returns to the original (possibly empty) warehouse and device ID.
      await _productionStore.save(_state);
      _store = MemoryInventoryStore();
      _state = LocalSnapshot(
        settings: {'deviceId': 'demo-device', 'shopName': 'Kho Hoa Gia Đình'},
      );
      _seedDemo();
    }
    await _store.save(_state);
    _initialized = true;
    _startPolling();
    _notify();
    if (!_isDemo && settings.isConfigured) unawaited(syncNow());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<T> _write<T>(FutureOr<T> Function() action) {
    final completer = Completer<T>();
    _writeTail = _writeTail.then((_) async {
      final previous = _state.clone();
      try {
        final result = await action();
        await _store.save(_state);
        _notify();
        completer.complete(result);
      } catch (error, stack) {
        _state = previous;
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<T> _change<T>(T Function() action) async {
    final result = await _write(action);
    if (!isDemo && settings.isConfigured) unawaited(syncNow());
    return result;
  }

  EntityRecord _need(String collection, String id) =>
      _projected['$collection/$id'] ??
      (throw const InventoryException(
        'Không tìm thấy dữ liệu. Hãy đồng bộ rồi thử lại.',
      ));
  EntityMutation _mutation(String collection, String id, JsonMap data) =>
      EntityMutation(
        collection: collection,
        id: id,
        baseRevision: _projected['$collection/$id']?.revision ?? 0,
        data: {...data, 'id': id},
      );
  EntityMutation _patch(String collection, String id, JsonMap patch) =>
      _mutation(collection, id, {..._need(collection, id).data, ...patch});
  String _queue(
    String type,
    String label,
    List<EntityMutation> mutations, {
    JsonMap meta = const {},
  }) {
    if (mutations.isEmpty) {
      throw const InventoryException('Phiếu chưa có thay đổi nào.');
    }
    if (mutations.length > 200) {
      throw const InventoryException(
        'Mỗi phiếu tối đa 200 thay đổi. Hãy chia thành các phiếu nhỏ hơn.',
      );
    }
    if (mutations.map((e) => e.key).toSet().length != mutations.length) {
      throw const InventoryException('Có mã hàng bị lặp trong phiếu.');
    }
    final referenced = mutations.map((m) => m.key).toSet();
    for (final m in mutations) {
      if (m.data['productId'] is String) {
        referenced.add('products/${m.data['productId']}');
      }
      if (m.data['assemblyId'] is String) {
        referenced.add('assemblies/${m.data['assemblyId']}');
      }
      for (final id in m.data['unitIds'] as List? ?? []) {
        referenced.add('units/$id');
      }
      for (final line in m.data['quantityLines'] as List? ?? []) {
        referenced.add('products/${(line as Map)['productId']}');
        referenced.add('stock/${line['productId']}');
      }
    }
    final dependencies = _state.outbox
        .where(
          (t) =>
              t.status == 'pending' &&
              t.mutations.any((m) => referenced.contains(m.key)),
        )
        .map((t) => t.id)
        .toList();
    final tx = InventoryTransaction(
      id: _uuid.v4(),
      deviceId: deviceId,
      type: type,
      label: label,
      occurredAt: DateTime.now().toUtc(),
      mutations: mutations,
      meta: {...meta, if (dependencies.isNotEmpty) 'dependsOn': dependencies},
    );
    if (utf8.encode(jsonEncode(tx.toWire())).length > 390 * 1024) {
      throw const InventoryException('Phiếu quá lớn. Hãy giảm số mặt hàng.');
    }
    if (_isDemo) {
      for (final m in tx.mutations) {
        _state.confirmed[m.key] = m.result;
      }
      _state.events.add(
        StockEvent(
          id: tx.id,
          kind: type,
          label: label,
          createdAt: tx.occurredAt,
          changes: mutations.map((e) => e.result).toList(),
          deviceId: deviceId,
          meta: meta,
        ),
      );
    } else {
      _state.outbox.add(tx);
    }
    return tx.id;
  }

  void _nonnegative(num value, String label) {
    if (!value.isFinite || value < 0) {
      throw InventoryException('$label phải là số không âm.');
    }
  }

  void _positive(num value, String label) {
    if (!value.isFinite || value <= 0) {
      throw InventoryException('$label phải lớn hơn 0.');
    }
  }

  List<StockUnit> _selectedUnits(
    List<String> ids, {
    String status = 'available',
  }) {
    if (ids.toSet().length != ids.length) {
      throw const InventoryException('Một UID được quét nhiều lần.');
    }
    return ids.map((id) {
      final u = unitById(id);
      if (u == null) throw InventoryException('Không tìm thấy UID $id.');
      if (u.status != status) {
        throw InventoryException(
          '${u.code}: ${u.statusLabel}, không thể thực hiện thao tác này.',
        );
      }
      return u;
    }).toList();
  }

  List<QuantityLine> _validateQuantityLines(List<QuantityLine> lines) {
    final ids = <String>{};
    for (final l in lines) {
      _positive(l.quantity, 'Số lượng');
      final p = productById(l.productId);
      if (p == null || p.archived || p.isSerialized) {
        throw const InventoryException(
          'Vật tư số lượng không hợp lệ. Với hoa hoặc bình phải quét UID.',
        );
      }
      if (!ids.add(l.productId)) {
        throw const InventoryException('Vật tư bị lặp trong phiếu.');
      }
    }
    return lines;
  }

  List<EntityMutation> _consumeQuantities(List<QuantityLine> lines) {
    return _validateQuantityLines(lines).map((l) {
      final stock = _need('stock', l.productId);
      final remaining = doubleValue(stock.data['quantity']) - l.quantity;
      if (remaining < -0.000001) {
        throw InventoryException(
          'Không đủ ${productById(l.productId)!.name} trong kho.',
        );
      }
      return _patch('stock', l.productId, {'quantity': math.max(0, remaining)});
    }).toList();
  }

  String _unitCode(String sku, String id) =>
      '$sku-${id.replaceAll('-', '').toUpperCase()}';

  Future<void> saveProduct(Product product) => _change(() {
    if (product.name.trim().isEmpty || product.sku.trim().isEmpty) {
      throw const InventoryException('Cần nhập tên và mã sản phẩm.');
    }
    final sku = product.sku.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9][A-Z0-9_-]{0,29}$').hasMatch(sku)) {
      throw const InventoryException(
        'SKU gồm chữ A–Z, số, dấu - hoặc _, tối đa 30 ký tự.',
      );
    }
    if (!const ['serialized', 'quantity'].contains(product.trackingMode)) {
      throw const InventoryException('Kiểu theo dõi hàng không hợp lệ.');
    }
    _nonnegative(product.salePrice, 'Giá bán');
    _nonnegative(product.lowStock, 'Ngưỡng tồn');
    final id = product.id.isEmpty ? _uuid.v4() : product.id;
    final existing = _projected['products/$id'];
    if (existing != null && existing.revision != product.revision) {
      throw const InventoryException(
        'Sản phẩm đã thay đổi. Mở lại thông tin trước khi lưu.',
      );
    }
    if (_records('products').any(
      (e) => e.id != id && (e.data['sku'] as String).toUpperCase() == sku,
    )) {
      throw const InventoryException('SKU này đã tồn tại.');
    }
    if (existing != null &&
        existing.data['trackingMode'] != product.trackingMode &&
        (unitsFor(id).isNotEmpty || _projected.containsKey('stock/$id'))) {
      throw const InventoryException(
        'Không đổi kiểu quản lý khi sản phẩm đã có lịch sử kho.',
      );
    }
    if (product.archived &&
        (stockFor(id).projected > 0 ||
            stockFor(id).reserved > 0 ||
            stockFor(id).assembled > 0)) {
      throw const InventoryException(
        'Chỉ ngừng sử dụng sản phẩm khi đã hết tồn kho.',
      );
    }
    final value = product.copyWith(id: id, sku: sku, name: product.name.trim());
    _queue(
      'product',
      existing == null
          ? 'Tạo sản phẩm ${value.name}'
          : 'Cập nhật ${value.name}',
      [
        _mutation('products', id, {...value.toJson(), 'imagePath': null}),
      ],
    );
  });

  Future<List<StockUnit>> receiveStock({
    required String productId,
    required int quantity,
    int? unitCost,
    String location = '',
    String batchId = '',
    String note = '',
  }) => _change(() {
    final p = productById(productId);
    if (p == null || p.archived || !p.isSerialized) {
      throw const InventoryException('Chọn sản phẩm quản lý theo UID.');
    }
    if (quantity < 1 || quantity > 150) {
      throw const InventoryException('Mỗi phiếu nhập từ 1 đến 150 đơn vị.');
    }
    if (unitCost != null) _nonnegative(unitCost, 'Giá nhập');
    final batch = batchId.trim().isEmpty ? 'LH-${_uuid.v4()}' : batchId.trim();
    final received = List.generate(quantity, (_) {
      final id = _uuid.v4();
      return StockUnit(
        id: id,
        code: _unitCode(p.sku, id),
        productId: productId,
        cost: unitCost,
        location: location.trim(),
        batchId: batch,
        receivedAt: DateTime.now().toUtc(),
      );
    });
    _queue(
      'receipt',
      'Nhập ${received.length} ${p.unit.toLowerCase()} ${p.name}',
      received.map((u) => _mutation('units', u.id, u.toJson())).toList(),
      meta: {
        'note': note,
        'batchId': batch,
        'openingBalance': unitCost == null,
      },
    );
    return received;
  });

  Future<void> receiveQuantity({
    required String productId,
    required double quantity,
    int? unitCost,
    String note = '',
  }) => _change(() {
    final p = productById(productId);
    if (p == null || p.archived || p.isSerialized) {
      throw const InventoryException('Chọn vật tư quản lý theo số lượng.');
    }
    _positive(quantity, 'Số lượng');
    if (unitCost != null) _nonnegative(unitCost, 'Giá nhập');
    final old = _projected['stock/$productId'];
    final count = doubleValue(old?.data['quantity']);
    final oldCost = old?.data['cost'];
    final cost = unitCost == null || (count > 0 && oldCost == null)
        ? null
        : ((count * intValue(oldCost) + quantity * unitCost) /
                  (count + quantity))
              .round();
    _queue(
      'receipt',
      'Nhập $quantity ${p.unit.toLowerCase()} ${p.name}',
      [
        _mutation('stock', productId, {
          'productId': productId,
          'quantity': count + quantity,
          'cost': cost,
        }),
      ],
      meta: {'note': note, 'quantity': quantity, 'unitCost': unitCost},
    );
  });

  Future<String> sellUnits({
    required List<String> unitIds,
    required int total,
    String customer = '',
    List<QuantityLine> quantityLines = const [],
  }) => _change(() {
    _nonnegative(total, 'Giá bán');
    final selected = _selectedUnits(unitIds);
    if (selected.isEmpty && quantityLines.isEmpty) {
      throw const InventoryException('Quét UID hoặc chọn vật tư cần xuất.');
    }
    final changes =
        selected.map((u) => _patch('units', u.id, {'status': 'sold'})).toList()
          ..addAll(_consumeQuantities(quantityLines));
    int? cost = 0;
    for (final u in selected) {
      if (u.cost == null) {
        cost = null;
        break;
      }
      cost = cost! + u.cost!;
    }
    if (cost != null) {
      for (final l in quantityLines) {
        final value = _projected['stock/${l.productId}']?.data['cost'];
        if (value == null) {
          cost = null;
          break;
        }
        cost = cost! + (intValue(value) * l.quantity).round();
      }
    }
    return _queue(
      'sale',
      'Xuất bán ${selected.length} đơn vị${quantityLines.isEmpty ? '' : ' và ${quantityLines.length} vật tư'}',
      changes,
      meta: {
        'total': total,
        'customer': customer.trim(),
        'cost': cost,
        'unitIds': unitIds,
        'quantityLines': quantityLines.map((e) => e.toJson()).toList(),
      },
    );
  });

  Future<void> returnSale(String eventId) => _change(() {
    final sale = events
        .where((e) => e.id == eventId && e.kind == 'sale')
        .firstOrNull;
    if (sale == null) {
      throw const InventoryException('Không tìm thấy phiếu bán gốc.');
    }
    if (sale.status == 'conflict' || sale.status == 'cancelled') {
      throw const InventoryException('Phiếu bán chưa hợp lệ để hoàn hàng.');
    }
    if (events.any(
      (e) =>
          e.kind == 'return' &&
          e.meta['returnOf'] == eventId &&
          e.status != 'cancelled' &&
          e.status != 'conflict',
    )) {
      throw const InventoryException('Phiếu này đã được hoàn hàng.');
    }
    final ids = List<String>.from(
      sale.meta['unitIds'] as List? ?? sale.unitIds,
    );
    final selected = _selectedUnits(ids, status: 'sold');
    final mutations = selected
        .map((u) => _patch('units', u.id, {'status': 'available'}))
        .toList();
    for (final raw in sale.meta['quantityLines'] as List? ?? []) {
      final line = QuantityLine.fromJson(jsonMap(raw));
      final stock = _need('stock', line.productId);
      mutations.add(
        _patch('stock', line.productId, {
          'quantity': doubleValue(stock.data['quantity']) + line.quantity,
        }),
      );
    }
    _queue(
      'return',
      'Hoàn phiếu bán ${eventId.substring(0, 8)}',
      mutations,
      meta: {
        'returnOf': eventId,
        'total': sale.meta['total'],
        'cost': sale.meta['cost'],
      },
    );
  });

  Future<String> createAssembly({
    required String name,
    String? productId,
    List<QuantityLine> quantityLines = const [],
    String? templateId,
    List<QuantityLine> templateLines = const [],
    int laborCost = 0,
    int salePrice = 0,
    String? imagePath,
  }) => _change(() {
    if (name.trim().isEmpty) {
      throw const InventoryException('Nhập tên bình hoa.');
    }
    _nonnegative(laborCost, 'Tiền công');
    _nonnegative(salePrice, 'Giá bán');
    _validateQuantityLines(quantityLines);
    if (productId != null && productById(productId)?.isSerialized != true) {
      throw const InventoryException(
        'Thành phẩm phải dùng SKU quản lý từng UID.',
      );
    }
    final id = _uuid.v4();
    final a = FlowerAssembly(
      id: id,
      name: name.trim(),
      productId: productId,
      quantityLines: quantityLines,
      templateId: templateId,
      templateLines: templateLines,
      laborCost: laborCost,
      salePrice: salePrice,
    );
    _queue('reserve', 'Tạo phiếu cắm ${a.name}', [
      _mutation('assemblies', id, a.toJson()),
    ]);
    return id;
  });
  Future<void> updateAssembly(FlowerAssembly value) => _change(() {
    final a = assemblyById(value.id);
    if (a == null || !a.isEditable) {
      throw const InventoryException('Chỉ sửa phiếu cắm đang thực hiện.');
    }
    if (a.revision != value.revision) {
      throw const InventoryException(
        'Phiếu cắm đã thay đổi. Mở lại trước khi lưu.',
      );
    }
    if (value.name.trim().isEmpty) {
      throw const InventoryException('Nhập tên bình hoa.');
    }
    _nonnegative(value.laborCost, 'Tiền công');
    _nonnegative(value.salePrice, 'Giá bán');
    _validateQuantityLines(value.quantityLines);
    _queue('reserve', 'Sửa phiếu cắm ${value.name}', [
      _patch('assemblies', value.id, {
        ...value.toJson(),
        'status': a.status,
        'unitIds': a.unitIds,
        'outputUnitId': a.outputUnitId,
        'imagePath': null,
      }),
    ]);
  });
  Future<void> reserveUnits({
    required String assemblyId,
    required List<String> unitIds,
  }) => _change(() {
    final a = assemblyById(assemblyId);
    if (a == null || !a.isEditable) {
      throw const InventoryException('Phiếu cắm không còn nhận nguyên liệu.');
    }
    if (unitIds.isEmpty) {
      throw const InventoryException('Quét ít nhất một UID.');
    }
    if (a.unitIds.any(unitIds.contains)) {
      throw const InventoryException('UID này đã nằm trong phiếu cắm.');
    }
    final selected = _selectedUnits(unitIds);
    final mutations = selected
        .map(
          (u) => _patch('units', u.id, {
            'status': 'reserved',
            'assemblyId': assemblyId,
          }),
        )
        .toList();
    mutations.add(
      _patch('assemblies', assemblyId, {
        'status': 'active',
        'unitIds': [...a.unitIds, ...unitIds],
      }),
    );
    _queue(
      'reserve',
      'Lấy ${unitIds.length} nguyên liệu: ${a.name}',
      mutations,
    );
  });
  Future<void> releaseUnits({
    required String assemblyId,
    required List<String> unitIds,
  }) => _change(() {
    final a = assemblyById(assemblyId);
    if (a == null || !a.isEditable) {
      throw const InventoryException('Phiếu cắm không còn sửa được.');
    }
    if (unitIds.isEmpty) {
      throw const InventoryException('Chọn nguyên liệu cần trả lại.');
    }
    final selected = _selectedUnits(unitIds, status: 'reserved');
    if (selected.any(
      (u) => u.assemblyId != assemblyId || !a.unitIds.contains(u.id),
    )) {
      throw const InventoryException('Nguyên liệu không thuộc phiếu cắm này.');
    }
    _queue('release', 'Trả ${selected.length} nguyên liệu: ${a.name}', [
      ...selected.map(
        (u) =>
            _patch('units', u.id, {'status': 'available', 'assemblyId': null}),
      ),
      _patch('assemblies', assemblyId, {
        'unitIds': a.unitIds.where((id) => !unitIds.contains(id)).toList(),
      }),
    ]);
  });
  Future<StockUnit> completeAssembly(String assemblyId) => _change(() {
    final a = assemblyById(assemblyId);
    if (a == null || !a.isEditable) {
      throw const InventoryException(
        'Phiếu cắm đã hoàn thành hoặc không tồn tại.',
      );
    }
    if (a.unitIds.isEmpty) {
      throw const InventoryException(
        'Cần quét bình và nguyên liệu trước khi hoàn thành.',
      );
    }
    final selected = _selectedUnits(a.unitIds, status: 'reserved');
    if (selected.any((u) => u.assemblyId != a.id)) {
      throw const InventoryException('Có nguyên liệu thuộc phiếu cắm khác.');
    }
    final cost = assemblyCost(a);
    final mutations =
        selected
            .map((u) => _patch('units', u.id, {'status': 'assembled'}))
            .toList()
          ..addAll(_consumeQuantities(a.quantityLines));
    var productId = a.productId;
    if (productId == null) {
      productId = _uuid.v4();
      final product = Product(
        id: productId,
        sku: 'TP-${productId.substring(0, 8).toUpperCase()}',
        name: a.name,
        category: 'Thành phẩm',
        unit: 'Bình',
        salePrice: a.salePrice,
        imageId: a.imageId,
      );
      mutations.add(_mutation('products', productId, product.toJson()));
    } else {
      final p = productById(productId);
      if (p == null || !p.isSerialized || p.archived) {
        throw const InventoryException('SKU thành phẩm không hợp lệ.');
      }
    }
    final uid = _uuid.v4();
    final output = StockUnit(
      id: uid,
      code: _unitCode(productById(productId)?.sku ?? 'TP', uid),
      productId: productId,
      cost: cost,
      location: 'Kệ thành phẩm',
      batchId: a.id,
      receivedAt: DateTime.now().toUtc(),
    );
    mutations.add(_mutation('units', uid, output.toJson()));
    mutations.add(
      _patch('assemblies', assemblyId, {
        'status': 'completed',
        'productId': productId,
        'outputUnitId': uid,
        'cost': cost,
      }),
    );
    _queue(
      'assembly',
      'Hoàn thành ${a.name}',
      mutations,
      meta: {'assemblyId': a.id, 'cost': cost, 'outputUnitId': uid},
    );
    return output;
  });
  Future<void> disassemble({
    required String assemblyId,
    List<String> damagedUnitIds = const [],
    bool recoverQuantity = false,
  }) => _change(() {
    final a = assemblyById(assemblyId);
    if (a == null || a.status != 'completed' || a.outputUnitId == null) {
      throw const InventoryException(
        'Chỉ tháo bình thành phẩm đang có trong kho.',
      );
    }
    final output = _selectedUnits([a.outputUnitId!]).single;
    if (damagedUnitIds.any((id) => !a.unitIds.contains(id))) {
      throw const InventoryException('Nguyên liệu hỏng không thuộc bình này.');
    }
    final components = _selectedUnits(a.unitIds, status: 'assembled');
    if (components.any((u) => u.assemblyId != a.id)) {
      throw const InventoryException(
        'Liên kết nguyên liệu không khớp. Cần đối soát trước.',
      );
    }
    final mutations = <EntityMutation>[
      _patch('units', output.id, {'status': 'disposed'}),
      _patch('assemblies', a.id, {'status': 'dismantled'}),
    ];
    mutations.addAll(
      components.map(
        (u) => _patch('units', u.id, {
          'status': damagedUnitIds.contains(u.id) ? 'damaged' : 'available',
          'assemblyId': null,
        }),
      ),
    );
    if (recoverQuantity) {
      for (final line in a.quantityLines) {
        final stock = _need('stock', line.productId);
        mutations.add(
          _patch('stock', line.productId, {
            'quantity': doubleValue(stock.data['quantity']) + line.quantity,
          }),
        );
      }
    }
    _queue(
      'dismantle',
      'Tháo bình ${a.name}',
      mutations,
      meta: {
        'damagedUnitIds': damagedUnitIds,
        'recoverQuantity': recoverQuantity,
      },
    );
  });
  Future<void> moveUnit({required String unitId, required String location}) =>
      _change(() {
        if (location.trim().isEmpty) {
          throw const InventoryException('Nhập vị trí mới.');
        }
        final u = unitById(unitId);
        if (u == null || u.status != 'available') {
          throw const InventoryException(
            'Chỉ điều chuyển hàng đang trong kho.',
          );
        }
        _queue('move', 'Chuyển ${u.code} tới ${location.trim()}', [
          _patch('units', unitId, {'location': location.trim()}),
        ]);
      });
  Future<void> markDamaged({required String unitId, required String reason}) =>
      _change(() {
        if (reason.trim().isEmpty) {
          throw const InventoryException('Cần ghi lý do hư hỏng.');
        }
        final u = _selectedUnits([unitId]).single;
        _queue(
          'adjust',
          'Ghi nhận hỏng ${u.code}',
          [
            _patch('units', unitId, {'status': 'damaged'}),
          ],
          meta: {'reason': reason},
        );
      });
  Future<void> reconcileStocktake({
    required List<String> missingUnitIds,
    required List<String> foundUnitIds,
    required String note,
  }) => _change(() {
    if (note.trim().isEmpty) {
      throw const InventoryException('Cần ghi chú đối soát kiểm kê.');
    }
    if (missingUnitIds.toSet().intersection(foundUnitIds.toSet()).isNotEmpty) {
      throw const InventoryException(
        'Một UID không thể vừa thiếu vừa tìm thấy.',
      );
    }
    final missing = _selectedUnits(missingUnitIds);
    final found = _selectedUnits(foundUnitIds, status: 'damaged');
    _queue(
      'stocktake',
      'Đối soát kiểm kê: ${missing.length} thiếu, ${found.length} thu hồi',
      [
        ...missing.map((u) => _patch('units', u.id, {'status': 'damaged'})),
        ...found.map((u) => _patch('units', u.id, {'status': 'available'})),
      ],
      meta: {
        'reason': note,
        'missingUnitIds': missingUnitIds,
        'foundUnitIds': foundUnitIds,
      },
    );
  });
  Future<void> adjustQuantity({
    required String productId,
    required double actualQuantity,
    required String reason,
  }) => _change(() {
    _nonnegative(actualQuantity, 'Tồn thực tế');
    if (reason.trim().isEmpty) {
      throw const InventoryException('Nhập lý do điều chỉnh.');
    }
    if (productById(productId)?.isSerialized != false) {
      throw const InventoryException(
        'Hàng quản lý UID cần kiểm kê theo từng mã.',
      );
    }
    final stock = _projected['stock/$productId'];
    _queue(
      'stocktake',
      'Kiểm kê ${productById(productId)!.name}: $actualQuantity',
      [
        _mutation('stock', productId, {
          'productId': productId,
          'quantity': actualQuantity,
          'cost': stock?.data['cost'],
        }),
      ],
      meta: {
        'reason': reason,
        'before': stock?.data['quantity'] ?? 0,
        'after': actualQuantity,
      },
    );
  });
  Future<void> saveTemplate(AssemblyTemplate template) => _change(() {
    if (template.name.trim().isEmpty || template.lines.isEmpty) {
      throw const InventoryException(
        'Mẫu cắm cần tên và danh sách nguyên liệu.',
      );
    }
    _nonnegative(template.laborCost, 'Tiền công');
    _nonnegative(template.salePrice, 'Giá bán');
    final seen = <String>{};
    for (final line in template.lines) {
      final product = productById(line.productId);
      if (product == null || product.archived || !seen.add(line.productId)) {
        throw const InventoryException(
          'Nguyên liệu mẫu không hợp lệ hoặc bị lặp.',
        );
      }
      _positive(line.quantity, 'Định mức');
      if (product.isSerialized &&
          line.quantity != line.quantity.roundToDouble()) {
        throw const InventoryException(
          'Định mức hoa/bình theo UID phải là số nguyên.',
        );
      }
    }
    final id = template.id.isEmpty ? _uuid.v4() : template.id;
    if ((_projected['templates/$id']?.revision ?? 0) != template.revision) {
      throw const InventoryException(
        'Mẫu cắm đã thay đổi. Mở lại trước khi sửa.',
      );
    }
    _queue('template', 'Lưu mẫu ${template.name}', [
      _mutation('templates', id, {...template.toJson(), 'id': id}),
    ]);
  });
  Future<String> createFromTemplate(String templateId) async {
    final e = _need('templates', templateId);
    final template = AssemblyTemplate.fromJson(e.data, revision: e.revision);
    // The template suggests SKU quantities only. Actual serialized units must
    // still be physically scanned; no arbitrary unit is silently consumed.
    return createAssembly(
      name: template.name,
      templateId: template.id,
      templateLines: template.lines,
      quantityLines: template.lines
          .where((l) => productById(l.productId)?.isSerialized == false)
          .toList(),
      laborCost: template.laborCost,
      salePrice: template.salePrice,
    );
  }

  Uint8List? imageBytes(String? imageId) {
    if (imageId == null || _state.images[imageId] is! Map) return null;
    final value = (_state.images[imageId] as Map)['dataBase64'];
    return value is String ? base64Decode(value) : null;
  }

  Future<void> attachProductImage({
    required String productId,
    required Uint8List bytes,
    required String mimeType,
  }) => _attachImage('products', productId, bytes, mimeType);
  Future<void> attachAssemblyImage({
    required String assemblyId,
    required Uint8List bytes,
    required String mimeType,
  }) => _attachImage('assemblies', assemblyId, bytes, mimeType);
  Future<void> _attachImage(
    String collection,
    String id,
    Uint8List bytes,
    String mimeType,
  ) => _change(() {
    _need(collection, id);
    if (!const ['image/jpeg', 'image/png', 'image/webp'].contains(mimeType) ||
        bytes.isEmpty ||
        bytes.length > 1500000) {
      throw const InventoryException('Ảnh JPG, PNG hoặc WebP tối đa 1,5 MB.');
    }
    final imageId = _uuid.v4();
    _state.images[imageId] = {
      'mimeType': mimeType,
      'dataBase64': base64Encode(bytes),
      'pending': !isDemo,
    };
    if (collection == 'assemblies' && assemblyById(id)?.isEditable != true) {
      throw const InventoryException(
        'Ảnh phiếu hoàn thành được quản lý qua SKU thành phẩm.',
      );
    }
    _queue(collection == 'products' ? 'product' : 'reserve', 'Cập nhật ảnh', [
      _patch(collection, id, {'imageId': imageId, 'imagePath': null}),
    ]);
  });

  Future<void> configureSync({
    required String url,
    required String token,
  }) async {
    if (isDemo) {
      throw const InventoryException(
        'Thoát dữ liệu mẫu trước khi kết nối kho thật.',
      );
    }
    if (_isSyncing) {
      throw const InventoryException('Đợi lần đồng bộ hiện tại kết thúc.');
    }
    final cleanUrl = url.trim(), cleanToken = token.trim();
    if (!GoogleSyncTransport.validEndpoint(cleanUrl)) {
      throw const InventoryException(
        'Nhập URL Apps Script HTTPS kết thúc bằng /exec.',
      );
    }
    if (cleanToken.length < 32) {
      throw const InventoryException('Khóa thiết bị phải có ít nhất 32 ký tự.');
    }
    if (settings.url.isNotEmpty &&
        settings.url != cleanUrl &&
        (_state.cursor > 0 || _state.outbox.isNotEmpty)) {
      throw const InventoryException(
        'Kho này đã gắn với một máy chủ. Không đổi URL sang kho khác khi còn dữ liệu.',
      );
    }
    final ping = await _transport.request(
      url: cleanUrl,
      body: {'action': 'ping', 'deviceId': deviceId, 'token': cleanToken},
    );
    final warehouseId = ping['warehouseId'];
    if (warehouseId is! String || warehouseId.isEmpty) {
      throw const InventoryException(
        'Máy chủ chưa trả mã kho. Cập nhật backend trước khi kết nối.',
      );
    }
    if (_state.settings['warehouseId'] != null &&
        _state.settings['warehouseId'] != warehouseId) {
      throw const InventoryException(
        'Mã kho Google khác với dữ liệu hiện có. Dừng kết nối để tránh trộn hai kho.',
      );
    }
    await _vault.writeToken(cleanToken);
    _token = cleanToken;
    await _write(() {
      _state.settings['url'] = cleanUrl;
      _state.settings['warehouseId'] = warehouseId;
      _lastError = null;
    });
    _startPolling();
    await syncNow();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    if (!isDemo && _foreground) {
      _pollTimer = Timer.periodic(
        Duration(seconds: settings.pollSeconds.clamp(30, 600)),
        (_) {
          if (settings.isConfigured) unawaited(syncNow());
        },
      );
    }
  }

  void setForeground(bool value) {
    _foreground = value;
    _startPolling();
    if (!value) _retryTimer?.cancel();
    if (value && !isDemo && settings.isConfigured) unawaited(syncNow());
  }

  Future<void> syncNow() {
    if (_activeSync != null) return _activeSync!;
    if (isDemo || !settings.isConfigured) {
      _notify();
      return Future<void>.value();
    }
    _activeSync = _performSync().whenComplete(() {
      _activeSync = null;
      if (!_disposed &&
          !isDemo &&
          _lastStockSyncSucceeded &&
          pendingCount > 0) {
        // A user may queue a new transaction while the last pull is in flight.
        // Drain it immediately rather than waiting for the foreground poll.
        scheduleMicrotask(() => unawaited(syncNow()));
      }
    });
    return _activeSync!;
  }

  Future<JsonMap> _request(JsonMap body) async {
    final reply = await _transport.request(
      url: settings.url,
      body: {...body, 'deviceId': deviceId, 'token': _token},
    );
    if (reply['warehouseId'] != _state.settings['warehouseId']) {
      throw const SyncException(
        'WAREHOUSE_CHANGED',
        'Mã kho Google đã thay đổi. Dừng đồng bộ để tránh trộn dữ liệu.',
      );
    }
    return reply;
  }

  Future<void> _performSync() async {
    _isSyncing = true;
    _lastStockSyncSucceeded = false;
    _lastError = null;
    _retryTimer?.cancel();
    _notify();
    try {
      await _pullAll();
      await _write(() {
        _reconcilePending();
      });
      // A bounded pass keeps a family shop responsive even after a long outage.
      for (var count = 0; count < 200; count++) {
        final tx = _state.outbox
            .where((e) => e.status == 'pending')
            .firstOrNull;
        if (tx == null) break;
        try {
          final reply = await _request({
            'action': 'commit',
            'transaction': tx.toWire(),
          });
          final event = StockEvent.fromJson(jsonMap(reply['event']));
          if (event.id != tx.id) {
            throw const SyncException(
              'BAD_ACK',
              'Máy chủ trả mã xác nhận không khớp. Giao dịch vẫn được giữ để gửi lại.',
              retryable: true,
            );
          }
          await _write(() {
            _applyEvent(event);
            _reconcilePending();
          });
        } on SyncException catch (e) {
          if (e.retryable ||
              const [
                'AUTH',
                'UNAUTHORIZED',
                'FORBIDDEN',
                'INVALID_TOKEN',
                'DEVICE_REVOKED',
                'WAREHOUSE_CHANGED',
                'NOT_CONFIGURED',
                'INVALID_URL',
                'INVALID_RESPONSE',
                'REDIRECT',
                'REDIRECT_HOST',
              ].contains(e.code)) {
            rethrow;
          }
          await _write(() {
            final index = _state.outbox.indexWhere((item) => item.id == tx.id);
            if (index >= 0) {
              _state.outbox[index] = tx.withStatus('conflict', e.message);
            }
            _reconcilePending();
          });
        }
      }
      await _pullAll();
      // Images have a separate retry queue. A failed photo transfer must never
      // prevent an otherwise valid stock transaction from being confirmed.
      try {
        await _uploadImages();
        await _downloadImages();
      } on SyncException catch (e) {
        _lastError = 'Tồn kho đã đồng bộ; ảnh còn chờ: ${e.message}';
        if (e.retryable) _scheduleRetry();
      }
      await _write(() {
        _reconcilePending();
        _state.lastSync = DateTime.now().toUtc();
      });
      _lastStockSyncSucceeded = true;
      if (_lastError == null) _failures = 0;
    } on SyncException catch (e) {
      _lastError = e.message;
      if (e.retryable) _scheduleRetry();
    } catch (_) {
      _lastError = 'Chưa hoàn tất đồng bộ. Dữ liệu cục bộ và các phiếu chờ vẫn được giữ.';
      _scheduleRetry();
    } finally {
      _isSyncing = false;
      _notify();
    }
  }

  void _scheduleRetry() {
    _failures = math.min(_failures + 1, 6);
    final seconds =
        math.min(300, (1 << _failures) * 2) + math.Random().nextInt(4);
    if (!_disposed && _foreground) {
      _retryTimer = Timer(Duration(seconds: seconds), () {
        if (!_disposed) unawaited(syncNow());
      });
    }
  }

  Future<void> _pullAll() async {
    var more = true;
    var pages = 0;
    while (more) {
      if (++pages > 1000) {
        throw const SyncException(
          'TOO_MANY_PAGES',
          'Có nhiều dữ liệu cần tải. Đồng bộ lại để tiếp tục.',
          retryable: true,
        );
      }
      final after = _state.cursor;
      final reply = await _request({
        'action': 'pull',
        'after': after,
        'limit': 100,
      });
      final incoming = (reply['events'] as List)
          .map((e) => StockEvent.fromJson(jsonMap(e)))
          .toList();
      final cursor = intValue(reply['cursor']);
      more = reply['hasMore'] == true;
      await _write(() {
        var expected = after;
        for (final e in incoming) {
          if (e.seq != expected + 1) {
            throw const SyncException(
              'FEED_GAP',
              'Thiếu một giao dịch trên máy chủ; dừng để tránh lệch tồn kho.',
            );
          }
          expected = e.seq;
          _applyEvent(e);
        }
        if (cursor != expected || (more && incoming.isEmpty)) {
          throw const SyncException(
            'BAD_CURSOR',
            'Dữ liệu đồng bộ chưa liên tục; chưa cập nhật mốc tải.',
          );
        }
        _state.cursor = cursor;
      });
    }
  }

  void _applyEvent(StockEvent e) {
    for (final record in e.changes) {
      final old = _state.confirmed[record.key];
      if (old == null || record.revision > old.revision) {
        _state.confirmed[record.key] = record;
      }
    }
    if (!_state.events.any((item) => item.id == e.id)) _state.events.add(e);
    _state.outbox.removeWhere((item) => item.id == e.id);
    // Only pull advances the cursor. A direct ACK can be ahead of unseen
    // transactions from other devices and must never skip those transactions.
  }

  void _reconcilePending() {
    final projection = Map<String, EntityRecord>.from(_state.confirmed);
    for (var i = 0; i < _state.outbox.length; i++) {
      final tx = _state.outbox[i];
      if (tx.status != 'pending') continue;
      final failedDependency = (tx.meta['dependsOn'] as List? ?? []).any(
        (id) => _state.outbox.any(
          (prior) => prior.id == id && prior.status != 'pending',
        ),
      );
      if (failedDependency ||
          tx.mutations.any(
            (m) => (projection[m.key]?.revision ?? 0) != m.baseRevision,
          )) {
        _state.outbox[i] = tx.withStatus(
          'conflict',
          'Dữ liệu đã thay đổi trên thiết bị khác hoặc phiếu trước đó chưa hợp lệ. Kiểm tra thực tế và lập phiếu mới.',
        );
      } else {
        for (final m in tx.mutations) {
          projection[m.key] = m.result;
        }
      }
    }
  }

  Future<void> _uploadImages() async {
    for (final id in _state.images.keys.toList()) {
      final entry = jsonMap(_state.images[id]);
      if (entry['pending'] != true) continue;
      await _request({
        'action': 'uploadImage',
        'imageId': id,
        'mimeType': entry['mimeType'],
        'dataBase64': entry['dataBase64'],
      });
      await _write(() {
        (_state.images[id] as Map)['pending'] = false;
      });
    }
  }

  Future<void> _downloadImages() async {
    final ids = _state.confirmed.values
        .map((e) => e.data['imageId'])
        .whereType<String>()
        .toSet();
    for (final id in ids.where((id) => !_state.images.containsKey(id))) {
      final response = await _request({'action': 'getImage', 'imageId': id});
      final image = jsonMap(response['image']);
      await _write(() {
        _state.images[id] = {
          'mimeType': image['mimeType'],
          'dataBase64': image['dataBase64'],
          'pending': false,
        };
      });
    }
  }

  Future<void> dismissConflict(String transactionId) => _write(() {
    final index = _state.outbox.indexWhere((t) => t.id == transactionId);
    if (index < 0 || _state.outbox[index].status != 'conflict') {
      throw const InventoryException(
        'Chỉ đóng được giao dịch đang cần đối soát.',
      );
    }
    // Retain the rejected transaction in the audit trail; never delete it.
    _state.outbox[index] = _state.outbox[index].withStatus(
      'cancelled',
      'Đã đối soát và đóng phiếu trên thiết bị.',
    );
    _reconcilePending();
  });

  Future<void> loadDemo() async {
    if (_isSyncing) {
      throw const InventoryException(
        'Đợi đồng bộ hoàn tất trước khi mở dữ liệu mẫu.',
      );
    }
    await _writeTail;
    _isDemo = true;
    _pollTimer?.cancel();
    _retryTimer?.cancel();
    _store = MemoryInventoryStore();
    _state = LocalSnapshot(
      settings: {'deviceId': 'demo-device', 'shopName': 'Kho Hoa Gia Đình'},
    );
    _seedDemo();
    await _store.save(_state);
    _lastError = null;
    _notify();
  }

  Future<void> exitDemo() async {
    await _writeTail;
    _store = _productionStore;
    _state = await _store.load();
    _isDemo = false;
    _lastError = null;
    _startPolling();
    _notify();
    if (settings.isConfigured) unawaited(syncNow());
  }

  String exportBackup() =>
      const JsonEncoder.withIndent('  ').convert(_state.toJson());
  String exportCsv() {
    String cell(Object? value) =>
        '"${(value ?? '').toString().replaceAll('"', '""')}"';
    final rows = <List<Object?>>[
      [
        'SKU',
        'Tên sản phẩm',
        'Đơn vị',
        'Tồn xác nhận',
        'Chờ thay đổi',
        'Tồn dự kiến',
        'Đang cắm',
        'Giá bán',
      ],
    ];
    for (final p in products) {
      final s = stockFor(p.id);
      rows.add([
        p.sku,
        p.name,
        p.unit,
        s.confirmed,
        s.pending,
        s.projected,
        s.reserved,
        p.salePrice,
      ]);
    }
    return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }

  Future<void> restoreBackup(String content) async {
    if (_isSyncing || isDemo) {
      throw const InventoryException(
        'Thoát dữ liệu mẫu và đợi đồng bộ trước khi phục hồi.',
      );
    }
    if (_state.confirmed.isNotEmpty || _state.outbox.isNotEmpty) {
      throw const InventoryException(
        'Chỉ phục hồi vào kho cục bộ trống để tránh ghi đè dữ liệu hiện có.',
      );
    }
    final raw = jsonMap(jsonDecode(content));
    if (raw['format'] != 'nxd-inventory-backup' || raw['version'] != 1) {
      throw const InventoryException('File sao lưu không đúng định dạng.');
    }
    final restored = LocalSnapshot.fromJson(raw);
    // Restoring a device backup preserves its transaction/device IDs. Reusing
    // the same physical identity on two active devices is not supported.
    await _vault.deleteToken();
    _token = null;
    await _write(() {
      _state = restored;
    });
    _lastError = 'Đã phục hồi. Nhập lại khóa thiết bị; không dùng đồng thời bản sao thiết bị cũ.';
    _notify();
  }

  void _seedDemo() {
    final now = DateTime.now().toUtc();
    const items = [
      Product(
        id: 'demo-hht',
        sku: 'HHT',
        name: 'Hoa hồng trắng',
        category: 'Hoa giả',
        salePrice: 30000,
        lowStock: 5,
      ),
      Product(
        id: 'demo-hhd',
        sku: 'HHD',
        name: 'Hoa hồng đỏ',
        category: 'Hoa giả',
        salePrice: 30000,
        lowStock: 5,
      ),
      Product(
        id: 'demo-binh',
        sku: 'BSTT',
        name: 'Bình sứ trắng tròn',
        category: 'Bình hoa',
        unit: 'Cái',
        salePrice: 120000,
        lowStock: 3,
      ),
      Product(
        id: 'demo-la',
        sku: 'CLT',
        name: 'Cành lá trang trí',
        category: 'Phụ kiện',
        salePrice: 15000,
        lowStock: 5,
      ),
      Product(
        id: 'demo-xop',
        sku: 'XOP',
        name: 'Xốp cắm hoa',
        category: 'Phụ kiện',
        unit: 'Miếng',
        trackingMode: 'quantity',
        salePrice: 20000,
        lowStock: 5,
      ),
      Product(
        id: 'demo-tp',
        sku: 'BHHM',
        name: 'Bình hoa hồng mix',
        category: 'Thành phẩm',
        unit: 'Bình',
        salePrice: 450000,
        lowStock: 2,
      ),
    ];
    void put(String collection, String id, JsonMap data) {
      final e = EntityRecord(
        collection: collection,
        id: id,
        revision: 1,
        data: data,
      );
      _state.confirmed[e.key] = e;
    }

    for (final p in items) {
      put('products', p.id, p.toJson());
    }
    final counts = [24, 18, 7, 12];
    final costs = [15000, 15000, 60000, 5000];
    for (var i = 0; i < counts.length; i++) {
      final p = items[i];
      for (var n = 1; n <= counts[i]; n++) {
        final id = '${p.id}-$n';
        final u = StockUnit(
          id: id,
          code: '${p.sku}-${n.toString().padLeft(6, '0')}',
          productId: p.id,
          cost: costs[i],
          location: i == 2 ? 'Kệ B-01' : 'Kệ A-01',
          batchId: 'LH-MAU-01',
          receivedAt: now.subtract(const Duration(days: 3)),
        );
        put('units', id, u.toJson());
      }
    }
    put('stock', 'demo-xop', {
      'id': 'demo-xop',
      'productId': 'demo-xop',
      'quantity': 15.0,
      'cost': 10000,
    });
    const recipe = AssemblyTemplate(
      id: 'demo-template',
      name: 'Bình hồng trắng thanh lịch',
      lines: [
        QuantityLine(productId: 'demo-hht', quantity: 5),
        QuantityLine(productId: 'demo-binh', quantity: 1),
        QuantityLine(productId: 'demo-la', quantity: 3),
        QuantityLine(productId: 'demo-xop', quantity: 1),
      ],
      laborCost: 50000,
      salePrice: 450000,
    );
    put('templates', recipe.id, recipe.toJson());
    _state.events.add(
      StockEvent(
        id: 'demo-receipt',
        kind: 'receipt',
        label: 'Nhập kho hoa và bình đầu kỳ',
        createdAt: now.subtract(const Duration(hours: 2)),
        deviceId: deviceId,
        changes: _state.confirmed.values
            .where((e) => e.collection == 'units')
            .toList(),
      ),
    );
    _state.events.add(
      StockEvent(
        id: 'demo-template-event',
        kind: 'template',
        label: 'Tạo mẫu bình hồng trắng thanh lịch',
        createdAt: now.subtract(const Duration(minutes: 25)),
        deviceId: deviceId,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }
}
