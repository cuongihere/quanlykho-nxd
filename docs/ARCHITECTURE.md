# Kiến trúc ứng dụng

Tài liệu này mô tả **mã đã triển khai trong bản 0.2**, để người phát triển tiếp tục đúng luồng kho, đồng bộ và in tem. Hướng dẫn người dùng ở [HUONG_DAN_CHAY.md](HUONG_DAN_CHAY.md); cấu hình máy chủ ở [GOOGLE_SETUP.md](GOOGLE_SETUP.md); hợp đồng JSON đầy đủ ở [backend/API.md](../backend/API.md).

## 1. Thành phần và nơi lưu dữ liệu

| Thành phần | Vai trò | Mã nguồn |
|---|---|---|
| Flutter Windows / Android | Giao diện dùng chung, quét UID, nhập/xuất, cắm hoa, kiểm kê | [lib/ui](../lib/ui), [main.dart](../lib/main.dart) |
| InventoryController | Điểm ghi nghiệp vụ duy nhất; kiểm tra trạng thái, tạo phiếu, dựng tồn dự kiến, điều phối đồng bộ | [inventory_controller.dart](../lib/application/inventory_controller.dart) |
| SQLite từng thiết bị | Dữ liệu đã xác nhận, phiếu chờ, lịch sử, cursor, cấu hình, cache và hàng đợi ảnh | [native_platform.dart](../lib/data/native_platform.dart) |
| Kho khóa của hệ điều hành | Giữ token riêng của thiết bị qua `flutter_secure_storage` | `NativeTokenVault` trong cùng file |
| Apps Script | Xác thực thiết bị, khóa ghi, kiểm tra nghiệp vụ, chống trùng, cung cấp feed sự kiện | [Code.gs](../backend/Code.gs), [Domain.gs](../backend/Domain.gs) |
| Google Sheets / Drive của gia đình | Sheets giữ trạng thái và nhật ký chung; Drive giữ ảnh riêng tư và bản sao lưu Sheets | [backend](../backend) |
| In tem riêng thiết bị | Renderer QR/tiếng Việt, PDF, TSPL/ZPL, TCP trực tiếp, cấu hình IP/khổ giấy trong JSON riêng | [lib/printing](../lib/printing), [hướng dẫn in LAN](IN_TEM_LAN.md) |

PC không làm máy chủ cho điện thoại. Mỗi máy ghi local trước, liên lạc trực tiếp với cùng Apps Script khi có mạng. Không dùng Supabase, Firebase, máy chủ riêng hoặc dịch vụ AI trong runtime.

UI gọi controller; UI không ghi SQLite hoặc sửa số tồn trực tiếp. Dịch vụ camera, chọn/nén ảnh, chia sẻ/xuất file được nối qua [UiServices](../lib/ui/services.dart) và [device_services.dart](../lib/platform/device_services.dart). In tem dùng `LabelPrintingService` riêng, nối vào cùng các nút in qua `UiServices`; một service dùng chung để ngăn hai lượt in/probe chạy đồng thời.

`LabelRenderer` tạo bitmap đơn sắc chứa QR nguyên UID, dùng cùng bitmap cho preview, PDF và TSPL/ZPL. Cấu hình máy in ở `nxd_printer_settings.json` trong thư mục hỗ trợ ứng dụng, không nằm trong snapshot/outbox/backup kho và không đồng bộ lên Google. Toàn bộ lượt in được render trước khi mở socket. Gửi TCP chỉ có một lần thử; không áp dụng backoff/idempotency của đồng bộ kho cho máy in vì máy có thể đã in trước khi mất kết nối. In lại giữ nguyên UID và không gọi controller ghi kho.

## 2. Mô hình dữ liệu

Các kiểu Dart nằm trong [models.dart](../lib/domain/models.dart). Mỗi entity đồng bộ có envelope `{collection, id, revision, data}`; `revision` tăng tại máy chủ. Giá tiền là số nguyên VND; giá vốn chưa biết là `null`, không biến thành 0.

| Collection | Nội dung và quy tắc |
|---|---|
| `products` | SKU chung: tên, nhóm, đơn vị, giá bán, ngưỡng tồn, ảnh, ghi chú, `archived`. `trackingMode` là `serialized` hoặc `quantity`. SKU duy nhất; không đổi kiểu theo dõi khi đã phát sinh hàng. |
| `units` | Một bản ghi cho một cành/bình/thành phẩm vật lý: UUID bất biến, mã đọc được, productId, trạng thái, giá vốn, vị trí, lô, ngày nhập, assemblyId. Không tạo UID mới khi in lại tem. |
| `stock` | Vật tư theo số lượng: `id = productId`, quantity có thể lẻ, cost là giá vốn bình quân đơn vị. Lô của vật tư số lượng chưa được tách thành sổ riêng. |
| `assemblies` | Phiếu cắm, danh sách UID thực tế, vật tư số lượng, công cắm, giá bán, SKU/UID đầu ra. `templateId` và `templateLines` giữ nguồn và bản chụp công thức khi tạo từ mẫu. |
| `templates` | Công thức theo productId và số lượng; sửa mẫu không sửa thành phẩm đã làm. |

Danh mục đang dùng lấy từ `products`; `allProducts` bao gồm SKU ngừng sử dụng để quản lý và khôi phục. Hàng/lịch sử không bị xóa cứng để che chênh lệch.

QR chứa UUID của đơn vị. Tra cứu nhận UUID, mã chữ trên tem hoặc tiền tố `nxd:unit:`. Số lượng bán của hàng serialized đến từ các UID được chọn, không suy ra bằng cách quét SKU chung nhiều lần.

### Vòng đời hàng và phiếu cắm

| Thao tác | Chuyển trạng thái và ảnh hưởng tồn |
|---|---|
| Nhập hàng | Tạo UID `available`, hoặc tăng `stock.quantity`. Bình có sẵn được nhập thẳng dưới SKU thành phẩm; không cần bịa BOM hoặc trừ nguyên liệu lần nữa. |
| Lấy nguyên liệu cắm | UID `available → reserved`, gắn phiếu; phiếu chuyển `draft → active`. UID này không còn bán tự do. |
| Trả nguyên liệu thừa | `reserved → available`, bỏ liên kết với phiếu. |
| Hoàn thành | Các UID đã giữ chuyển `assembled`; trừ vật tư số lượng; tạo một UID thành phẩm `available`; phiếu thành `completed`. Tất cả cùng một giao dịch. |
| Bán / nhận lại | `available → sold`; nhận lại toàn bộ phiếu bán đổi về `available`, tham chiếu `meta.returnOf`. Bản này chưa có giao diện trả một phần phiếu. |
| Tháo bình | Chỉ áp dụng với thành phẩm còn trong kho. Đầu ra thành `disposed`; nguyên liệu về `available` hoặc `damaged`; vật tư số lượng được thu hồi nếu người dùng chọn. Phiếu thành `dismantled`. |
| Kiểm kê | Lập phiếu điều chỉnh có lý do: UID thiếu thành `damaged`, UID tìm lại từ `damaged → available`, vật tư điều chỉnh theo số kiểm đếm. Không khôi phục hàng đã bán bằng kiểm kê. |

Mẫu cắm chỉ gợi ý số lượng SKU; người dùng vẫn chọn/quét từng UID lấy thật. Vật tư số lượng trong nháp **chưa được giữ chỗ**, chỉ kiểm tra và trừ lúc hoàn thành.

Giá vốn UID nhập được giữ bất biến. Thành phẩm hoàn thành giữ tổng giá nguyên liệu và công tại `outputUnit.cost`; nhập thêm vật tư giá khác không đổi giá vốn bình cũ. Có thành phần chưa biết giá thì giá vốn thành phẩm cũng chưa biết. Phiếu bán giữ tổng tiền và giá vốn lúc bán trong metadata. Hoàn/thu hồi vật tư số lượng giữ giá bình quân đang có; đây chưa phải sổ giá vốn kế toán theo từng lô.

## 3. Ghi local và cách tính tồn

`InventoryStore` có triển khai SQLite và Memory trong [inventory_store.dart](../lib/data/inventory_store.dart). SQLite dùng bốn bảng: `confirmed_entities`, `outbox`, `events`, `metadata`; mở với WAL và synchronous FULL. Metadata giữ cursor, cấu hình, thời điểm sync và cache ảnh.

Mỗi nghiệp vụ chạy qua hàng ghi tuần tự của controller:

1. Kiểm tra trên trạng thái đã xác nhận cộng các phiếu chờ còn hợp lệ.
2. Tạo transaction UUID và toàn bộ mutations; ghi rõ baseRevision dự kiến, cùng các phiếu tiền đề trong `meta.dependsOn`.
3. Lưu outbox và trạng thái local trong một transaction SQLite. Nếu lưu thất bại, khôi phục trạng thái bộ nhớ trước thao tác.
4. Cập nhật UI rồi yêu cầu đồng bộ nếu đã cấu hình.

Không cộng trực tiếp phiếu chờ vào bản ghi đã xác nhận. `StockSummary` tách **confirmed**, **projected**, **pending**, và số UID đang reserved/assembled. Với hàng serialized, confirmed/projected đếm UID `available`; hàng đang cắm và thuộc bình được trình bày riêng. Tồn xác nhận chỉ phản ánh dữ liệu máy đã tải gần nhất.

Bản đầu lưu snapshot local nguyên khối trong transaction SQLite, phù hợp kho gia đình. Tối ưu ghi từng dòng và dọn cache ảnh theo dung lượng là phần phát triển sau; không được đổi sang ghi đè snapshot toàn kho lên Google.

## 4. Đồng bộ và xử lý xung đột

Transport ở [sync_transport.dart](../lib/data/sync_transport.dart) gửi POST JSON tới URL Apps Script HTTPS `/exec`. Redirect ContentService được đọc bằng GET, không gửi lại token/body; host được giới hạn và có timeout. Máy được cấp token riêng; phía server giữ SHA-256 của token. `warehouseId` được ghim khi kết nối để ngăn trộn kho khác vào cache/outbox hiện có.

Một lượt đồng bộ gồm:

1. Pull các event sau cursor, tối đa 100 mỗi trang; kiểm tra sequence liên tục.
2. Áp dụng event, xác nhận/xóa đúng outbox đã nhận, và ghi cursor **cùng transaction local**.
3. Đối chiếu lại pending theo revision và phiếu tiền đề; gửi các phiếu còn hợp lệ theo thứ tự.
4. Nhận ACK, áp dụng trạng thái xác nhận, rồi pull lần nữa để lấy cả giao dịch từ máy khác.
5. Xử lý upload/download ảnh riêng. Lỗi ảnh không hủy các phiếu kho đã xác nhận.

ACK commit không tự đẩy cursor lên: ACK seq 12 không chứng minh máy đã nhận event 10–11. Mất ACK được khôi phục bằng pull hoặc gửi lại **cùng transaction ID và payload**; server trả event cũ, không thực hiện xuất kho lần hai.

Server giữ `ScriptLock`, kiểm tra idempotency trước revision, kiểm tra toàn bộ phiếu, rồi ghi entities + event + hash + sequence bằng một `Sheets.Spreadsheets.batchUpdate`. Hai máy xử lý cùng UID: chỉ một phiên bản được nhận. Phiếu thất bại và các phiếu phụ thuộc chuyển `conflict`, không tự nâng revision để ép ghi. Người dùng đối soát thực tế; đóng phiếu lỗi giữ audit với trạng thái `cancelled`, sau đó lập phiếu mới nếu cần.

Mất mạng/lỗi tạm thời giữ pending và thử lại với backoff. App đồng bộ sau nghiệp vụ, khi quay lại foreground và định kỳ khoảng 30 giây khi mở. Không có push, dịch vụ Android chạy nền liên tục hay bảo đảm cập nhật giữa hai máy khi mất mạng/đóng ứng dụng.

## 5. Ảnh, sao lưu và demo

Ảnh dùng UUID `imageId`, không dùng đường dẫn ổ cứng của máy khác. Bytes được cache local, có cờ upload pending riêng; backend lưu trong thư mục Drive riêng tư. Giới hạn hiện tại 1.500.000 byte cho PNG/JPEG/WebP. Entity có thể tới máy khác trước ảnh; UI tạm dùng ảnh thay thế rồi tải lại ở lần sync sau.

JSON backup phiên bản 1 gồm confirmed, outbox, events, cursor, ảnh, cấu hình và danh tính thiết bị; **không có token**. Khôi phục chỉ vào kho local trống, xóa token cũ, yêu cầu nhập lại khóa. Backup phục hồi giữ transaction/device ID để retry đúng, nên dùng cho thiết bị thay thế; không nhân bản rồi vận hành hai máy cùng danh tính. Máy thứ hai bình thường có ID mới và pull dữ liệu chung.

Backend có `backupNxd` và `enableDailyBackup`: sao chép Sheets nhất quán, giữ 14 bản gần nhất. Ảnh nằm ở thư mục Drive riêng, không được nhân bản theo từng bản sao Sheets. Không sửa trực tiếp các sheet hệ thống hoặc tự hạ cursor khi phục hồi máy chủ.

Demo dùng `MemoryInventoryStore` riêng, không gửi Google và không ghi lên kho thật. Thoát demo tải lại store thật. **Web chỉ là preview demo trong bộ nhớ**, không phải client kho production; tải lại trang mất các thao tác thử. Bản native cũng khởi đầu kho trống, chỉ có dữ liệu mẫu khi người dùng chọn.

## 6. Bằng chứng kiểm thử và phần còn phải xác minh

| Nhóm | Kiểm tra |
|---|---|
| [Domain](../test/domain/inventory_controller_test.dart) | UID riêng, chuyển trạng thái, cắm/tháo, hoàn hàng, giá vốn chưa biết/bất biến, rollback local, cách ly demo |
| [SQLite](../test/data/sqlite_store_test.dart) | Lưu disk, đóng/mở lại, giữ revision/outbox/cursor/lịch sử/ảnh chờ cùng nhau |
| [Sync](../test/data/sync_test.dart) | Mất ACK, hai máy trùng/khác UID, dependency conflict, warehouseId, cursor gap, ảnh lỗi độc lập, redirect HTTP |
| [Domain contract](../test/data/protocol_integration_test.dart) | Phiếu thật từ Dart chạy qua validator JavaScript của backend |
| [API contract](../test/integration/backend_contract_test.dart) | Dart controller chạy qua `doPost`, auth/lock/batch/pull và các dịch vụ Google giả lập |
| [UI](../test/ui/inventory_flows_test.dart), [render](../test/smoke/screens_test.dart) | Tương tác luồng chính và render giao diện Flutter |

Các test tự động không thay việc thử deployment Google thật, camera trên điện thoại, in tem vật lý và cập nhật APK với khóa ký ổn định. Trạng thái build/kiểm chứng thực tế của lần bàn giao nằm trong [VALIDATION.md](VALIDATION.md). Chưa triển khai đồng bộ web production, phân quyền nhiều vai trò, sổ kế toán, theo dõi công nợ, hay background sync khi app đã bị đóng.
