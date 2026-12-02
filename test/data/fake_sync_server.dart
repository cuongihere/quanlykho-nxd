import 'dart:convert';

import 'package:quanlykho_nxd/data/sync_transport.dart';
import 'package:quanlykho_nxd/domain/models.dart';

/// An independent, in-memory authority for testing message ordering, crash
/// recovery and multi-device conflicts. Apps Script domain rules have their own
/// Node tests; this fake deliberately implements no client internals.
class FakeSyncServer implements SyncTransport {
  final Map<String, EntityRecord> entities = {};
  final List<StockEvent> events = [];
  final Map<String, String> payloads = {};
  final Map<String, JsonMap> images = {};
  bool online = true,
      loseNextCommitAck = false,
      imageFailure = false,
      gapNextPull = false;
  String warehouseId = 'test-warehouse';
  int commitCalls = 0;

  @override
  Future<JsonMap> request({required String url, required JsonMap body}) async {
    if (!online) {
      throw const SyncException('NETWORK', 'offline', retryable: true);
    }
    JsonMap reply(JsonMap values) => {
      'ok': true,
      'warehouseId': warehouseId,
      ...values,
    };
    switch (body['action']) {
      case 'ping':
        return reply({});
      case 'pull':
        final after = intValue(body['after']);
        final selected = events
            .where((e) => e.seq > after)
            .take(intValue(body['limit'], 100))
            .toList();
        final eventMaps = selected.map((e) => e.toJson()).toList();
        if (gapNextPull && eventMaps.isNotEmpty) {
          eventMaps[0]['seq'] = after + 2;
          gapNextPull = false;
        }
        return reply({
          'events': eventMaps,
          'cursor': selected.isEmpty ? after : selected.last.seq,
          'hasMore':
              events.length > (selected.isEmpty ? after : selected.last.seq),
          'latestSeq': events.length,
        });
      case 'commit':
        commitCalls++;
        final raw = jsonMap(body['transaction']);
        final tx = InventoryTransaction.fromJson(raw);
        final prior = events.where((e) => e.id == tx.id).firstOrNull;
        if (prior != null) {
          if (payloads[tx.id] != jsonEncode(raw)) {
            throw const SyncException(
              'IDEMPOTENCY_CONFLICT',
              'same ID, different payload',
            );
          }
          return reply({'event': prior.toJson(), 'duplicate': true});
        }
        final staged = Map<String, EntityRecord>.from(entities);
        for (final m in tx.mutations) {
          if ((entities[m.key]?.revision ?? 0) != m.baseRevision) {
            throw const SyncException('REVISION_CONFLICT', 'stale version');
          }
          staged[m.key] = m.result;
        }
        final skus = <String>{};
        for (final p in staged.values.where(
          (e) => e.collection == 'products',
        )) {
          if (!skus.add((p.data['sku'] as String).toUpperCase())) {
            throw const SyncException('DUPLICATE_SKU', 'SKU exists');
          }
        }
        final event = StockEvent(
          id: tx.id,
          kind: tx.type,
          label: tx.label,
          createdAt: tx.occurredAt,
          seq: events.length + 1,
          deviceId: tx.deviceId,
          changes: tx.mutations.map((e) => e.result).toList(),
          meta: tx.meta,
        );
        entities.clear();
        entities.addAll(staged);
        events.add(event);
        payloads[tx.id] = jsonEncode(raw);
        if (loseNextCommitAck) {
          loseNextCommitAck = false;
          throw const SyncException(
            'NETWORK',
            'lost ACK after commit',
            retryable: true,
          );
        }
        return reply({'event': event.toJson(), 'duplicate': false});
      case 'uploadImage':
        if (imageFailure) {
          throw const SyncException(
            'NETWORK',
            'photo network failed',
            retryable: true,
          );
        }
        images[body['imageId'] as String] = {
          'id': body['imageId'],
          'mimeType': body['mimeType'],
          'dataBase64': body['dataBase64'],
        };
        return reply({'image': images[body['imageId']]});
      case 'getImage':
        final image = images[body['imageId']];
        if (image == null) {
          throw const SyncException('NOT_FOUND', 'image unavailable');
        }
        return reply({'image': image});
      default:
        throw const SyncException('INVALID_ACTION', 'unknown action');
    }
  }
}
