'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {harness, TOKEN} = require('./fake_gas.cjs');
const clone = (v) => JSON.parse(JSON.stringify(v));

function product(id, mode = 'serialized') { return {id, sku: id.toUpperCase(), name: `Sản phẩm ${id}`, unit: mode === 'serialized' ? 'Cành' : 'Miếng', trackingMode: mode, salePrice: 30000, lowStock: 3, category: 'hoa'}; }
function unit(id, productId = 'p1', cost = 15000) { return {id, productId, code: `HHT-${id}`, status: 'available', cost, assemblyId: null, location: 'Kệ A', batchId: 'LO-1', receivedAt: '2026-12-02T01:00:00Z'}; }
function setup() {
  const h = harness();
  assert.equal(h.commit('product', ['p1', 'p2', 'p3'].map((id) => h.mutate('products', id, product(id, id === 'p3' ? 'quantity' : 'serialized')))).result.ok, true);
  assert.equal(h.commit('receipt', [h.mutate('units', 'u1', unit('u1')), h.mutate('units', 'u2', unit('u2')), h.mutate('units', 'vase', unit('vase', 'p2', 60000)), h.mutate('stock', 'p3', {id: 'p3', productId: 'p3', quantity: 10, cost: 10000})]).result.ok, true);
  return h;
}
function activeAssembly(h) {
  const a = {id: 'a1', name: 'Bình hoa hồng', productId: 'p2', outputUnitId: null, unitIds: ['u1', 'vase'], quantityLines: [{productId: 'p3', quantity: 0.5}], status: 'active', laborCost: 50000, salePrice: 450000};
  const result = h.commit('reserve', [h.mutate('assemblies', 'a1', a), h.update('units', 'u1', {status: 'reserved', assemblyId: 'a1'}), h.update('units', 'vase', {status: 'reserved', assemblyId: 'a1'})]).result;
  assert.equal(result.ok, true, JSON.stringify(result));
  return a;
}
function completionMutations(h) {
  return [h.update('assemblies', 'a1', {status: 'completed', outputUnitId: 'out1'}), h.update('units', 'u1', {status: 'assembled'}), h.update('units', 'vase', {status: 'assembled'}), h.mutate('units', 'out1', unit('out1', 'p2', 130000)), h.update('stock', 'p3', {quantity: 9.5})];
}

test('reject unauthenticated calls before accessing inventory; lock is released after failures', () => {
  const h = harness();
  assert.equal(h.call({action: 'pull'}, 'pc', 'bad').error.code, 'UNAUTHORIZED');
  assert.equal(h.call({action: 'pull'}, 'unknown').error.code, 'UNAUTHORIZED');
  assert.equal(h.state.batchCalls, 0);
  h.state.locked = true;
  assert.equal(h.call({action: 'pull'}).error.code, 'BUSY');
  h.state.locked = false;
  assert.equal(h.call({action: 'pull', after: 99}).error.code, 'CURSOR_AHEAD');
  assert.equal(h.state.locked, false);
});
test('receipt creates distinct UID entities with 1 revision each and one atomic batch', () => {
  const h = setup();
  assert.equal(h.entity('units', 'u1').revision, 1);
  assert.equal(h.entity('units', 'u2').revision, 1);
  assert.equal(h.state.batchCalls, 2);
  const pull = h.call({action: 'pull', after: 0, limit: 1});
  assert.equal(pull.cursor, 1); assert.equal(pull.hasMore, true); assert.equal(pull.latestSeq, 2);
  assert.equal(h.call({action: 'pull', after: 1}).events[0].seq, 2);
});
test('two devices cannot sell same UID; different UID sales both survive', () => {
  const h = setup();
  const stale = h.update('units', 'u1', {status: 'sold'});
  assert.equal(h.commit('sale', [stale]).result.ok, true);
  assert.equal(h.commit('sale', [stale], {}, 'android').result.error.code, 'REVISION_CONFLICT');
  assert.equal(h.commit('sale', [h.update('units', 'u2', {status: 'sold'})], {}, 'android').result.ok, true);
  assert.equal(h.entity('units', 'u1').data.status, 'sold');
  assert.equal(h.entity('units', 'u2').data.status, 'sold');
});
test('lost-ACK retry is idempotent before CAS check and altered payload with same ID fails', () => {
  const h = setup();
  const {result, transaction} = h.commit('sale', [h.update('units', 'u1', {status: 'sold'})]);
  const batchCalls = h.state.batchCalls;
  const retry = h.call({action: 'commit', transaction});
  assert.equal(retry.ok, true); assert.equal(retry.duplicate, true); assert.equal(retry.event.seq, result.event.seq);
  assert.equal(h.state.batchCalls, batchCalls);
  transaction.label = 'changed';
  assert.equal(h.call({action: 'commit', transaction}).error.code, 'IDEMPOTENCY_MISMATCH');
});
test('a failed batch never leaves UID, idempotency row or server sequence partly written', () => {
  const h = setup();
  const prior = clone(h.sheets.map((s) => s.rows));
  h.state.failBatch = true;
  const {result, transaction} = h.commit('sale', [h.update('units', 'u1', {status: 'sold'}), h.update('stock', 'p3', {quantity: 8})]);
  assert.equal(result.ok, false); assert.equal(result.error.retryable, true);
  assert.deepEqual(h.sheets.map((s) => s.rows), prior);
  h.state.failBatch = false;
  assert.equal(h.call({action: 'commit', transaction}).ok, true);
});
test('duplicate QR scan, duplicate printed code and quantity >1 on UID are rejected', () => {
  const h = setup();
  const m = h.update('units', 'u1', {status: 'sold'});
  assert.equal(h.commit('sale', [m, m]).result.error.code, 'DUPLICATE_MUTATION');
  assert.equal(h.commit('receipt', [h.mutate('units', 'u3', {...unit('u3'), code: 'HHT-u1'})]).result.error.code, 'DUPLICATE_UNIT_CODE');
  assert.equal(h.commit('receipt', [h.mutate('units', 'u3', {...unit('u3'), quantity: 2})]).result.error.code, 'INVALID_INPUT');
});
test('negative quantity and stale stock edits never reduce stock incorrectly', () => {
  const h = setup();
  assert.equal(h.commit('sale', [h.update('stock', 'p3', {quantity: -1})]).result.error.code, 'INVALID_INPUT');
  const stale = h.update('stock', 'p3', {quantity: 7});
  assert.equal(h.commit('sale', [h.update('stock', 'p3', {quantity: 9})]).result.ok, true);
  assert.equal(h.commit('sale', [stale]).result.error.code, 'REVISION_CONFLICT');
  assert.equal(h.entity('stock', 'p3').data.quantity, 9);
});
test('existing unit identity, batch and historical cost are immutable', () => {
  const h = setup();
  for (const patch of [{productId: 'p2'}, {code: 'CHANGED'}, {cost: 1}, {batchId: 'L2'}]) {
    assert.equal(h.commit('move', [h.update('units', 'u1', patch)]).result.error.code, 'IMMUTABLE_FIELD');
  }
  assert.equal(h.commit('move', [h.update('units', 'u1', {location: 'Kệ B'})]).result.ok, true);
});
test('material reserve makes unit unavailable to sale or another assembly', () => {
  const h = setup(); activeAssembly(h);
  assert.equal(h.commit('sale', [h.update('units', 'u1', {status: 'sold'})]).result.ok, false);
  assert.equal(h.entity('units', 'u1').data.status, 'reserved');
  assert.equal(h.entity('stock', 'p3').data.quantity, 10, 'quantity is not consumed before completion');
});
test('assembly completion is atomic and all component costs are captured', () => {
  const h = setup(); activeAssembly(h);
  const result = h.commit('assembly', completionMutations(h)).result;
  assert.equal(result.ok, true, JSON.stringify(result));
  assert.equal(h.entity('units', 'out1').data.cost, 130000);
  assert.equal(h.entity('units', 'u1').data.status, 'assembled');
  assert.equal(h.entity('stock', 'p3').data.quantity, 9.5);
  assert.equal(h.entity('assemblies', 'a1').data.status, 'completed');
});
test('assembly refuses partial/extra material movements and incorrect finished cost', () => {
  const h = setup(); activeAssembly(h);
  const before = clone(h.sheets.map((s) => s.rows));
  const missing = completionMutations(h).filter((m) => m.collection !== 'stock');
  assert.equal(h.commit('assembly', missing).result.error.code, 'INVALID_ASSEMBLY');
  const badCost = completionMutations(h); badCost.find((m) => m.id === 'out1').data.cost = 0;
  assert.equal(h.commit('assembly', badCost).result.error.code, 'INVALID_COST');
  assert.deepEqual(h.sheets.map((s) => s.rows), before);
});
test('return requires original sale, cannot exceed sold quantities or reuse prior sale', () => {
  const h = setup();
  const sold = h.commit('sale', [h.update('units', 'u1', {status: 'sold'}), h.update('stock', 'p3', {quantity: 8})]).result.event;
  assert.equal(h.commit('return', [h.update('units', 'u1', {status: 'available'})], {returnOf: 'missing'}).result.error.code, 'INVALID_RETURN');
  assert.equal(h.commit('return', [h.update('units', 'u1', {status: 'available'}), h.update('stock', 'p3', {quantity: 9})], {returnOf: sold.id}).result.ok, true);
  assert.equal(h.commit('return', [h.update('stock', 'p3', {quantity: 11})], {returnOf: sold.id}).result.error.code, 'INVALID_RETURN');
  assert.equal(h.commit('sale', [h.update('units', 'u1', {status: 'sold'})]).result.ok, true);
  assert.equal(h.commit('return', [h.update('units', 'u1', {status: 'available'})], {returnOf: sold.id}).result.error.code, 'INVALID_RETURN');
});
test('dismantle restores original UID and removes output without inventing quantity', () => {
  const h = setup(); activeAssembly(h);
  assert.equal(h.commit('assembly', completionMutations(h)).result.ok, true);
  const mutations = [h.update('assemblies', 'a1', {status: 'dismantled'}), h.update('units', 'out1', {status: 'disposed'}), h.update('units', 'u1', {status: 'available', assemblyId: null}), h.update('units', 'vase', {status: 'available', assemblyId: null}), h.update('stock', 'p3', {quantity: 10})];
  assert.equal(h.commit('dismantle', mutations).result.ok, true);
  assert.equal(h.entity('units', 'u1').data.code, 'HHT-u1');
  assert.equal(h.entity('units', 'out1').data.status, 'disposed');
});
test('initial finished stock with unknown cost needs no BOM or material subtraction', () => {
  const h = setup();
  assert.equal(h.commit('receipt', [h.mutate('units', 'old-finished', unit('old-finished', 'p2', null))]).result.ok, true);
  assert.equal(h.entity('units', 'old-finished').data.cost, null);
  assert.equal(h.entity('stock', 'p3').data.quantity, 10);
});
test('payloads are stored as strings, never spreadsheet formulas', () => {
  const h = setup();
  assert.equal(h.commit('product', [h.update('products', 'p1', {name: '=IMPORTXML("x")'})]).result.ok, true);
  assert.equal(h.entity('products', 'p1').data.name, '=IMPORTXML("x")');
});
test('sale metadata matches actual unit and quantity movements, unknown cost stays unknown', () => {
  const h = setup();
  const mutations = [h.update('units', 'u1', {status: 'sold'}), h.update('stock', 'p3', {quantity: 9.5})];
  const meta = {total: 30000, cost: 20000, unitIds: ['u1'], quantityLines: [{productId: 'p3', quantity: 0.5}]};
  assert.equal(h.commit('sale', mutations, {...meta, cost: 0}).result.error.code, 'INVALID_COST');
  assert.equal(h.commit('sale', mutations, {...meta, unitIds: ['u2']}).result.error.code, 'INVALID_SALE');
  assert.equal(h.commit('sale', mutations, meta).result.ok, true);
  assert.equal(h.commit('receipt', [h.mutate('units', 'unknown', unit('unknown', 'p1', null))]).result.ok, true);
  assert.equal(h.commit('sale', [h.update('units', 'unknown', {status: 'sold'})], {total: 1, cost: null, unitIds: ['unknown'], quantityLines: []}).result.ok, true);
});
test('tampered event order, missing ledger row and cursor reset are explicit errors', () => {
  const h = setup();
  assert.equal(h.call({action: 'pull', after: 200}).error.code, 'CURSOR_AHEAD');
  h.sheets[1].rows[1][0] = 99;
  assert.equal(h.call({action: 'pull'}).error.code, 'CORRUPT_STORAGE');
  h.sheets[1].rows.pop();
  assert.equal(h.commit('sale', [h.update('units', 'u1', {status: 'sold'})]).result.error.code, 'CORRUPT_STORAGE');
});
test('private image upload is idempotent, bytes can be retrieved, altered IDs/types are rejected', () => {
  const h = harness();
  const png = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 0, 1, 2, 3]).toString('base64');
  const request = {action: 'uploadImage', imageId: 'photo-1', mimeType: 'image/png', dataBase64: png};
  assert.equal(h.call(request).ok, true);
  assert.equal(h.call(request).duplicate, true);
  assert.equal(h.state.images.size, 1);
  const downloaded = h.call({action: 'getImage', imageId: 'photo-1'}, 'android');
  assert.equal(downloaded.image.dataBase64, png);
  assert.equal(downloaded.image.mimeType, 'image/png');
  assert.equal(h.call({...request, dataBase64: Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 9]).toString('base64')}).error.code, 'IDEMPOTENCY_MISMATCH');
  assert.equal(h.call({...request, imageId: 'photo-2', mimeType: 'image/jpeg'}).error.code, 'INVALID_IMAGE');
  assert.equal(h.call({action: 'getImage', imageId: '../not-allowed'}).error.code, 'INVALID_INPUT');
  assert.equal(h.call({action: 'getImage', imageId: 'missing'}).error.code, 'IMAGE_NOT_FOUND');
  assert.equal(h.call({action: 'getImage', imageId: 'photo-1'}, 'android', 'invalid').error.code, 'UNAUTHORIZED');
});
