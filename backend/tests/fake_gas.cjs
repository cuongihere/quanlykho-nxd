'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const crypto = require('node:crypto');
const path = require('node:path');

const TOKEN = 'a'.repeat(64);
const hash = (value) => crypto.createHash('sha256').update(value).digest('hex');
const clone = (v) => JSON.parse(JSON.stringify(v));

class Sheet {
  constructor(name, id, rows) { this.name = name; this.id = id; this.rows = rows; this.maxRows = 1000; }
  getLastRow() { for (let i = this.rows.length - 1; i >= 0; i--) if (this.rows[i]?.some((v) => v !== '' && v != null)) return i + 1; return 0; }
  getMaxRows() { return this.maxRows; }
  getSheetId() { return this.id; }
  getRange(row, col, height = 1, width = 1) {
    const sheet = this;
    return {
      getValues() { return Array.from({length: height}, (_, y) => Array.from({length: width}, (_, x) => sheet.rows[row - 1 + y]?.[col - 1 + x] ?? '')); },
      getValue() { return this.getValues()[0][0]; },
      createTextFinder(text) {
        return {matchEntireCell() { return this; }, useRegularExpression() { return this; }, findNext() { for (let i = row - 1; i < row - 1 + height; i++) if (sheet.rows[i]?.[col - 1] === text) return {getRow: () => i + 1}; return null; }};
      },
    };
  }
}

function harness() {
  const sheets = [new Sheet('Entities', 1, [['collection', 'id', 'revision', 'json']]), new Sheet('Events', 2, [['seq', 'transactionId', 'hash']]), new Sheet('Meta', 3, [['key', 'value'], ['latestSeq', 0], ['protocol', 1]])];
  const state = {locked: false, batchCalls: 0, failBatch: false, images: new Map(), props: {NXD_SPREADSHEET_ID: 'test-sheet', NXD_IMAGES_FOLDER_ID: 'test-images', DEVICE_pc: JSON.stringify({hash: hash(TOKEN)}), DEVICE_android: JSON.stringify({hash: hash(TOKEN)})}};
  const spreadsheet = {getId: () => 'test-sheet', getSheetByName: (name) => sheets.find((s) => s.name === name)};
  const context = vm.createContext({
    console,
    PropertiesService: {getScriptProperties: () => ({getProperty: (k) => state.props[k] ?? null})},
    SpreadsheetApp: {openById: () => spreadsheet},
    LockService: {getScriptLock: () => ({tryLock() { if (state.locked) return false; state.locked = true; return true; }, releaseLock() { state.locked = false; }})},
    Utilities: {
      DigestAlgorithm: {SHA_256: 'sha256'}, Charset: {UTF_8: 'utf8'},
      computeDigest: (_, data) => Array.from(crypto.createHash('sha256').update(typeof data === 'string' ? data : Buffer.from(data)).digest()),
      base64Decode: (text) => Array.from(Buffer.from(text, 'base64')),
      base64Encode: (bytes) => Buffer.from(bytes).toString('base64'),
      newBlob: (bytes, mimeType, name) => ({getBytes: () => bytes, mimeType, name}),
    },
    DriveApp: {getFolderById(id) {
      assert.equal(id, 'test-images');
      return {
        getFilesByName(name) { let file = state.images.get(name); return {hasNext: () => !!file, next: () => { const result = file; file = null; return result; }}; },
        createFile(blob) { const file = {getMimeType: () => blob.mimeType, getBlob: () => blob, getSize: () => blob.getBytes().length, setDescription: () => {}}; state.images.set(blob.name, file); return file; },
      };
    }},
    ContentService: {MimeType: {JSON: 'application/json'}, createTextOutput: (text) => ({text, setMimeType() { return this; }})},
    Sheets: {Spreadsheets: {batchUpdate(body, id) {
      assert.equal(id, 'test-sheet');
      state.batchCalls++;
      const copies = new Map(sheets.map((s) => [s.id, clone(s.rows)]));
      for (const [index, request] of body.requests.entries()) {
        if (state.failBatch && index === body.requests.length - 1) throw new Error('Simulated failure before atomic commit');
        if (request.appendDimension) continue;
        const {start, rows} = request.updateCells;
        const target = copies.get(start.sheetId);
        for (const [offset, row] of rows.entries()) {
          target[start.rowIndex + offset] ||= [];
          row.values.forEach((cell, col) => { target[start.rowIndex + offset][start.columnIndex + col] = cell.userEnteredValue.numberValue ?? cell.userEnteredValue.stringValue; });
        }
      }
      for (const s of sheets) s.rows = copies.get(s.id);
    }}},
  });
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'Domain.gs'), 'utf8'), context);
  vm.runInContext(fs.readFileSync(path.join(__dirname, '..', 'Code.gs'), 'utf8'), context);
  let nextId = 1;
  function call(body, device = 'pc', token = TOKEN) {
    return JSON.parse(context.doPost({postData: {contents: JSON.stringify({deviceId: device, token, ...body})}}).text);
  }
  function commit(type, mutations, meta = {}, device = 'pc', id = `tx-${nextId++}`) {
    const transaction = {id, deviceId: device, type, label: type, occurredAt: '2026-12-02T01:00:00.000Z', mutations, meta};
    return {result: call({action: 'commit', transaction}, device), transaction};
  }
  function entity(collection, id) {
    const row = sheets[0].rows.slice(1).find((r) => r[0] === collection && r[1] === id);
    return row ? {revision: row[2], data: JSON.parse(row[3])} : null;
  }
  function mutate(collection, id, data) { return {collection, id, baseRevision: entity(collection, id)?.revision || 0, data}; }
  function update(collection, id, patch) { return mutate(collection, id, {...entity(collection, id).data, ...patch}); }
  return {call, commit, mutate, update, entity, state, sheets, context};
}

module.exports = {harness, TOKEN};
