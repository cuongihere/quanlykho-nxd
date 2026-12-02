# Giao thức đồng bộ v1

Tất cả thao tác có dữ liệu dùng `POST` JSON tới URL triển khai Apps Script kết thúc bằng `/exec`.

```json
{
  "action": "pull",
  "deviceId": "550e8400-e29b-41d4-a716-446655440000",
  "token": "KHÓA_ĐƯỢC_CẤP_CHO_THIẾT_BỊ",
  "after": 0,
  "limit": 100
}
```

Khóa trong ví dụ chỉ là placeholder. Token không nằm trong URL, repository hay file cấu hình build. Mỗi thiết bị dùng token riêng nhập khi cấu hình, lưu qua kho thông tin bảo mật của hệ điều hành. Máy chủ chỉ lưu SHA-256 của token trong Script Properties.

## HTTP, lỗi và kết nối

- ContentService thường trả redirect `302/303` tới `https://script.googleusercontent.com/...`. Native client gửi POST một lần, sau đó theo redirect bằng **GET**, không gửi lại body/token. Chỉ cho phép HTTPS và host Google ContentService xác định, giới hạn số redirect. Không theo URL tùy ý từ dữ liệu QR.
- Apps Script không cho tùy ý đặt status code như REST server; phải đọc `ok` trong JSON, không coi HTTP 200 là xác nhận giao dịch.
- `ping` trả `{ok:true, protocol:1, warehouseId, latestSeq, serverTime}`. `warehouseId` là ID spreadsheet, dùng nhận diện kho và ngăn nhầm database. Client phải dừng khi `warehouseId` bất ngờ thay đổi, không tự đưa pending cũ sang kho mới.
- Lỗi: `{ok:false,error:{code,message,retryable,details}}`. `BUSY`/`SERVER_ERROR` có thể thử lại với backoff; `REVISION_CONFLICT`, `IDEMPOTENCY_MISMATCH`, lỗi nghiệp vụ cần đối soát. `UNAUTHORIZED` cần kiểm tra kết nối. `CURSOR_AHEAD` hoặc `CORRUPT_STORAGE` cần kiểm tra dataset/sao lưu, không tự reset cursor.
- Chu kỳ kiểm tra khi app đang mở do client thực hiện; Apps Script không đẩy realtime tới thiết bị. Tắt app có thể tạm ngưng đồng bộ.

## Commit

```json
{
  "action": "commit",
  "deviceId": "550e8400-e29b-41d4-a716-446655440000",
  "token": "KHÓA_THIẾT_BỊ",
  "transaction": {
    "id": "7c644e1b-f1ee-4c9b-9a81-f766772672b8",
    "deviceId": "550e8400-e29b-41d4-a716-446655440000",
    "type": "sale",
    "label": "Bán 1 cành hoa hồng trắng",
    "occurredAt": "2026-12-02T02:00:00.000Z",
    "meta": {"customer": "Khách lẻ"},
    "mutations": [{
      "collection": "units",
      "id": "UID-EXAMPLE",
      "baseRevision": 1,
      "data": {
        "id": "UID-EXAMPLE",
        "productId": "PRODUCT-EXAMPLE",
        "code": "HHT-000001",
        "status": "sold",
        "cost": 15000,
        "assemblyId": null,
        "location": "Kệ A",
        "batchId": "LO-1",
        "receivedAt": "2026-12-01T02:00:00.000Z"
      }
    }]
  }
}
```

`mutations[].data` là toàn bộ bản ghi kế tiếp, không phải patch từng trường. `baseRevision=0` nghĩa là tạo mới. ID bất biến sinh tại client. Hai thiết bị sửa cùng phiên bản: một commit được ghi; commit còn lại nhận `REVISION_CONFLICT`. Không tự đổi baseRevision rồi gửi lại phiếu kho đã bị từ chối.

Mỗi giao dịch phải có 1–200 mutations; một bản ghi chỉ xuất hiện một lần. Bộ kiểm tra chạy trên trạng thái dự kiến của **toàn bộ** phiếu trước khi ghi. Mọi cập nhật entity + event + hash chống trùng + sequence được ghi bằng **một `Sheets.Spreadsheets.batchUpdate`** khi đang giữ ScriptLock.

Kết quả:

```json
{
  "ok": true,
  "warehouseId": "ID_SPREADSHEET",
  "duplicate": false,
  "event": {
    "seq": 3,
    "id": "7c644e1b-f1ee-4c9b-9a81-f766772672b8",
    "deviceId": "550e8400-e29b-41d4-a716-446655440000",
    "type": "sale",
    "label": "Bán 1 cành hoa hồng trắng",
    "occurredAt": "2026-12-02T02:00:00.000Z",
    "committedAt": "2026-12-02T02:00:01.000Z",
    "meta": {"customer": "Khách lẻ"},
    "changes": [{"collection":"units","id":"UID-EXAMPLE","revision":2,"data":{},"before":{}}]
  }
}
```

Trong ví dụ phản hồi, `data`/`before` rút gọn; thực tế chứa bản ghi sau/trước. Client có thể bỏ qua `before` khi áp dụng state nhưng cần giữ event để xem lịch sử. Retry cùng ID + payload chuẩn hóa trả lại đúng event cũ và `duplicate:true`, kể cả baseRevision đã cũ. Cùng ID với nội dung khác bị từ chối.

## Pull

`{action:"pull",deviceId,token,after:0,limit:100}` trả:

```json
{"ok":true,"warehouseId":"ID_SPREADSHEET","events":[],"cursor":0,"hasMore":false,"latestSeq":0}
```

Các event luôn tăng liên tục theo `seq`. Tiếp tục đọc khi `hasMore=true`. Ghi event, state đã xác nhận, ACK của outbox và cursor trong **một transaction SQLite**. Không tăng cursor chỉ dựa vào ACK commit: nếu ACK có seq=12 trong khi cursor=9 thì còn event 10–11 phải tải về. Pending local là lớp riêng, không trộn vào state đã xác nhận rồi cộng thêm lần nữa.

## Entity và nghiệp vụ

| Collection | Trường chính |
|---|---|
| `products` | `id,sku,name,category,unit,trackingMode,salePrice,lowStock`; `trackingMode`: `serialized` hoặc `quantity`; tùy chọn `imageId,description,archived` |
| `units` | `id,productId,code,status,cost,assemblyId,location,batchId,receivedAt`; `cost` nguyên VND hoặc null |
| `stock` | `id=productId,productId,quantity,cost`; quantity có thể là số lẻ; cost là giá vốn bình quân theo đơn vị |
| `assemblies` | `id,name,productId,outputUnitId,unitIds,quantityLines,status,laborCost,salePrice`; draft có thể chưa có productId |
| `templates` | `id,name,lines:[{productId,quantity}],laborCost,salePrice` |

Trạng thái UID: `available,reserved,assembled,sold,damaged,disposed`. Trạng thái phiếu cắm: `draft,active,completed,dismantled`.

| Type | Quy tắc |
|---|---|
| `product` | Tạo/sửa danh mục, SKU không trùng; không đổi trackingMode khi đã có hàng |
| `receipt` | UID mới available; tăng vật tư; bình tồn đầu kỳ được nhập với cost=null và không cần BOM |
| `sale` | available→sold hoặc giảm vật tư; không bán UID reserved/assembled |
| `return` | sold→available hoặc hoàn vật tư; `meta.returnOf` bắt buộc là ID phiếu bán, không trả vượt lượng bán |
| `reserve` | Lưu nháp hoặc giữ nguyên liệu available→reserved và cập nhật assembly active nguyên khối |
| `release` | reserved→available, xóa assemblyId và bỏ khỏi danh sách unitIds của phiếu cùng giao dịch |
| `assembly` | Hoàn thành một phiếu cắm; reserved→assembled, xuất đúng quantityLines, tạo output UID; giá vốn tính theo nguyên liệu + công |
| `dismantle` | Chỉ tháo output còn available; output→disposed, nguyên liệu→available/damaged/disposed; lượng vật tư thu hồi không lớn hơn đã dùng |
| `move` | Chỉ đổi vị trí UID available; không sửa giá vốn, mã, sản phẩm, lô hay ngày nhập |
| `stocktake`,`adjust` | Phiếu chênh lệch có lý do; không sửa tổng tồn bằng snapshot toàn kho |
| `template` | Lưu công thức theo SKU/productId; không thay đổi lịch sử thành phẩm |

## Ảnh

- Upload: `{action:"uploadImage",deviceId,token,imageId,mimeType,dataBase64}` → `{ok:true,warehouseId,image:{id,mimeType,size},duplicate}`.
- Download: `{action:"getImage",deviceId,token,imageId}` → `{ok:true,warehouseId,image:{id,mimeType,dataBase64}}`.
- ID ảnh mới cho mỗi nội dung mới. Gửi lại cùng ID + bytes là idempotent; khác bytes báo `IDEMPOTENCY_MISMATCH`.
- PNG/JPEG/WebP ≤1.500.000 byte. Kiểm tra header định dạng; lưu file theo imageId trong thư mục riêng tư. Không nhận đường dẫn Drive tùy ý.
- Lỗi ảnh không rollback giao dịch kho. Queue ảnh riêng có thể retry; `IMAGE_NOT_FOUND` nghĩa là thiết bị tạo ảnh chưa upload xong hoặc file đã mất.
