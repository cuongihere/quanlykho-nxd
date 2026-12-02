# Kho Hoa Gia Đình — NXD

Ứng dụng Flutter cho **Windows và Android** quản lý hoa giả, bình, phụ kiện và bình hoa thành phẩm. Mỗi cành/bình có UID riêng; các máy dùng SQLite local và đồng bộ chung qua Google Apps Script + Sheets. Google Drive giữ ảnh và bản sao lưu; không cần PC bật liên tục.

**Phiên bản mã nguồn: 0.2.0 — ngày 02/12/2026.** Có ứng dụng, backend Google và kiểm thử tự động; bản này bổ sung **in tem cuộn qua máy in LAN**. Backend cần được cài một lần bằng tài khoản Google của gia đình. Kết quả build và kiểm chứng thực tế nằm trong [VALIDATION.md](docs/VALIDATION.md); chưa coi kiểm thử giả lập là nghiệm thu trên thiết bị và tài khoản Google thật.

## Lấy bản chạy

### Windows: bấm chạy, tự tải đủ ứng dụng

1. Tải [KhoHoa-Launcher.zip](https://github.com/cuongihere/quanlykho-nxd/releases/latest/download/KhoHoa-Launcher.zip), giải nén toàn bộ vào một thư mục có quyền ghi, ví dụ `D:\KhoHoa`.
2. Mở **`CHAY_KHO_HOA.bat`**. Lần đầu, bộ khởi chạy tự tải bản Windows đã build cùng DLL cần thiết vào thư mục **`app`**, kiểm tra SHA-256, giải nén rồi mở app.
3. Các lần sau vẫn mở cùng file BAT; dùng bản có sẵn ngay cả khi mất mạng. Muốn cập nhật: đóng app rồi mở **`CAP_NHAT_KHO_HOA.bat`**.

**Không cần cài Flutter, Dart, Git, Node hoặc Visual Studio để dùng app.** Thư viện Visual C++ được đóng kèm cạnh EXE. Không gọi Flutter đã cài trên máy, nên không còn lỗi lệch Flutter 3.50.0/3.50.1 khi bấm chạy.

Nếu đã tải mã nguồn repo, cập nhật/giải nén bản mới đầy đủ rồi dùng `CHAY_KHO_HOA.bat` ngay trong repo. Bộ khởi chạy không đổi Flutter trong máy, không di chuyển hoặc xóa dữ liệu kho đang có.

Gói tải công khai tại [Releases](https://github.com/cuongihere/quanlykho-nxd/releases/latest); không cần tải artifact thủ công. [Chi tiết cài Windows](docs/WINDOWS_LAUNCHER.md).

### Các gói khác

| Nền tảng | Artifact | Cách mở |
|---|---|---|
| Windows x64 — tải sẵn đầy đủ | [KhoHoa-Windows-x64.zip](https://github.com/cuongihere/quanlykho-nxd/releases/latest/download/KhoHoa-Windows-x64.zip) | Giải nén toàn bộ ZIP rồi chạy `quanlykho_nxd.exe`. Giữ DLL và thư mục `data` cạnh EXE. |
| Android | [KhoHoa-Android-debug](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46791501262/artifacts/15561108595) | Giải nén ZIP, cài `app-debug.apk`. Đây là APK thử nghiệm nội bộ. |

Trạng thái build và kiểm chứng mới nhất được ghi trong [VALIDATION.md](docs/VALIDATION.md).

- [Hướng dẫn cài, sử dụng và tự build](docs/HUONG_DAN_CHAY.md)
- [Cài Google để PC và Android dùng chung kho](docs/GOOGLE_SETUP.md)
- [In tem cuộn và thiết lập máy in LAN](docs/IN_TEM_LAN.md)
- **Cài đặt → Mở dữ liệu mẫu** để thử app. Kho mẫu tách riêng, không ghi đè kho thật hoặc gửi dữ liệu lên Google.

Artifact Android lưu 30 ngày và có thể cần đăng nhập GitHub để tải. Các gói Windows trên Releases không phụ thuộc thời hạn artifact. APK thử nghiệm chưa có khóa ký phát hành riêng; xem hướng dẫn trước khi cập nhật hoặc gỡ cài đặt.

## Đã triển khai

| Phần | Chức năng |
|---|---|
| Danh mục | SKU, tên, nhóm, đơn vị, ảnh, giá bán, ngưỡng tồn thấp; theo UID hoặc số lượng |
| Từng đơn vị | UID bất biến, QR thật, lô, vị trí, giá vốn, trạng thái và lịch sử |
| Nhập kho | Nhập cùng SKU tạo nhiều UID riêng, giá vốn có thể chưa biết, in lại tem giữ nguyên UID |
| Xuất và nhận lại | Quét từng UID, chặn quét trùng/UID đã bán, vật tư theo số lượng, nhận lại theo phiếu bán gốc |
| Cắm hoa | Tự do hoặc theo công thức, quét/giữ/trả nguyên liệu, công cắm, ảnh, hoàn thành thành phẩm có UID riêng, tháo bình lấy lại UID cũ |
| Bình cũ chưa có công thức | Nhập trực tiếp thành phẩm, giữ giá vốn chưa biết; không tự trừ nguyên liệu lần nữa |
| Kiểm kê | Đối chiếu UID thiếu/thừa; điều chỉnh vật tư theo số lượng có lý do và lịch sử |
| Đồng bộ | SQLite + hàng đợi bền vững, khóa ghi server, kiểm tra revision, chống gửi trùng, tải sự kiện theo cursor, đối soát xung đột |
| In tem | Chọn từng UID, xem trước, khổ tem tùy chỉnh, in thử, tem cuộn/A4, trình điều khiển Windows/Android hoặc LAN TSPL/ZPL trực tiếp, cấu hình riêng từng máy |
| Ảnh và xuất dữ liệu | Chụp/chọn/nén ảnh, hàng đợi ảnh riêng, CSV cho Excel, JSON sao lưu/khôi phục local |
| Giao diện | Tiếng Việt, PC có sidebar, điện thoại có thanh điều hướng dưới; màu xanh/trắng theo mockup |

### Quy tắc tồn kho

**SKU là loại hàng; UID là một món vật lý.** Nhập 10 cành HHT tạo 10 UID. Tem encode UID đầy đủ; mã chữ có SKU và UUID, không dùng bộ đếm cục bộ dễ trùng giữa hai máy.

App hiển thị riêng **tồn xác nhận**, **biến động chờ** và **tồn dự kiến**. Khi có mạng, giao dịch tự đồng bộ sau thao tác, khi mở/quay lại app và khoảng 30 giây trong foreground. Phiếu lỗi nghiệp vụ được giữ để đối soát.

**In tem:** mở **Cài đặt → Máy in tem** để chọn cách kết nối và khổ giấy. Các nút **In tem / In lại tem** cho chọn UID, xem trước và in thử một tem. Máy hỗ trợ TSPL/ZPL có thể nhận trực tiếp từ Android/Windows qua IP, không cần PC làm trung gian. Với máy khác, dùng trình điều khiển hệ thống tương thích. App không tự gửi lại lệnh in bị gián đoạn, và in lại không đổi tồn kho. [Hướng dẫn chi tiết và phạm vi máy hỗ trợ](docs/IN_TEM_LAN.md).

Hai máy cùng xuất một UID: server chỉ nhận một giao dịch. Khi offline, chưa thể khẳng định máy khác chưa sử dụng món hàng đó; số tồn xác nhận là trạng thái ở lần tải gần nhất. Hỏng ảnh không chặn xác nhận giao dịch kho.

Giá vốn chưa biết được giữ là chưa biết, không tính như 0. Giá vốn thành phẩm hoàn thành được chốt, không thay đổi theo các lần nhập vật tư sau.

## Giao diện từ code

Ảnh dưới đây được render bằng Flutter với dữ liệu mẫu, không phải ảnh AI hoặc ảnh chụp thiết bị vật lý.

![Tổng quan PC](docs/ui/screenshots/desktop-1366-dashboard.png)

| Điện thoại — tổng quan | Điện thoại — chi tiết UID |
|---|---|
| ![Tổng quan điện thoại](docs/ui/screenshots/android-390-dashboard.png) | ![Chi tiết UID](docs/ui/screenshots/android-390-unit-detail.png) |

[Toàn bộ ảnh màn hình](docs/ui/screenshots/) · [Mockup tham chiếu](docs/ui/mockup-v0.1.svg) · [Đặc tả giao diện](docs/ui/UI_SPEC.md)

## Cấu trúc mã nguồn

```text
lib/
  domain/           SKU, UID, phiếu cắm, sự kiện, revision
  application/      Nghiệp vụ kho, pending/confirmed, worker đồng bộ
  data/             SQLite, secure storage, HTTP Google
  platform/         Ảnh, xuất CSV/JSON
  printing/         Tem QR/PDF, TSPL/ZPL, TCP LAN, cấu hình riêng thiết bị
  ui/               Shell responsive và các màn hình tiếng Việt
backend/            Apps Script + luật nghiệp vụ + test JavaScript
android/            Runner Android
windows/            Runner Windows
web/                Bản xem trước kho mẫu, không dùng cho kho thật
test/               Nghiệp vụ, sync, SQLite, API, UI và screenshot
.github/workflows/  Kiểm thử và build Windows/APK
```

[Kiến trúc đang dùng](docs/ARCHITECTURE.md) · [Giao thức backend](backend/API.md) · [Yêu cầu nghiệp vụ đã trao đổi](docs/REQUIREMENTS.md) · [Hướng dẫn cho agent](AGENTS.md)

## Chạy từ mã nguồn

Dùng **Flutter 3.50.1 / Dart 3.14**, Node 22 cho các kiểm thử hợp đồng JavaScript. Windows cần Visual Studio C++; Android cần Android SDK. Chi tiết trong [hướng dẫn](docs/HUONG_DAN_CHAY.md).

```sh
flutter pub get
flutter analyze
flutter test --reporter expanded
node --test backend/tests/*.test.cjs
```

`CHAY_KHO_HOA.bat` luôn mở bản Windows đã đóng gói. `BUILD_WINDOWS.bat`, `BUILD_ANDROID.bat` và `flutter run -d windows` dành cho người phát triển muốn biên dịch mã nguồn; các lệnh này cần đúng SDK và bộ công cụ build.

`flutter run -d chrome` chỉ mở kho mẫu trong bộ nhớ, không lưu kho thật. Để dựng lại ảnh giao diện:

```sh
flutter test test/smoke/screens_test.dart --dart-define=DUMP_UI=true --reporter expanded
```

## Phạm vi còn lại

- Cài backend trong tài khoản Google của chủ kho, ghép đúng ID/khóa từng máy và thử PC–Android thực tế.
- Kiểm tra camera, máy quét USB, in tem trên thiết bị/máy in sử dụng thực tế.
- Khóa ký Android ổn định cho các bản cập nhật lâu dài.
- Theo dõi lô hiện qua thông tin trên UID; chưa có chế độ LOT độc lập hoặc quản lý nhà cung cấp/công nợ chuyên sâu. Vật tư theo số lượng dùng giá vốn bình quân.
- Chưa có kế toán, báo cáo thuế, tích hợp sàn hoặc mẫu tem cho mọi máy in nhiệt.

Hạ tầng dùng dịch vụ Google trong hạn mức tài khoản; không yêu cầu máy chủ thuê riêng. Repo công khai chỉ chứa code, tài liệu và dữ liệu mẫu. Không commit token, database hoặc ảnh kho thật.
