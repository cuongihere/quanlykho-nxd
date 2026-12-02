/** Google Apps Script web app adapter. Deploy exactly one project per family warehouse. */
var NXD = Object.freeze({version: 1, chunks: 32, chunkSize: 38000, maxImageBytes: 1500000, lockMs: 15000});

function doGet() {
  return nxdJson_({ok: true, app: 'Kho Hoa Gia Đình', protocol: NXD.version, message: 'Dùng ứng dụng và thông tin kết nối để đồng bộ.'});
}

function doPost(e) {
  try {
    NxdDomain.check(e && e.postData && typeof e.postData.contents === 'string', 'INVALID_INPUT', 'Thiếu nội dung yêu cầu.');
    NxdDomain.check(e.postData.contents.length <= 2200000, 'PAYLOAD_TOO_LARGE', 'Yêu cầu quá lớn.');
    var request;
    try { request = JSON.parse(e.postData.contents); }
    catch (_) { NxdDomain.fail('INVALID_JSON', 'Nội dung JSON không hợp lệ.'); }
    NxdDomain.check(request && typeof request === 'object' && !Array.isArray(request), 'INVALID_INPUT', 'Yêu cầu không hợp lệ.');
    nxdAuthenticate_(request.deviceId, request.token);
    var result = nxdLocked_(function () {
      switch (request.action) {
        case 'ping': var pingSheet = nxdSpreadsheet_(); return {ok: true, protocol: NXD.version, warehouseId: pingSheet.getId(), latestSeq: nxdLatestSeq_(pingSheet), serverTime: new Date().toISOString()};
        case 'pull': return nxdPull_(request);
        case 'commit': return nxdCommit_(request);
        case 'uploadImage': return nxdUploadImage_(request);
        case 'getImage': return nxdGetImage_(request);
        default: NxdDomain.fail('INVALID_ACTION', 'Thao tác không được hỗ trợ.');
      }
    });
    return nxdJson_(result);
  } catch (err) {
    // Do not log request bodies: tokens and warehouse data are private.
    var known = !!err.code;
    return nxdJson_({ok: false, error: {code: known ? err.code : 'SERVER_ERROR', message: known ? err.message : 'Máy chủ tạm thời không xử lý được. Vui lòng thử đồng bộ lại.', retryable: known ? !!err.retryable : true, details: known ? err.details || {} : {}}});
  }
}

function nxdJson_(value) { return ContentService.createTextOutput(JSON.stringify(value)).setMimeType(ContentService.MimeType.JSON); }
function nxdLocked_(callback) {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(NXD.lockMs)) NxdDomain.fail('BUSY', 'Thiết bị khác đang đồng bộ. Ứng dụng sẽ thử lại.', {}, true);
  try { return callback(); } finally { lock.releaseLock(); }
}
function nxdHash_(value) {
  return Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, value, Utilities.Charset.UTF_8).map(function (byte) { return ('0' + ((byte + 256) % 256).toString(16)).slice(-2); }).join('');
}
function nxdBytesHash_(bytes) {
  return Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, bytes).map(function (byte) { return ('0' + ((byte + 256) % 256).toString(16)).slice(-2); }).join('');
}
function nxdAuthenticate_(deviceId, token) {
  if (typeof deviceId !== 'string' || !/^[a-zA-Z0-9][a-zA-Z0-9_.:-]{0,159}$/.test(deviceId) || typeof token !== 'string' || token.length < 40 || token.length > 256) {
    NxdDomain.fail('UNAUTHORIZED', 'Mã thiết bị hoặc khóa kết nối không đúng.');
  }
  var stored = PropertiesService.getScriptProperties().getProperty('DEVICE_' + deviceId);
  var actual = nxdHash_(token), expected = stored ? JSON.parse(stored).hash : '0'.repeat(64), diff = actual.length ^ expected.length;
  for (var i = 0; i < 64; i++) diff |= actual.charCodeAt(i) ^ expected.charCodeAt(i);
  if (!stored || diff !== 0) NxdDomain.fail('UNAUTHORIZED', 'Mã thiết bị hoặc khóa kết nối không đúng.');
}
function nxdSpreadsheet_() {
  var id = PropertiesService.getScriptProperties().getProperty('NXD_SPREADSHEET_ID');
  if (!id) NxdDomain.fail('NOT_CONFIGURED', 'Chưa chạy setupNxd trong Apps Script.');
  return SpreadsheetApp.openById(id);
}
function nxdLatestSeq_(ss) {
  var value = Number(ss.getSheetByName('Meta').getRange(2, 2).getValue());
  NxdDomain.check(Number.isSafeInteger(value) && value >= 0, 'CORRUPT_STORAGE', 'Dữ liệu sequence bị thay đổi ngoài ứng dụng.');
  return value;
}
function nxdParseEvent_(row) {
  var text = row.slice(3).join('');
  var event = JSON.parse(text);
  NxdDomain.check(event.seq === Number(row[0]) && event.id === row[1], 'CORRUPT_STORAGE', 'Nhật ký giao dịch không khớp.');
  return event;
}
function nxdFindTransaction_(sheet, id) {
  if (sheet.getLastRow() < 2) return null;
  var match = sheet.getRange(2, 2, sheet.getLastRow() - 1, 1).createTextFinder(id).matchEntireCell(true).useRegularExpression(false).findNext();
  if (!match) return null;
  var row = sheet.getRange(match.getRow(), 1, 1, NXD.chunks + 3).getValues()[0];
  return {hash: row[2], event: nxdParseEvent_(row)};
}
function nxdReadEntities_(ss) {
  var sheet = ss.getSheetByName('Entities'), entities = Object.create(null);
  if (sheet.getLastRow() > 1) {
    sheet.getRange(2, 1, sheet.getLastRow() - 1, 4).getValues().forEach(function (row, i) {
      if (!row[0]) return;
      var k = NxdDomain.key(row[0], row[1]);
      NxdDomain.check(!entities[k], 'CORRUPT_STORAGE', 'Bản ghi bị trùng do chỉnh sửa bảng dữ liệu.');
      entities[k] = {collection: row[0], id: row[1], revision: Number(row[2]), data: JSON.parse(row[3]), rowIndex: i + 1};
    });
  }
  return entities;
}
function nxdAllEvents_(ss) {
  var sheet = ss.getSheetByName('Events');
  if (sheet.getLastRow() < 2) return [];
  return sheet.getRange(2, 1, sheet.getLastRow() - 1, NXD.chunks + 3).getValues().map(nxdParseEvent_);
}
function nxdCell_(value) {
  return {userEnteredValue: typeof value === 'number' ? {numberValue: value} : {stringValue: String(value)}};
}
function nxdWriteRow_(sheetId, rowIndex, values) {
  return {updateCells: {start: {sheetId: sheetId, rowIndex: rowIndex, columnIndex: 0}, rows: [{values: values.map(nxdCell_)}], fields: 'userEnteredValue'}};
}
function nxdEnsureRows_(sheet, wanted, requests) {
  if (wanted > sheet.getMaxRows()) requests.push({appendDimension: {sheetId: sheet.getSheetId(), dimension: 'ROWS', length: Math.max(100, wanted - sheet.getMaxRows())}});
}
function nxdCommit_(request) {
  var transaction = NxdDomain.normalizeTransaction(request.transaction, request.deviceId);
  var hash = nxdHash_(NxdDomain.canonical(transaction));
  var ss = nxdSpreadsheet_(), eventSheet = ss.getSheetByName('Events'), found = nxdFindTransaction_(eventSheet, transaction.id);
  // Idempotency is checked before revisions: a successful lost-ACK retry has stale revisions.
  if (found) {
    NxdDomain.check(found.hash === hash, 'IDEMPOTENCY_MISMATCH', 'Mã giao dịch đã tồn tại với nội dung khác.');
    return {ok: true, warehouseId: ss.getId(), event: found.event, duplicate: true};
  }
  var latestSeq = nxdLatestSeq_(ss);
  NxdDomain.check(eventSheet.getLastRow() === latestSeq + 1, 'CORRUPT_STORAGE', 'Nhật ký đã bị chỉnh sửa ngoài ứng dụng.');
  var entities = nxdReadEntities_(ss);
  var state = {entities: entities, latestSeq: latestSeq, events: transaction.type === 'return' ? nxdAllEvents_(ss) : []};
  var prepared = NxdDomain.prepare(state, transaction, request.deviceId, new Date().toISOString());
  var event = prepared.event, eventJson = JSON.stringify(event), chunks = [];
  NxdDomain.check(eventJson.length <= NXD.chunkSize * NXD.chunks, 'PAYLOAD_TOO_LARGE', 'Nhật ký phiếu quá lớn. Vui lòng chia nhỏ phiếu.');
  for (var i = 0; i < eventJson.length; i += NXD.chunkSize) chunks.push(eventJson.slice(i, i + NXD.chunkSize));
  var entitySheet = ss.getSheetByName('Entities'), requests = [], nextRow = entitySheet.getLastRow();
  var newCount = event.changes.filter(function (c) { return !entities[NxdDomain.key(c.collection, c.id)]; }).length;
  nxdEnsureRows_(entitySheet, nextRow + newCount, requests);
  nxdEnsureRows_(eventSheet, latestSeq + 2, requests);
  event.changes.forEach(function (change) {
    var old = entities[NxdDomain.key(change.collection, change.id)];
    var row = old ? old.rowIndex : nextRow++;
    requests.push(nxdWriteRow_(entitySheet.getSheetId(), row, [change.collection, change.id, change.revision, JSON.stringify(change.data)]));
  });
  requests.push(nxdWriteRow_(eventSheet.getSheetId(), latestSeq + 1, [event.seq, event.id, hash].concat(chunks)));
  requests.push(nxdWriteRow_(ss.getSheetByName('Meta').getSheetId(), 1, ['latestSeq', event.seq]));
  // One advanced Sheets API transaction: entity state, ledger, idempotency hash and cursor.
  // Do not replace with sequential Range.setValue/appendRow calls.
  Sheets.Spreadsheets.batchUpdate({requests: requests}, ss.getId());
  return {ok: true, warehouseId: ss.getId(), event: event, duplicate: false};
}
function nxdPull_(request) {
  var after = request.after === undefined ? 0 : request.after, limit = request.limit === undefined ? 100 : request.limit;
  NxdDomain.check(Number.isSafeInteger(after) && after >= 0 && Number.isSafeInteger(limit) && limit >= 1 && limit <= 100, 'INVALID_INPUT', 'Cursor hoặc kích thước trang không hợp lệ.');
  var ss = nxdSpreadsheet_(), latest = nxdLatestSeq_(ss), sheet = ss.getSheetByName('Events');
  NxdDomain.check(after <= latest, 'CURSOR_AHEAD', 'Dữ liệu máy chủ đã được phục hồi hoặc đổi kho. Không tự ghi đè dữ liệu local.', {latestSeq: latest});
  var count = Math.min(limit, latest - after), events = [];
  if (count > 0) {
    events = sheet.getRange(after + 2, 1, count, NXD.chunks + 3).getValues().map(nxdParseEvent_);
    events.forEach(function (event, index) { NxdDomain.check(event.seq === after + index + 1, 'CORRUPT_STORAGE', 'Nhật ký đồng bộ không liên tục.'); });
  }
  var cursor = after + events.length;
  return {ok: true, warehouseId: ss.getId(), events: events, cursor: cursor, hasMore: cursor < latest, latestSeq: latest};
}

function nxdImageFolder_() {
  var id = PropertiesService.getScriptProperties().getProperty('NXD_IMAGES_FOLDER_ID');
  if (!id) NxdDomain.fail('NOT_CONFIGURED', 'Chưa cấu hình thư mục ảnh.');
  return DriveApp.getFolderById(id);
}
function nxdExistingImage_(imageId) {
  NxdDomain.identifier(imageId, 'ID ảnh');
  var files = nxdImageFolder_().getFilesByName(imageId);
  return files.hasNext() ? files.next() : null;
}
function nxdUploadImage_(request) {
  NxdDomain.identifier(request.imageId, 'ID ảnh');
  NxdDomain.check(['image/png', 'image/jpeg', 'image/webp'].indexOf(request.mimeType) !== -1, 'INVALID_IMAGE', 'Chỉ hỗ trợ PNG, JPEG, WebP.');
  NxdDomain.check(typeof request.dataBase64 === 'string' && request.dataBase64.length <= 2000000, 'PAYLOAD_TOO_LARGE', 'Ảnh cần nén xuống dưới 1,5 MB.');
  var bytes;
  try { bytes = Utilities.base64Decode(request.dataBase64); } catch (_) { NxdDomain.fail('INVALID_IMAGE', 'Dữ liệu ảnh không hợp lệ.'); }
  NxdDomain.check(bytes.length > 0 && bytes.length <= NXD.maxImageBytes, 'PAYLOAD_TOO_LARGE', 'Ảnh cần nén xuống dưới 1,5 MB.');
  var unsigned = bytes.slice(0, 12).map(function (b) { return (b + 256) % 256; });
  var valid = request.mimeType === 'image/png' ? unsigned.slice(0, 8).join(',') === '137,80,78,71,13,10,26,10' : request.mimeType === 'image/jpeg' ? unsigned[0] === 255 && unsigned[1] === 216 && unsigned[2] === 255 : unsigned.slice(0, 4).join(',') === '82,73,70,70' && unsigned.slice(8, 12).join(',') === '87,69,66,80';
  NxdDomain.check(valid, 'INVALID_IMAGE', 'Định dạng nội dung không khớp loại ảnh.');
  var hash = nxdBytesHash_(bytes), existing = nxdExistingImage_(request.imageId);
  if (existing) {
    NxdDomain.check(existing.getMimeType() === request.mimeType && nxdBytesHash_(existing.getBlob().getBytes()) === hash, 'IDEMPOTENCY_MISMATCH', 'ID ảnh đã có nội dung khác.');
    return {ok: true, warehouseId: nxdSpreadsheet_().getId(), image: {id: request.imageId, mimeType: request.mimeType, size: existing.getSize()}, duplicate: true};
  }
  // Upload is separate from stock commits. Filename + script lock makes lost-ACK retry idempotent.
  var file = nxdImageFolder_().createFile(Utilities.newBlob(bytes, request.mimeType, request.imageId));
  file.setDescription('NXD SHA256 ' + hash);
  return {ok: true, warehouseId: nxdSpreadsheet_().getId(), image: {id: request.imageId, mimeType: request.mimeType, size: bytes.length}, duplicate: false};
}
function nxdGetImage_(request) {
  var file = nxdExistingImage_(request.imageId);
  NxdDomain.check(!!file, 'IMAGE_NOT_FOUND', 'Ảnh chưa có trên Google Drive.');
  NxdDomain.check(file.getSize() <= NXD.maxImageBytes, 'PAYLOAD_TOO_LARGE', 'Ảnh quá lớn để tải.');
  return {ok: true, warehouseId: nxdSpreadsheet_().getId(), image: {id: request.imageId, mimeType: file.getMimeType(), dataBase64: Utilities.base64Encode(file.getBlob().getBytes())}};
}

/** Run once in the Apps Script editor. Safe to run again; it returns the existing database. */
function setupNxd() {
  return nxdLocked_(function () {
    var props = PropertiesService.getScriptProperties();
    if (props.getProperty('NXD_SPREADSHEET_ID')) {
      var existing = nxdSpreadsheet_();
      console.log('Kho hiện có: ' + existing.getUrl());
      return existing.getUrl();
    }
    var root = DriveApp.createFolder('Kho Hoa Gia Đình — dữ liệu'), images = root.createFolder('Ảnh sản phẩm'), backups = root.createFolder('Sao lưu');
    var ss = SpreadsheetApp.create('Kho Hoa Gia Đình — cơ sở dữ liệu');
    DriveApp.getFileById(ss.getId()).moveTo(root);
    var entities = ss.getSheets()[0]; entities.setName('Entities');
    entities.getRange(1, 1, 1, 4).setValues([['collection', 'id', 'revision', 'json']]);
    var events = ss.insertSheet('Events');
    if (events.getMaxColumns() < NXD.chunks + 3) events.insertColumnsAfter(events.getMaxColumns(), NXD.chunks + 3 - events.getMaxColumns());
    events.getRange(1, 1, 1, NXD.chunks + 3).setValues([['seq', 'transactionId', 'payloadHash'].concat(Array.from({length: NXD.chunks}, function (_, index) { return 'json' + (index + 1); }))]);
    var meta = ss.insertSheet('Meta');
    meta.getRange(1, 1, 3, 2).setValues([['key', 'value'], ['latestSeq', 0], ['protocol', NXD.version]]);
    [entities, events, meta].forEach(function (sheet) {
      sheet.setFrozenRows(1);
      sheet.getRange(1, 1, 1, sheet.getLastColumn()).setBackground('#32783D').setFontColor('#FFFFFF');
      var protection = sheet.protect().setDescription('Dữ liệu do ứng dụng quản lý; không sửa tay.');
      protection.setWarningOnly(true);
    });
    SpreadsheetApp.flush();
    props.setProperties({NXD_SPREADSHEET_ID: ss.getId(), NXD_IMAGES_FOLDER_ID: images.getId(), NXD_BACKUPS_FOLDER_ID: backups.getId()});
    console.log('Đã tạo kho: ' + ss.getUrl());
    console.log('Tiếp theo: tạo DEVICE_ID_TO_REGISTER trong Script Properties và chạy registerDevice.');
    return ss.getUrl();
  });
}

/** Set DEVICE_ID_TO_REGISTER in Script Properties, then run. Token appears once in owner-only execution log. */
function registerDevice() {
  return nxdLocked_(function () {
    var props = PropertiesService.getScriptProperties(), id = props.getProperty('DEVICE_ID_TO_REGISTER'), name = props.getProperty('DEVICE_NAME_TO_REGISTER') || id;
    NxdDomain.identifier(id, 'DEVICE_ID_TO_REGISTER');
    NxdDomain.check(!props.getProperty('DEVICE_' + id), 'DEVICE_EXISTS', 'Mã thiết bị đã có. Thu hồi khóa cũ trước khi cấp lại cho đúng mã thiết bị này.');
    var token = Utilities.getUuid().replace(/-/g, '') + Utilities.getUuid().replace(/-/g, '');
    props.setProperty('DEVICE_' + id, JSON.stringify({hash: nxdHash_(token), name: name, createdAt: new Date().toISOString()}));
    props.deleteProperty('DEVICE_ID_TO_REGISTER'); props.deleteProperty('DEVICE_NAME_TO_REGISTER');
    console.log('Mã thiết bị: ' + id + '\nKhóa kết nối (sao chép ngay, không đưa lên GitHub): ' + token);
    return {deviceId: id, token: token};
  });
}
/** Set DEVICE_ID_TO_REVOKE in Script Properties, then run; no other devices are affected. */
function revokeDevice() {
  return nxdLocked_(function () {
    var props = PropertiesService.getScriptProperties(), id = props.getProperty('DEVICE_ID_TO_REVOKE');
    NxdDomain.identifier(id, 'DEVICE_ID_TO_REVOKE');
    props.deleteProperty('DEVICE_' + id); props.deleteProperty('DEVICE_ID_TO_REVOKE');
    console.log('Đã thu hồi thiết bị: ' + id);
  });
}
/** Run once to add one daily backup trigger. Existing trigger is reused. */
function enableDailyBackup() {
  if (!ScriptApp.getProjectTriggers().some(function (trigger) { return trigger.getHandlerFunction() === 'backupNxd'; })) {
    ScriptApp.newTrigger('backupNxd').timeBased().everyDays(1).atHour(2).create();
  }
  console.log('Đã bật sao lưu mỗi ngày vào khoảng 02:00 theo múi giờ Asia/Ho_Chi_Minh.');
}
/** A consistent database copy; images remain in the separate durable Drive folder. Keeps 14 copies. */
function backupNxd() {
  return nxdLocked_(function () {
    var props = PropertiesService.getScriptProperties(), ss = nxdSpreadsheet_();
    var folder = DriveApp.getFolderById(props.getProperty('NXD_BACKUPS_FOLDER_ID'));
    var stamp = Utilities.formatDate(new Date(), 'Asia/Ho_Chi_Minh', 'yyyy-MM-dd_HH-mm-ss');
    var copy = DriveApp.getFileById(ss.getId()).makeCopy('NXD_backup_' + stamp, folder);
    var files = folder.getFiles(), list = [];
    while (files.hasNext()) { var f = files.next(); if (f.getName().indexOf('NXD_backup_') === 0) list.push(f); }
    list.sort(function (a, b) { return b.getDateCreated().getTime() - a.getDateCreated().getTime(); });
    list.slice(14).forEach(function (f) { f.setTrashed(true); });
    return copy.getId();
  });
}
