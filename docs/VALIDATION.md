# Kiểm chứng phiên bản 0.1.0

Ngày 02/12/2026. Tài liệu ghi những gì đã thực thi, tách biệt với bước cài đặt thực tế còn lại.

## Kết quả tại môi trường phát triển

Flutter 3.50.1, Dart 3.14, Linux x64.

| Kiểm tra | Kết quả |
|---|---|
| `flutter analyze` | Không có lỗi hoặc cảnh báo |
| `flutter test --reporter expanded` | **41/41 pass** |
| `node --test backend/tests/*.test.cjs` | **18/18 pass** |
| `flutter build web --release` | Build thành công, web chỉ chạy kho mẫu |
| Render 14 route ở 5 kích thước | Không phát hiện overflow/assertion; 70 PNG trong `docs/ui/screenshots/` |

## Những tình huống đã kiểm tra

| Phần | Bằng chứng |
|---|---|
| SKU/UID và nghiệp vụ | `test/domain/inventory_controller_test.dart`: ID riêng, chặn trùng, reserve/release, hoàn thành/tháo bình, nhập thành phẩm cũ, nhận lại, kiểm kê, giá vốn lịch sử, rollback khi lưu lỗi, demo cách ly |
| SQLite thật | `test/data/sqlite_store_test.dart`: lưu file database, đóng và mở lại, kiểm tra confirmed, revision, outbox, cursor, event, settings và ảnh chờ |
| Đồng bộ phía app | `test/data/sync_test.dart`: lost ACK/idempotent retry, hai máy cùng/khác UID, dependency conflict, cursor gap, pin kho, ảnh lỗi không chặn phiếu, HTTP redirect an toàn |
| Hợp đồng luật nghiệp vụ | `test/data/protocol_integration_test.dart`: payload từ controller Dart thực thi qua `Domain.gs` thật |
| Hợp đồng toàn API | `test/integration/backend_contract_test.dart`: hai controller thật gọi `doPost`/`Code.gs` qua Node harness, UUID/token, pull phân trang, mất phản hồi, restart outbox, ghi batch thất bại, ảnh hai chiều |
| Backend | 18 test thực thi `Code.gs` và `Domain.gs`: xác thực, khóa, revision, chống gửi trùng, ghi nguyên tử, tranh UID, âm tồn, assembly, giá vốn, trả/tháo, payload spreadsheet và ảnh |
| Thao tác UI | 4 test: nhập số nguyên/sinh UID/in tem callback/chặn gửi lại; quét trùng/bán một UID; kiểm kê vật tư về 0; từ chi tiết UID đến giữ nguyên liệu/hoàn thành bình |
| Responsive | Desktop 1366×768, 1920×1080; điện thoại 360×800, 390×844, 412×915; 14 route mỗi kích thước và menu 360dp |

Các kiểm thử Apps Script dùng **fake Google services** để thực thi code API/luật thật trong Node. Chúng kiểm tra contract và cách xử lý lỗi, không xác minh quyền tài khoản, quota hay độ trễ của deployment Google thật. Test in tem ở UI kiểm tra callback; chưa in ra máy in vật lý.

## Bản cài native

Workflow [Kiểm thử và tạo bản cài](https://github.com/cuongihere/quanlykho-nxd/actions/workflows/build.yml) chạy kiểm thử trước, sau đó build Windows release và Android debug. Chỉ tải artifact của lần chạy đã thành công. Kết quả native được cập nhật sau lần chạy CI đầu tiên.

## Các bước nghiệm thu thực tế còn lại

1. Cài Apps Script bằng tài khoản Google chủ kho theo [GOOGLE_SETUP.md](GOOGLE_SETUP.md), cấp khóa riêng cho UUID từng máy.
2. Windows nhập 10 cành; Android tải đủ 10 UID. Tắt Windows, Android bán một cành; mở lại Windows để kiểm tra còn 9.
3. Hai máy cùng chọn một UID: chỉ một phiếu được xác nhận, phiếu kia hiện đối soát. Kiểm tra xử lý vật lý trước khi loại phiếu lỗi khỏi tồn dự kiến.
4. Ngắt mạng rồi nhập/cắm/bán; đóng/mở app để kiểm tra phiếu chờ; có mạng lại đồng bộ, không tạo đôi UID hoặc trừ hai lần.
5. Thử camera Android, scanner USB Windows, chụp/chọn ảnh và in QR bằng máy in thực tế.
6. Thử xuất JSON và khôi phục trên thiết bị thử nghiệm trống; khôi phục server backup trên dữ liệu thử trước khi dùng cho kho thật.
7. Chuẩn bị khóa ký Android ổn định trước chuỗi cập nhật lâu dài. APK CI hiện là bản thử nghiệm ký debug.

Không đánh dấu các bước trên hoàn thành chỉ vì kiểm thử tự động hoặc build đã thành công.
