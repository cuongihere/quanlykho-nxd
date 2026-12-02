typedef JsonMap = Map<String, dynamic>;

JsonMap jsonMap(dynamic value) => Map<String, dynamic>.from(value as Map);
int intValue(dynamic value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;
double doubleValue(dynamic value, [double fallback = 0]) =>
    (value as num?)?.toDouble() ?? fallback;
DateTime dateValue(dynamic value) =>
    DateTime.tryParse(value?.toString() ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

class Product {
  const Product({
    this.id = '',
    required this.sku,
    required this.name,
    this.category = 'Hoa giả',
    this.unit = 'Cành',
    this.trackingMode = 'serialized',
    this.salePrice = 0,
    this.lowStock = 5,
    this.imagePath,
    this.imageId,
    this.description = '',
    this.archived = false,
    this.revision = 0,
  });
  final String id, sku, name, category, unit, trackingMode, description;
  final int salePrice, revision;
  final double lowStock;
  final String? imagePath, imageId;
  final bool archived;
  bool get isSerialized => trackingMode == 'serialized';
  JsonMap toJson() => {
    'id': id,
    'sku': sku,
    'name': name,
    'category': category,
    'unit': unit,
    'trackingMode': trackingMode,
    'salePrice': salePrice,
    'lowStock': lowStock,
    'imagePath': imagePath,
    'imageId': imageId,
    'description': description,
    'archived': archived,
  };
  factory Product.fromJson(JsonMap j, {int revision = 0}) => Product(
    id: j['id'] as String,
    sku: j['sku'] as String,
    name: j['name'] as String,
    category: j['category'] as String? ?? 'Hoa giả',
    unit: j['unit'] as String? ?? 'Cành',
    trackingMode: j['trackingMode'] as String? ?? 'serialized',
    salePrice: intValue(j['salePrice']),
    lowStock: doubleValue(j['lowStock'], 5),
    imagePath: j['imagePath'] as String?,
    imageId: j['imageId'] as String?,
    description: j['description'] as String? ?? '',
    archived: j['archived'] == true,
    revision: revision,
  );
  Product copyWith({
    String? id,
    String? sku,
    String? name,
    String? category,
    String? unit,
    String? trackingMode,
    int? salePrice,
    double? lowStock,
    String? imagePath,
    String? imageId,
    String? description,
    bool? archived,
    int? revision,
  }) => Product(
    id: id ?? this.id,
    sku: sku ?? this.sku,
    name: name ?? this.name,
    category: category ?? this.category,
    unit: unit ?? this.unit,
    trackingMode: trackingMode ?? this.trackingMode,
    salePrice: salePrice ?? this.salePrice,
    lowStock: lowStock ?? this.lowStock,
    imagePath: imagePath ?? this.imagePath,
    imageId: imageId ?? this.imageId,
    description: description ?? this.description,
    archived: archived ?? this.archived,
    revision: revision ?? this.revision,
  );
}

class StockUnit {
  const StockUnit({
    required this.id,
    required this.code,
    required this.productId,
    this.status = 'available',
    this.cost,
    this.location = '',
    this.batchId = '',
    this.assemblyId,
    required this.receivedAt,
    this.revision = 0,
  });
  final String id, code, productId, status, location, batchId;
  final int? cost;
  final String? assemblyId;
  final DateTime receivedAt;
  final int revision;
  bool get isAvailable => status == 'available';
  String get statusLabel => unitStatusLabel(status);
  JsonMap toJson() => {
    'id': id,
    'code': code,
    'productId': productId,
    'status': status,
    'cost': cost,
    'location': location,
    'batchId': batchId,
    'assemblyId': assemblyId,
    'receivedAt': receivedAt.toUtc().toIso8601String(),
  };
  factory StockUnit.fromJson(JsonMap j, {int revision = 0}) => StockUnit(
    id: j['id'] as String,
    code: j['code'] as String,
    productId: j['productId'] as String,
    status: j['status'] as String? ?? 'available',
    cost: j['cost'] == null ? null : intValue(j['cost']),
    location: j['location'] as String? ?? '',
    batchId: j['batchId'] as String? ?? '',
    assemblyId: j['assemblyId'] as String?,
    receivedAt: dateValue(j['receivedAt']),
    revision: revision,
  );
}

String unitStatusLabel(String status) =>
    const {
      'available': 'Trong kho',
      'reserved': 'Đang cắm hoa',
      'assembled': 'Thuộc thành phẩm',
      'sold': 'Đã bán',
      'damaged': 'Hư hỏng',
      'disposed': 'Đã thanh lý',
    }[status] ??
    status;

class QuantityLine {
  const QuantityLine({required this.productId, required this.quantity});
  final String productId;
  final double quantity;
  JsonMap toJson() => {'productId': productId, 'quantity': quantity};
  factory QuantityLine.fromJson(JsonMap j) => QuantityLine(
    productId: j['productId'] as String,
    quantity: doubleValue(j['quantity']),
  );
}

class FlowerAssembly {
  const FlowerAssembly({
    required this.id,
    required this.name,
    this.productId,
    this.outputUnitId,
    this.unitIds = const [],
    this.quantityLines = const [],
    this.templateId,
    this.templateLines = const [],
    this.status = 'draft',
    this.laborCost = 0,
    this.salePrice = 0,
    this.imagePath,
    this.imageId,
    this.revision = 0,
  });
  final String id, name, status;
  final String? productId, outputUnitId, imagePath, imageId, templateId;
  final List<String> unitIds;
  final List<QuantityLine> quantityLines;
  final List<QuantityLine> templateLines;
  final int laborCost, salePrice, revision;
  bool get isEditable => status == 'draft' || status == 'active';
  JsonMap toJson() => {
    'id': id,
    'name': name,
    'productId': productId,
    'outputUnitId': outputUnitId,
    'unitIds': unitIds,
    'quantityLines': quantityLines.map((e) => e.toJson()).toList(),
    'templateId': templateId,
    'templateLines': templateLines.map((e) => e.toJson()).toList(),
    'status': status,
    'laborCost': laborCost,
    'salePrice': salePrice,
    'imagePath': imagePath,
    'imageId': imageId,
  };
  factory FlowerAssembly.fromJson(JsonMap j, {int revision = 0}) =>
      FlowerAssembly(
        id: j['id'] as String,
        name: j['name'] as String,
        productId: j['productId'] as String?,
        outputUnitId: j['outputUnitId'] as String?,
        unitIds: List<String>.from(j['unitIds'] as List? ?? []),
        quantityLines: (j['quantityLines'] as List? ?? [])
            .map((e) => QuantityLine.fromJson(jsonMap(e)))
            .toList(),
        templateId: j['templateId'] as String?,
        templateLines: (j['templateLines'] as List? ?? [])
            .map((e) => QuantityLine.fromJson(jsonMap(e)))
            .toList(),
        status: j['status'] as String? ?? 'draft',
        laborCost: intValue(j['laborCost']),
        salePrice: intValue(j['salePrice']),
        imagePath: j['imagePath'] as String?,
        imageId: j['imageId'] as String?,
        revision: revision,
      );
  FlowerAssembly copyWith({
    String? name,
    String? productId,
    List<QuantityLine>? quantityLines,
    int? laborCost,
    int? salePrice,
    String? imagePath,
    String? imageId,
  }) => FlowerAssembly(
    id: id,
    name: name ?? this.name,
    productId: productId ?? this.productId,
    outputUnitId: outputUnitId,
    unitIds: unitIds,
    quantityLines: quantityLines ?? this.quantityLines,
    templateId: templateId,
    templateLines: templateLines,
    status: status,
    laborCost: laborCost ?? this.laborCost,
    salePrice: salePrice ?? this.salePrice,
    imagePath: imagePath ?? this.imagePath,
    imageId: imageId ?? this.imageId,
    revision: revision,
  );
}

class AssemblyTemplate {
  const AssemblyTemplate({
    this.id = '',
    required this.name,
    this.lines = const [],
    this.laborCost = 0,
    this.salePrice = 0,
    this.revision = 0,
  });
  final String id, name;
  final List<QuantityLine> lines;
  final int laborCost, salePrice, revision;
  JsonMap toJson() => {
    'id': id,
    'name': name,
    'lines': lines.map((e) => e.toJson()).toList(),
    'laborCost': laborCost,
    'salePrice': salePrice,
  };
  factory AssemblyTemplate.fromJson(JsonMap j, {int revision = 0}) =>
      AssemblyTemplate(
        id: j['id'] as String,
        name: j['name'] as String,
        lines: (j['lines'] as List? ?? [])
            .map((e) => QuantityLine.fromJson(jsonMap(e)))
            .toList(),
        laborCost: intValue(j['laborCost']),
        salePrice: intValue(j['salePrice']),
        revision: revision,
      );
}

class StockSummary {
  const StockSummary({
    required this.confirmed,
    required this.projected,
    this.reserved = 0,
    this.assembled = 0,
  });
  final double confirmed, projected, reserved, assembled;
  double get pending => projected - confirmed;
}

class EntityRecord {
  const EntityRecord({
    required this.collection,
    required this.id,
    required this.revision,
    required this.data,
  });
  final String collection, id;
  final int revision;
  final JsonMap data;
  String get key => '$collection/$id';
  JsonMap toJson() => {
    'collection': collection,
    'id': id,
    'revision': revision,
    'data': data,
  };
  factory EntityRecord.fromJson(JsonMap j) => EntityRecord(
    collection: j['collection'] as String,
    id: j['id'] as String,
    revision: intValue(j['revision']),
    data: jsonMap(j['data']),
  );
}

class EntityMutation {
  const EntityMutation({
    required this.collection,
    required this.id,
    required this.baseRevision,
    required this.data,
  });
  final String collection, id;
  final int baseRevision;
  final JsonMap data;
  String get key => '$collection/$id';
  EntityRecord get result => EntityRecord(
    collection: collection,
    id: id,
    revision: baseRevision + 1,
    data: data,
  );
  JsonMap toJson() => {
    'collection': collection,
    'id': id,
    'baseRevision': baseRevision,
    'data': data,
  };
  factory EntityMutation.fromJson(JsonMap j) => EntityMutation(
    collection: j['collection'] as String,
    id: j['id'] as String,
    baseRevision: intValue(j['baseRevision']),
    data: jsonMap(j['data']),
  );
}

class InventoryTransaction {
  const InventoryTransaction({
    required this.id,
    required this.deviceId,
    required this.type,
    required this.label,
    required this.occurredAt,
    required this.mutations,
    this.meta = const {},
    this.status = 'pending',
    this.error,
  });
  final String id, deviceId, type, label, status;
  final String? error;
  final DateTime occurredAt;
  final List<EntityMutation> mutations;
  final JsonMap meta;
  JsonMap toWire() => {
    'id': id,
    'deviceId': deviceId,
    'type': type,
    'label': label,
    'occurredAt': occurredAt.toUtc().toIso8601String(),
    'mutations': mutations.map((e) => e.toJson()).toList(),
    'meta': meta,
  };
  JsonMap toJson() => {...toWire(), 'status': status, 'error': error};
  factory InventoryTransaction.fromJson(JsonMap j) => InventoryTransaction(
    id: j['id'] as String,
    deviceId: j['deviceId'] as String,
    type: j['type'] as String,
    label: j['label'] as String,
    occurredAt: dateValue(j['occurredAt']),
    mutations: (j['mutations'] as List)
        .map((e) => EntityMutation.fromJson(jsonMap(e)))
        .toList(),
    meta: j['meta'] is Map ? jsonMap(j['meta']) : {},
    status: j['status'] as String? ?? 'pending',
    error: j['error'] as String?,
  );
  InventoryTransaction withStatus(String value, [String? message]) =>
      InventoryTransaction(
        id: id,
        deviceId: deviceId,
        type: type,
        label: label,
        occurredAt: occurredAt,
        mutations: mutations,
        meta: meta,
        status: value,
        error: message,
      );
}

class StockEvent {
  const StockEvent({
    required this.id,
    required this.kind,
    required this.label,
    required this.createdAt,
    this.status = 'confirmed',
    this.error,
    this.seq = 0,
    this.deviceId = '',
    this.changes = const [],
    this.meta = const {},
  });
  final String id, kind, label, status, deviceId;
  final String? error;
  final DateTime createdAt;
  final int seq;
  final List<EntityRecord> changes;
  final JsonMap meta;
  List<String> get unitIds =>
      changes.where((e) => e.collection == 'units').map((e) => e.id).toList();
  JsonMap toJson() => {
    'id': id,
    'type': kind,
    'label': label,
    'occurredAt': createdAt.toUtc().toIso8601String(),
    'status': status,
    'error': error,
    'seq': seq,
    'deviceId': deviceId,
    'changes': changes.map((e) => e.toJson()).toList(),
    'meta': meta,
  };
  factory StockEvent.fromJson(JsonMap j) => StockEvent(
    id: j['id'] as String,
    kind: j['type'] as String,
    label: j['label'] as String,
    createdAt: dateValue(j['occurredAt']),
    status: j['status'] as String? ?? 'confirmed',
    error: j['error'] as String?,
    seq: intValue(j['seq']),
    deviceId: j['deviceId'] as String? ?? '',
    changes: (j['changes'] as List? ?? [])
        .map((e) => EntityRecord.fromJson(jsonMap(e)))
        .toList(),
    meta: j['meta'] is Map ? jsonMap(j['meta']) : {},
  );
  factory StockEvent.pending(InventoryTransaction t) => StockEvent(
    id: t.id,
    kind: t.type,
    label: t.label,
    createdAt: t.occurredAt,
    status: t.status,
    error: t.error,
    deviceId: t.deviceId,
    changes: t.mutations.map((e) => e.result).toList(),
    meta: t.meta,
  );
}

class AppSettings {
  const AppSettings({
    this.url = '',
    this.shopName = 'Kho Hoa Gia Đình',
    this.deviceId = '',
    this.pollSeconds = 30,
    this.hasToken = false,
  });
  final String url, shopName, deviceId;
  final int pollSeconds;
  final bool hasToken;
  bool get isConfigured => url.isNotEmpty && hasToken;
  JsonMap toJson() => {
    'url': url,
    'shopName': shopName,
    'deviceId': deviceId,
    'pollSeconds': pollSeconds,
  };
  factory AppSettings.fromJson(JsonMap j, {bool hasToken = false}) =>
      AppSettings(
        url: j['url'] as String? ?? '',
        shopName: j['shopName'] as String? ?? 'Kho Hoa Gia Đình',
        deviceId: j['deviceId'] as String? ?? '',
        pollSeconds: intValue(j['pollSeconds'], 30),
        hasToken: hasToken,
      );
}

class InventoryException implements Exception {
  const InventoryException(this.message);
  final String message;
  @override
  String toString() => message;
}
