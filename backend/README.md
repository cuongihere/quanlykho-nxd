# Backend Google — Kho Hoa Gia Đình

Backend chạy trong **một dự án Google Apps Script**, dùng Sheets làm nhật ký và bản ghi đã xác nhận; Drive lưu ảnh riêng tư và sao lưu. Windows/Android gọi cùng URL `/exec`, không cần PC mở liên tục.

- [Cài đặt từng bước](../docs/GOOGLE_SETUP.md).
- [Giao thức đồng bộ](API.md).
- `Domain.gs`: quy tắc kho độc lập với Google.
- `Code.gs`: xác thực thiết bị, khóa, ghi nguyên tử, API ảnh và tiện ích cài đặt/sao lưu.
- `appsscript.json`: cấu hình runtime, múi giờ, quyền và Advanced Sheets service.

## Kiểm thử

```sh
cd backend
npm test
```

Không cần `npm install`: test chỉ dùng thư viện chuẩn Node 20+. Các test chạy chính `Domain.gs` và `Code.gs` trong mô phỏng Google Sheets, bao gồm kiểm tra thất bại ở cuối batch không để lại dữ liệu ghi dở. Đây **không phải** kiểm thử trên tài khoản Google thật. Trước khi nhập kho thật cần thực hiện bài thử hai thiết bị trong hướng dẫn cài đặt.

Từ thư mục gốc repository, chạy kiểm thử tích hợp Flutter với backend JavaScript:

```sh
flutter test test/integration/backend_contract_test.dart
```

Test khởi chạy `backend/tests/harness.cjs` bằng Node và nối hai `InventoryController` thật vào `doPost`: đăng ký đúng UUID thiết bị, xác thực, gửi phiếu nhập, tải nhật ký theo cursor, phát hiện bán trùng UID, phục hồi phiếu sau khi mất phản hồi, lỗi batch nguyên tử và truyền ảnh. Harness chỉ dùng để kiểm thử cục bộ; không đưa các lệnh `testRegister`/`testFault` lên Apps Script.

## Giới hạn thiết kế

- Quy mô kho gia đình: mỗi commit đọc danh mục bản ghi hiện tại để kiểm tra liên kết. Cần đo lại tốc độ/quota nếu nhật ký và số UID tăng lớn.
- Mỗi giao dịch tối đa 200 thay đổi, mỗi bản ghi tối đa 20.000 ký tự JSON, tổng yêu cầu giao dịch khoảng 400.000 ký tự. Nhập số lượng lớn cần chia phiếu.
- Lịch sử không tự xóa; mỗi trang đồng bộ tối đa 100 giao dịch.
- Ảnh PNG/JPEG/WebP, tối đa 1.500.000 byte sau nén. Không dùng ảnh công khai hay URL Drive chia sẻ.
- Một khóa thiết bị có toàn quyền nghiệp vụ trong kho gia đình. Đây chưa phải hệ thống nhiều vai trò nhân viên/quản trị.
- Khóa `ScriptLock` chỉ bảo vệ các yêu cầu đi qua cùng dự án Apps Script. Không sửa trực tiếp sheet, không triển khai backend thứ hai cùng ghi một sheet.
- Các bản sao lưu tự động chứa database. Thư mục ảnh phải được giữ riêng; xóa thư mục ảnh sẽ làm mất ảnh dù database còn bản sao.

## Nguồn kỹ thuật

- [Google LockService](https://developers.google.com/apps-script/reference/lock/lock-service): khóa theo dự án Apps Script.
- [Sheets batch requests](https://developers.google.com/workspace/sheets/api/guides/batch): tất cả subrequest trong batch được áp dụng nguyên tử.
- [Apps Script web apps](https://developers.google.com/apps-script/guides/web): `doPost`, kiểu triển khai và quyền thực thi.
- [Content Service](https://developers.google.com/apps-script/guides/content): phản hồi qua redirect; client phải hỗ trợ.
- [Quotas](https://developers.google.com/apps-script/guides/services/quotas): các hạn mức có thể thay đổi theo tài khoản và chính sách Google.
