import 'dart:convert';

import '../domain/models.dart';

class LocalSnapshot {
  LocalSnapshot({
    Map<String, EntityRecord>? confirmed,
    List<InventoryTransaction>? outbox,
    List<StockEvent>? events,
    this.cursor = 0,
    JsonMap? settings,
    JsonMap? images,
    this.lastSync,
  }) : confirmed = confirmed ?? {},
       outbox = outbox ?? [],
       events = events ?? [],
       settings = settings ?? {},
       images = images ?? {};
  Map<String, EntityRecord> confirmed;
  List<InventoryTransaction> outbox;
  List<StockEvent> events;
  int cursor;
  JsonMap settings;
  JsonMap images;
  DateTime? lastSync;
  JsonMap toJson() => {
    'format': 'nxd-inventory-backup',
    'version': 1,
    'confirmed': confirmed.values.map((e) => e.toJson()).toList(),
    'outbox': outbox.map((e) => e.toJson()).toList(),
    'events': events.map((e) => e.toJson()).toList(),
    'cursor': cursor,
    'settings': settings,
    'images': images,
    'lastSync': lastSync?.toUtc().toIso8601String(),
  };
  factory LocalSnapshot.fromJson(JsonMap j) => LocalSnapshot(
    confirmed: {
      for (final raw in j['confirmed'] as List? ?? [])
        EntityRecord.fromJson(jsonMap(raw)).key: EntityRecord.fromJson(
          jsonMap(raw),
        ),
    },
    outbox: (j['outbox'] as List? ?? [])
        .map((e) => InventoryTransaction.fromJson(jsonMap(e)))
        .toList(),
    events: (j['events'] as List? ?? [])
        .map((e) => StockEvent.fromJson(jsonMap(e)))
        .toList(),
    cursor: intValue(j['cursor']),
    settings: j['settings'] is Map ? jsonMap(j['settings']) : {},
    images: j['images'] is Map ? jsonMap(j['images']) : {},
    lastSync: j['lastSync'] == null ? null : dateValue(j['lastSync']),
  );
  LocalSnapshot clone() =>
      LocalSnapshot.fromJson(jsonMap(jsonDecode(jsonEncode(toJson()))));
}

abstract class InventoryStore {
  Future<LocalSnapshot> load();

  /// Atomically saves the confirmed cache, outbox, events and cursor together.
  Future<void> save(LocalSnapshot snapshot);
  Future<void> close();
}

class MemoryInventoryStore implements InventoryStore {
  LocalSnapshot _data = LocalSnapshot();
  @override
  Future<LocalSnapshot> load() async => _data.clone();
  @override
  Future<void> save(LocalSnapshot snapshot) async {
    _data = snapshot.clone();
  }

  @override
  Future<void> close() async {}
}

abstract class TokenVault {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> deleteToken();
}

class MemoryTokenVault implements TokenVault {
  String? _token;
  @override
  Future<String?> readToken() async => _token;
  @override
  Future<void> writeToken(String token) async {
    _token = token;
  }

  @override
  Future<void> deleteToken() async {
    _token = null;
  }
}
