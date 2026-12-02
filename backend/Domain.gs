/** Pure inventory rules. No Google services: exercised by node --test tests/*.test.cjs. */
var NxdDomain = (function () {
  'use strict';
  var COLLECTIONS = ['products', 'units', 'stock', 'assemblies', 'templates'];
  var TYPES = ['product', 'receipt', 'sale', 'return', 'reserve', 'release', 'assembly', 'dismantle', 'stocktake', 'move', 'template', 'adjust'];
  var UNIT_STATES = ['available', 'reserved', 'assembled', 'sold', 'damaged', 'disposed'];
  var ASSEMBLY_STATES = ['draft', 'active', 'completed', 'dismantled'];

  function fail(code, message, details, retryable) {
    var e = new Error(message);
    e.code = code;
    e.details = details || {};
    e.retryable = !!retryable;
    throw e;
  }
  function check(condition, code, message, details) { if (!condition) fail(code, message, details); }
  function object(value) { return value && typeof value === 'object' && !Array.isArray(value); }
  function string(value, label, max) {
    check(typeof value === 'string' && value.trim().length > 0 && value.length <= (max || 200), 'INVALID_INPUT', label + ' không hợp lệ.');
    return value;
  }
  function identifier(value, label) {
    string(value, label, 160);
    check(/^[a-zA-Z0-9][a-zA-Z0-9_.:-]*$/.test(value) && value !== '__proto__' && value !== 'constructor', 'INVALID_INPUT', label + ' không hợp lệ.');
    return value;
  }
  function nonnegative(value, label, nullable) {
    if (nullable && (value === null || value === undefined)) return;
    check(typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= Number.MAX_SAFE_INTEGER, 'INVALID_INPUT', label + ' phải là số không âm.');
  }
  function money(value, label, nullable) {
    nonnegative(value, label, nullable);
    if (value !== null && value !== undefined) check(Number.isSafeInteger(value), 'INVALID_INPUT', label + ' phải là số nguyên VND.');
  }
  function key(collection, id) { return collection + '/' + id; }
  function canonical(value) {
    if (Array.isArray(value)) return '[' + value.map(canonical).join(',') + ']';
    if (object(value)) return '{' + Object.keys(value).sort().map(function (k) { return JSON.stringify(k) + ':' + canonical(value[k]); }).join(',') + '}';
    return JSON.stringify(value);
  }
  function data(state, collection, id) {
    var record = state.entities[key(collection, id)];
    return record ? record.data : null;
  }
  function recordList(state, collection) {
    return Object.keys(state.entities).map(function (k) { return state.entities[k]; }).filter(function (r) { return r.collection === collection; });
  }
  function same(a, b) { return canonical(a === undefined ? null : a) === canonical(b === undefined ? null : b); }
  function quantityLines(assembly) { return Array.isArray(assembly.quantityLines) ? assembly.quantityLines : []; }
  function materialQuantities(assembly) {
    var totals = Object.create(null);
    quantityLines(assembly).forEach(function (line) { totals[line.productId] = (totals[line.productId] || 0) + line.quantity; });
    return totals;
  }
  function near(a, b) { return Math.abs(a - b) < 0.000001; }
  function changesOf(event) { return event.changes || []; }
  function normalizeTransaction(input, deviceId) {
    check(object(input), 'INVALID_INPUT', 'Thiếu giao dịch.');
    identifier(input.id, 'Mã giao dịch');
    identifier(input.deviceId, 'Mã thiết bị');
    check(input.deviceId === deviceId, 'FORBIDDEN', 'Giao dịch thuộc thiết bị khác.');
    check(TYPES.indexOf(input.type) !== -1, 'INVALID_INPUT', 'Loại giao dịch không được hỗ trợ.');
    string(input.label, 'Tên giao dịch', 500);
    string(input.occurredAt, 'Thời gian', 50);
    check(Number.isFinite(Date.parse(input.occurredAt)), 'INVALID_INPUT', 'Thời gian không hợp lệ.');
    check(Array.isArray(input.mutations) && input.mutations.length > 0 && input.mutations.length <= 200, 'INVALID_INPUT', 'Mỗi phiếu cần 1–200 thay đổi.');
    check(input.meta === undefined || object(input.meta), 'INVALID_INPUT', 'Thông tin giao dịch không hợp lệ.');
    var normalized = {id: input.id, deviceId: input.deviceId, type: input.type, label: input.label, occurredAt: input.occurredAt, mutations: input.mutations, meta: input.meta || {}};
    check(canonical(normalized).length <= 400000, 'PAYLOAD_TOO_LARGE', 'Phiếu quá lớn; vui lòng chia thành các phiếu nhỏ.');
    return normalized;
  }
  function validateCatalog(state) {
    var sku = Object.create(null), codes = Object.create(null);
    recordList(state, 'products').forEach(function (record) {
      var p = record.data;
      string(p.name, 'Tên sản phẩm', 250);
      string(p.sku, 'SKU', 100);
      string(p.unit, 'Đơn vị tính', 50);
      check(['serialized', 'quantity'].indexOf(p.trackingMode) !== -1, 'INVALID_INPUT', 'Chế độ quản lý không hợp lệ.');
      var normalized = p.sku.trim().toUpperCase();
      check(!sku[normalized], 'DUPLICATE_SKU', 'SKU đã tồn tại.', {sku: p.sku});
      sku[normalized] = record.id;
      money(p.salePrice, 'Giá bán', true);
      nonnegative(p.lowStock, 'Ngưỡng tồn', true);
    });
    recordList(state, 'units').forEach(function (record) {
      var u = record.data, p = data(state, 'products', u.productId);
      check(!!p && p.trackingMode === 'serialized', 'INVALID_REFERENCE', 'UID phải thuộc sản phẩm quản lý từng đơn vị.', {id: record.id});
      string(u.code, 'Mã tem UID', 160);
      var normalized = u.code.trim().toUpperCase();
      check(!codes[normalized], 'DUPLICATE_UNIT_CODE', 'Mã tem UID đã được dùng.', {code: u.code});
      codes[normalized] = record.id;
      check(UNIT_STATES.indexOf(u.status) !== -1, 'INVALID_INPUT', 'Trạng thái UID không hợp lệ.');
      check(u.quantity === undefined || u.quantity === 1, 'INVALID_INPUT', 'Một UID chỉ đại diện một đơn vị.');
      money(u.cost, 'Giá vốn UID', true);
      if (u.status === 'reserved' || u.status === 'assembled') {
        var assembly = data(state, 'assemblies', u.assemblyId);
        check(!!assembly && Array.isArray(assembly.unitIds) && assembly.unitIds.indexOf(record.id) !== -1, 'INVALID_ASSEMBLY', 'Nguyên liệu chưa liên kết đúng phiếu cắm.', {id: record.id});
        check(u.status === 'reserved' ? assembly.status === 'active' : assembly.status === 'completed', 'INVALID_ASSEMBLY', 'Trạng thái nguyên liệu và phiếu cắm không khớp.', {id: record.id});
      } else {
        check(!u.assemblyId, 'INVALID_ASSEMBLY', 'Chỉ nguyên liệu đang giữ/đã cắm mới có assemblyId.', {id: record.id});
      }
    });
    recordList(state, 'stock').forEach(function (record) {
      var s = record.data, p = data(state, 'products', s.productId);
      check(!!p && p.trackingMode === 'quantity' && record.id === s.productId, 'INVALID_REFERENCE', 'Tồn vật tư phải thuộc sản phẩm quản lý số lượng.');
      nonnegative(s.quantity, 'Tồn vật tư');
      money(s.cost, 'Giá vốn vật tư', true);
    });
    recordList(state, 'templates').forEach(function (record) {
      var template = record.data;
      string(template.name, 'Tên mẫu', 250);
      check(Array.isArray(template.lines), 'INVALID_INPUT', 'Mẫu cần danh sách nguyên liệu.');
      template.lines.forEach(function (line) {
        var product = data(state, 'products', line.productId);
        check(!!product, 'INVALID_REFERENCE', 'Mẫu chứa sản phẩm không tồn tại.');
        nonnegative(line.quantity, 'Định mức');
        check(line.quantity > 0 && (product.trackingMode !== 'serialized' || Number.isSafeInteger(line.quantity)), 'INVALID_INPUT', 'Định mức UID phải là số nguyên dương.');
      });
      money(template.laborCost, 'Công cắm', true);
      money(template.salePrice, 'Giá bán', true);
    });
  }
  function validateAssemblies(state) {
    var activeUnits = Object.create(null);
    recordList(state, 'assemblies').forEach(function (record) {
      var a = record.data;
      string(a.name, 'Tên bình hoa', 250);
      check(ASSEMBLY_STATES.indexOf(a.status) !== -1, 'INVALID_ASSEMBLY', 'Trạng thái phiếu cắm không hợp lệ.');
      check(Array.isArray(a.unitIds), 'INVALID_ASSEMBLY', 'Thiếu danh sách UID nguyên liệu.');
      var local = Object.create(null);
      a.unitIds.forEach(function (id) {
        check(!local[id], 'DUPLICATE_SCAN', 'Một UID bị quét nhiều lần.', {id: id});
        local[id] = true;
        var u = data(state, 'units', id);
        check(!!u, 'INVALID_REFERENCE', 'Nguyên liệu không tồn tại.', {id: id});
        if (a.status === 'active' || a.status === 'completed') {
          check(!activeUnits[id], 'INVALID_ASSEMBLY', 'Một UID thuộc nhiều phiếu cắm.', {id: id});
          activeUnits[id] = record.id;
          check(u.assemblyId === record.id && u.status === (a.status === 'active' ? 'reserved' : 'assembled'), 'INVALID_ASSEMBLY', 'Nguyên liệu chưa được giữ/cắm đúng phiếu.', {id: id});
        }
      });
      quantityLines(a).forEach(function (line) {
        var p = data(state, 'products', line.productId);
        check(!!p && p.trackingMode === 'quantity', 'INVALID_ASSEMBLY', 'Vật tư định lượng không hợp lệ.');
        nonnegative(line.quantity, 'Số lượng vật tư');
        check(line.quantity > 0, 'INVALID_ASSEMBLY', 'Số lượng vật tư phải dương.');
      });
      money(a.laborCost, 'Công cắm', true);
      money(a.salePrice, 'Giá bán', true);
      if (a.status === 'completed' || a.status === 'dismantled') {
        var output = data(state, 'units', a.outputUnitId);
        check(!!output && output.productId === a.productId && a.unitIds.indexOf(a.outputUnitId) < 0, 'INVALID_ASSEMBLY', 'Thành phẩm không hợp lệ.');
        check(a.status !== 'dismantled' || output.status === 'disposed', 'INVALID_ASSEMBLY', 'Bình đã tháo phải ra khỏi tồn thành phẩm.');
      }
    });
  }
  function validateTransitions(before, after, tx) {
    var changed = Object.create(null), touchedAssemblies = [];
    tx.mutations.forEach(function (m) { changed[key(m.collection, m.id)] = m; });
    function permitted(allowed, message) { check(allowed.indexOf(tx.type) !== -1, 'INVALID_TRANSITION', message); }
    tx.mutations.forEach(function (m) {
      var old = data(before, m.collection, m.id), next = m.data;
      if (m.collection === 'products') {
        permitted(['product', 'receipt', 'assembly'], 'Phiếu này không được sửa danh mục.');
        if (old && old.trackingMode !== next.trackingMode) {
          var used = recordList(before, 'units').some(function (u) { return u.data.productId === m.id; }) || !!data(before, 'stock', m.id);
          check(!used, 'INVALID_TRANSITION', 'Không đổi chế độ quản lý khi đã phát sinh hàng tồn.');
        }
      }
      if (m.collection === 'templates') permitted(['template'], 'Phiếu này không được sửa mẫu cắm.');
      if (m.collection === 'units') {
        if (!old) {
          permitted(['receipt', 'assembly', 'stocktake', 'adjust'], 'Không được tạo UID trong nghiệp vụ này.');
          check(next.status === 'available' && !next.assemblyId, 'INVALID_TRANSITION', 'UID mới phải ở trong kho.');
        } else {
          ['productId', 'code', 'cost', 'batchId', 'receivedAt'].forEach(function (field) { check(same(old[field], next[field]), 'IMMUTABLE_FIELD', 'Không sửa ' + field + ' của UID đã nhập.', {id: m.id}); });
          if (old.status !== next.status) {
            var transition = old.status + '>' + next.status;
            var allowed = {
              'available>reserved': ['reserve'], 'reserved>available': ['release'],
              'reserved>assembled': ['assembly'], 'available>sold': ['sale'],
              'sold>available': ['return'], 'assembled>available': ['dismantle'],
              'assembled>damaged': ['dismantle'], 'assembled>disposed': ['dismantle'],
              'available>disposed': ['dismantle', 'stocktake', 'adjust'],
              'available>damaged': ['stocktake', 'adjust'],
              'damaged>available': ['stocktake', 'adjust']
            }[transition] || [];
            permitted(allowed, 'UID không thể chuyển từ ' + old.status + ' sang ' + next.status + '.');
          } else {
            permitted(['move'], 'Phiếu này không thay đổi trạng thái UID.');
            check(old.status === 'available' && same(old.assemblyId, next.assemblyId), 'INVALID_TRANSITION', 'Chỉ điều chuyển UID đang trong kho.');
          }
        }
      }
      if (m.collection === 'stock') {
        var delta = next.quantity - (old ? old.quantity : 0);
        if (tx.type === 'receipt') check(delta > 0, 'INVALID_TRANSITION', 'Nhập vật tư phải tăng tồn.');
        else if (tx.type === 'sale') check(delta < 0, 'INVALID_TRANSITION', 'Bán vật tư phải giảm tồn.');
        else if (tx.type === 'return' || tx.type === 'dismantle') check(delta > 0, 'INVALID_TRANSITION', 'Hoàn vật tư phải tăng tồn.');
        else if (tx.type === 'assembly') check(delta < 0, 'INVALID_TRANSITION', 'Cắm hoa phải giảm vật tư.');
        else permitted(['stocktake', 'adjust'], 'Phiếu này không được sửa tồn vật tư.');
      }
      if (m.collection === 'assemblies') {
        permitted(['reserve', 'release', 'assembly', 'dismantle'], 'Phiếu này không được sửa bình hoa.');
        if (!old) {
          check(next.status === 'draft' || next.status === 'active', 'INVALID_TRANSITION', 'Phiếu cắm mới phải là nháp hoặc đang cắm.');
          check(!next.outputUnitId, 'INVALID_ASSEMBLY', 'Phiếu nháp chưa có UID thành phẩm.');
        } else if (old.status === 'completed') {
          check(tx.type === 'dismantle' && next.status === 'dismantled', 'INVALID_TRANSITION', 'Bình hoàn thành chỉ được tháo theo phiếu.');
          ['unitIds', 'quantityLines', 'outputUnitId', 'productId', 'laborCost', 'salePrice'].forEach(function (field) { check(same(old[field], next[field]), 'IMMUTABLE_FIELD', 'Không đổi lịch sử cấu thành bình hoa.'); });
        } else {
          check(old.status !== 'dismantled', 'INVALID_TRANSITION', 'Phiếu đã tháo không được dùng lại.');
          check(['draft', 'active', 'completed'].indexOf(next.status) >= 0, 'INVALID_TRANSITION', 'Chưa thể tháo phiếu chưa hoàn thành.');
          if (next.status === 'completed') check(tx.type === 'assembly', 'INVALID_TRANSITION', 'Hoàn thành cần giao dịch cắm hoa.');
          if (next.status !== 'completed') check(!next.outputUnitId, 'INVALID_ASSEMBLY', 'Phiếu chưa hoàn thành không có UID thành phẩm.');
        }
        touchedAssemblies.push({id: m.id, old: old, next: next});
      }
    });
    if (tx.type === 'stocktake' || tx.type === 'adjust') string(tx.meta.reason || tx.label, 'Lý do điều chỉnh', 1000);
    if (tx.type === 'assembly') {
      var completed = touchedAssemblies.filter(function (a) { return a.next.status === 'completed' && a.old && a.old.status !== 'completed'; });
      check(completed.length === 1, 'INVALID_ASSEMBLY', 'Hoàn thành đúng một bình trên mỗi phiếu.');
      var a = completed[0], outputMutation = changed[key('units', a.next.outputUnitId)];
      check(!!outputMutation && !data(before, 'units', a.next.outputUnitId), 'INVALID_ASSEMBLY', 'Phải nhập UID thành phẩm mới cùng giao dịch.');
      check(a.next.unitIds.length + quantityLines(a.next).length > 0, 'INVALID_ASSEMBLY', 'Bình hoa cần ít nhất một nguyên liệu.');
      var required = materialQuantities(a.next);
      Object.keys(required).forEach(function (id) {
        var oldStock = data(before, 'stock', id), newStock = data(after, 'stock', id);
        check(!!oldStock && !!newStock && changed[key('stock', id)] && near(oldStock.quantity - newStock.quantity, required[id]), 'INVALID_ASSEMBLY', 'Phải xuất đủ vật tư trong cùng phiếu cắm.', {productId: id});
      });
      tx.mutations.filter(function (m) { return m.collection === 'stock'; }).forEach(function (m) { check(required[m.id] !== undefined, 'INVALID_ASSEMBLY', 'Xuất vật tư ngoài công thức thực tế.'); });
      a.next.unitIds.forEach(function (id) { check(!!changed[key('units', id)], 'INVALID_ASSEMBLY', 'Phải chuyển mọi UID nguyên liệu trong cùng phiếu.'); });
      var known = true, cost = a.next.laborCost || 0;
      a.next.unitIds.forEach(function (id) { var u = data(before, 'units', id); check(!!u && u.assemblyId === a.id && u.status === 'reserved', 'INVALID_ASSEMBLY', 'Nguyên liệu chưa được giữ cho phiếu cắm.'); if (u.cost === null || u.cost === undefined) known = false; else cost += u.cost; });
      Object.keys(required).forEach(function (id) { var s = data(before, 'stock', id); if (s.cost === null || s.cost === undefined) known = false; else cost += Math.round(s.cost * required[id]); });
      check(known ? outputMutation.data.cost === cost : outputMutation.data.cost == null, 'INVALID_COST', 'Giá vốn thành phẩm không khớp nguyên liệu và công cắm.');
      tx.mutations.filter(function (m) { return m.collection === 'units' && !data(before, 'units', m.id); }).forEach(function (m) { check(m.id === a.next.outputUnitId, 'INVALID_ASSEMBLY', 'Phiếu cắm chỉ tạo một UID thành phẩm.'); });
    }
    if (tx.type === 'dismantle') {
      var dismantled = touchedAssemblies.filter(function (a) { return a.old && a.old.status === 'completed' && a.next.status === 'dismantled'; });
      check(dismantled.length === 1, 'INVALID_ASSEMBLY', 'Tháo đúng một bình trên mỗi phiếu.');
      var dismantledAssembly = dismantled[0], outputBefore = data(before, 'units', dismantledAssembly.old.outputUnitId);
      check(!!outputBefore && outputBefore.status === 'available', 'INVALID_ASSEMBLY', 'Chỉ tháo bình thành phẩm đang trong kho.');
      check(!!changed[key('units', dismantledAssembly.old.outputUnitId)], 'INVALID_ASSEMBLY', 'Phải xuất thành phẩm khỏi tồn khi tháo.');
      dismantledAssembly.old.unitIds.forEach(function (id) { check(!!changed[key('units', id)] && ['available', 'damaged', 'disposed'].indexOf(data(after, 'units', id).status) >= 0, 'INVALID_ASSEMBLY', 'Phải ghi nhận từng nguyên liệu thu hồi/hỏng.'); });
      tx.mutations.filter(function (m) { return m.collection === 'units'; }).forEach(function (m) { check(m.id === dismantledAssembly.old.outputUnitId || dismantledAssembly.old.unitIds.indexOf(m.id) >= 0, 'INVALID_ASSEMBLY', 'Phiếu tháo không được thay đổi UID ngoài bình đang tháo.'); });
      var originallyUsed = materialQuantities(dismantledAssembly.old);
      tx.mutations.filter(function (m) { return m.collection === 'stock'; }).forEach(function (m) {
        var oldStock = data(before, 'stock', m.id), delta = m.data.quantity - (oldStock ? oldStock.quantity : 0);
        check(originallyUsed[m.id] !== undefined && delta <= originallyUsed[m.id] + 0.000001, 'INVALID_ASSEMBLY', 'Không thu hồi nhiều vật tư hơn đã sử dụng.');
      });
    }
  }
  function validateReturn(before, tx) {
    if (tx.type !== 'return') return;
    var saleId = tx.meta.returnOf;
    identifier(saleId, 'Phiếu bán gốc');
    var events = before.events || [], sale = events.filter(function (e) { return e.id === saleId; })[0];
    check(!!sale && sale.type === 'sale', 'INVALID_RETURN', 'Không tìm thấy phiếu bán gốc.');
    tx.mutations.forEach(function (m) {
      check(m.collection === 'units' || m.collection === 'stock', 'INVALID_RETURN', 'Phiếu trả chỉ được hoàn hàng đã bán.');
      var sold = changesOf(sale).filter(function (c) { return c.collection === m.collection && c.id === m.id; })[0];
      check(!!sold, 'INVALID_RETURN', 'Hàng không thuộc phiếu bán này.', {id: m.id});
      var old = data(before, m.collection, m.id);
      if (m.collection === 'units') {
        var latestSale = events.filter(function (e) { return e.type === 'sale' && changesOf(e).some(function (c) { return c.collection === 'units' && c.id === m.id; }); }).slice(-1)[0];
        check(!!old && old.status === 'sold' && sold.data.status === 'sold' && latestSale && latestSale.id === saleId, 'INVALID_RETURN', 'UID không còn thuộc lượt bán này.');
      } else {
        var saleBefore = sold.before;
        check(!!saleBefore, 'INVALID_RETURN', 'Phiếu bán thiếu lượng vật tư gốc.');
        var originalQuantity = saleBefore.quantity - sold.data.quantity, alreadyReturned = 0;
        events.filter(function (e) { return e.type === 'return' && e.meta && e.meta.returnOf === saleId; }).forEach(function (e) { changesOf(e).filter(function (c) { return c.collection === 'stock' && c.id === m.id; }).forEach(function (c) { alreadyReturned += c.data.quantity - c.before.quantity; }); });
        check(m.data.quantity - old.quantity + alreadyReturned <= originalQuantity + 0.000001, 'INVALID_RETURN', 'Lượng trả vượt lượng bán.');
      }
    });
  }
  function validateSaleMeta(before, tx) {
    if (tx.type !== 'sale') return;
    var unitIds = [], quantity = [], cost = 0, known = true;
    tx.mutations.forEach(function (m) {
      check(m.collection === 'units' || m.collection === 'stock', 'INVALID_SALE', 'Phiếu bán chỉ được xuất hàng.');
      var old = data(before, m.collection, m.id);
      check(!!old, 'INVALID_SALE', 'Không bán hàng chưa nhập kho.');
      if (m.collection === 'units') { unitIds.push(m.id); if (old.cost == null) known = false; else cost += old.cost; }
      else {
        var delta = old.quantity - m.data.quantity;
        quantity.push({productId: m.id, quantity: delta});
        check(same(old.cost, m.data.cost), 'IMMUTABLE_FIELD', 'Bán hàng không được sửa giá vốn vật tư.');
        if (old.cost == null) known = false; else cost += Math.round(delta * old.cost);
      }
    });
    if (tx.meta.total !== undefined) money(tx.meta.total, 'Tổng tiền bán');
    if (tx.meta.cost !== undefined) check(known ? tx.meta.cost === cost : tx.meta.cost === null, 'INVALID_COST', 'Giá vốn phiếu bán không khớp hàng thực xuất.');
    if (tx.meta.unitIds !== undefined) check(Array.isArray(tx.meta.unitIds) && same(tx.meta.unitIds.slice().sort(), unitIds.sort()), 'INVALID_SALE', 'Danh sách UID phiếu bán không khớp biến động.');
    if (tx.meta.quantityLines !== undefined) {
      check(Array.isArray(tx.meta.quantityLines) && tx.meta.quantityLines.length === quantity.length, 'INVALID_SALE', 'Danh sách vật tư phiếu bán không khớp biến động.');
      var seen = Object.create(null);
      tx.meta.quantityLines.forEach(function (line) {
        var actual = quantity.filter(function (q) { return q.productId === line.productId; })[0];
        check(!!actual && !seen[line.productId] && typeof line.quantity === 'number' && near(actual.quantity, line.quantity), 'INVALID_SALE', 'Số lượng vật tư phiếu bán không khớp biến động.');
        seen[line.productId] = true;
      });
    }
  }
  function prepare(before, transaction, deviceId, now) {
    var tx = normalizeTransaction(transaction, deviceId);
    var next = {entities: Object.assign(Object.create(null), before.entities), events: before.events || [], latestSeq: before.latestSeq || 0};
    var seen = Object.create(null), changes = [];
    tx.mutations.forEach(function (m) {
      check(object(m) && COLLECTIONS.indexOf(m.collection) !== -1, 'INVALID_INPUT', 'Nhóm dữ liệu không hợp lệ.');
      identifier(m.id, 'ID bản ghi');
      check(Number.isSafeInteger(m.baseRevision) && m.baseRevision >= 0, 'INVALID_INPUT', 'Phiên bản bản ghi không hợp lệ.');
      check(object(m.data) && canonical(m.data).length <= 20000, 'INVALID_INPUT', 'Dữ liệu bản ghi không hợp lệ hoặc quá lớn.');
      check(m.data.id === undefined || m.data.id === m.id, 'INVALID_INPUT', 'ID dữ liệu không khớp.');
      var k = key(m.collection, m.id), old = before.entities[k];
      check(!seen[k], 'DUPLICATE_MUTATION', 'Một bản ghi xuất hiện hai lần trong phiếu.', {id: m.id});
      seen[k] = true;
      check((old ? old.revision : 0) === m.baseRevision, 'REVISION_CONFLICT', 'Dữ liệu đã thay đổi trên thiết bị khác; cần đối soát.', {collection: m.collection, id: m.id, expected: m.baseRevision, actual: old ? old.revision : 0});
      var change = {collection: m.collection, id: m.id, revision: m.baseRevision + 1, data: JSON.parse(JSON.stringify(m.data)), before: old ? old.data : null};
      changes.push(change);
      next.entities[k] = {collection: m.collection, id: m.id, revision: change.revision, data: change.data};
    });
    validateCatalog(next);
    validateAssemblies(next);
    validateTransitions(before, next, tx);
    validateSaleMeta(before, tx);
    validateReturn(before, tx);
    var event = {seq: next.latestSeq + 1, id: tx.id, deviceId: tx.deviceId, type: tx.type, label: tx.label, occurredAt: tx.occurredAt, committedAt: now, meta: tx.meta, changes: changes};
    return {transaction: tx, event: event, state: next};
  }
  return {COLLECTIONS: COLLECTIONS, TYPES: TYPES, fail: fail, check: check, identifier: identifier, canonical: canonical, key: key, normalizeTransaction: normalizeTransaction, prepare: prepare};
})();

if (typeof module !== 'undefined') module.exports = NxdDomain;
