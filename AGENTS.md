# AGENTS.md — hướng dẫn phát triển quanlykho-nxd

## Đọc trước khi làm việc
1. [README.md](README.md), [yêu cầu](docs/REQUIREMENTS.md), [kiến trúc](docs/ARCHITECTURE.md) — phạm vi đã làm, nghiệp vụ và cách lưu/đồng bộ dữ liệu.
2. [docs/ui/UI_SPEC.md](docs/ui/UI_SPEC.md) — design system, responsive shell, route, component, nghiệm thu giao diện.
3. [docs/ui/mockup-v0.1.svg](docs/ui/mockup-v0.1.svg) — bản vector tham chiếu sáu màn hình người dùng đã tạm duyệt.
4. [Windows launcher](docs/WINDOWS_LAUNCHER.md) — bấm chạy phải tự tải runtime vào `app`, không phụ thuộc Flutter/Visual Studio cài trên máy sử dụng.
5. [In tem LAN](docs/IN_TEM_LAN.md) — UID trên QR bất biến; xem trước, PDF và lệnh LAN dùng cùng bitmap; không tự gửi lại một lượt in có thể đã nhận.

## Quy tắc bắt buộc
- Ưu tiên tồn kho chính xác, không ghi đè snapshot, UID bất biến, ledger/outbox chống trùng.
- Windows và Android chung code Flutter, UI thích ứng kích thước màn hình, toàn bộ label tiếng Việt.
- Bám bố cục mockup và token UI; không dùng ảnh làm giao diện; không tự thay theme hoặc thiết kế lại dashboard. Các màn hình chưa có mẫu phải dùng component chung.
- Giai đoạn đầu dựng UI với dữ liệu giả và các trạng thái, chụp screenshot chạy thật để đối chiếu, không tuyên bố đã build nếu chưa build.
- Không hiển thị sync thành công khi còn pending/conflict. Không cho serialized UID có số lượng >1; QR hiển thị trong app phải encode UID thật.
- Đọc code/tài liệu hiện hữu trước khi thay đổi; cập nhật tài liệu và tiêu chí test khi có yêu cầu mới; không commit credential/dữ liệu thật/ảnh kho thật vào repo public.
- Mockup là bản tham chiếu tạm duyệt, không phải bằng chứng chức năng đã hoạt động. Nếu có mâu thuẫn, README về nghiệp vụ ưu tiên hơn hình ảnh.
- `CHAY_KHO_HOA.bat` dành cho người dùng, không được quay lại fallback `flutter run`. SDK chỉ dùng khi build; runtime C++ được đóng kèm. Thay đổi launcher phải giữ kiểm tra hash, staging/current nguyên tử, mở offline và dữ liệu kho hiện có.
- In tem không được tạo hoặc sửa giao dịch kho/UID. Cấu hình máy in chỉ thuộc thiết bị; không đưa IP vào sync/backup kho. Kiểm tra TCP không gửi lệnh in. Phải báo đúng trạng thái đã gửi/chưa rõ kết quả, không cam kết giấy đã in chỉ dựa vào socket.flush.

## Kiểm tra khi sửa code

Flutter 3.50.1 / Dart 3.14, Node 22. Giữ `pubspec.lock` trong git.

```sh
flutter pub get
flutter analyze
flutter test --reporter expanded
node --test backend/tests/*.test.cjs
```

Các test Dart trong `test/data/protocol_integration_test.dart` và `test/integration/backend_contract_test.dart` gọi Node để thực thi chính code Apps Script. Không xóa các test chống trùng, hai máy tranh cùng UID, lost ACK, SQLite reopen hoặc atomic assembly để né lỗi.

Ảnh từ widget thật: `flutter test test/smoke/screens_test.dart --dart-define=DUMP_UI=true`. Đọc [VALIDATION.md](docs/VALIDATION.md) để phân biệt những gì đã chạy với các bước kiểm thử Google/camera/máy in thực tế còn lại. Web là demo trong bộ nhớ; không bật kho thật trên web bằng cách bỏ guard.
