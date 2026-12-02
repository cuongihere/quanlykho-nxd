# Kho Hoa Gia Đình — NXD

Ứng dụng Flutter cho **Windows và Android** quản lý hoa giả, bình, phụ kiện và bình hoa thành phẩm. Mỗi cành/bình có UID riêng; các máy dùng SQLite local và đồng bộ chung qua Google Apps Script + Sheets. Google Drive giữ ảnh và bản sao lưu; không cần PC bật liên tục.

**Phiên bản đầu: 0.1.0 — ngày 02/12/2026.** Đã có mã ứng dụng, backend Google, kiểm thử tự động và **build Windows/Android thành công**. Backend cần được cài một lần bằng tài khoản Google của gia đình. Trạng thái kiểm chứng thực tế nằm trong [VALIDATION.md](docs/VALIDATION.md); chưa coi kiểm thử giả lập là nghiệm thu trên thiết bị và tài khoản Google thật.

## Lấy bản chạy

Mở [GitHub Actions](https://github.com/cuongihere/quanlykho-nxd/actions/workflows/build.yml), chọn lần build thành công rồi tải artifact:

| Nền tảng | Artifact | Cách mở |
|---|---|---|
| Windows x64 | [KhoHoa-Windows](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46791501262/artifacts/15561713722) | Giải nén toàn bộ ZIP rồi chạy `quanlykho_nxd.exe`. Giữ DLL và thư mục `data` cạnh EXE. |
| Android | [KhoHoa-Android-debug](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46791501262/artifacts/15561108595) | Giải nén ZIP, cài `app-debug.apk`. Đây là APK thử nghiệm nội bộ. |

Hai liên kết trên thuộc [lần build 0.1.0 đã thành công](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46791501262).

- [Hướng dẫn cài, sử dụng và tự build](docs/HUONG_DAN_CHAY.md)
- [Cài Google để PC và Android dùng chung kho](docs/GOOGLE_SETUP.md)
- **Cài đặt → Mở dữ liệu mẫu** để thử app. Kho mẫu tách riêng, không ghi đè kho thật hoặc gửi dữ liệu lên Google.

Artifacts xuất hiện khi build thành công và lưu 30 ngày. Có thể cần đăng nhập GitHub để tải. APK thử nghiệm chưa có khóa ký phát hành riêng; xem hướng dẫn trước khi cập nhật hoặc gỡ cài đặt.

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
| Ảnh và xuất dữ liệu | Chụp/chọn/nén ảnh, hàng đợi ảnh riêng, PDF tem QR A4, CSV cho Excel, JSON sao lưu/khôi phục local |
| Giao diện | Tiếng Việt, PC có sidebar, điện thoại có thanh điều hướng dưới; màu xanh/trắng theo mockup |

### Quy tắc tồn kho

**SKU là loại hàng; UID là một món vật lý.** Nhập 10 cành HHT tạo 10 UID. Tem encode UID đầy đủ; mã chữ có SKU và UUID, không dùng bộ đếm cục bộ dễ trùng giữa hai máy.

App hiển thị riêng **tồn xác nhận**, **biến động chờ** và **tồn dự kiến**. Khi có mạng, giao dịch tự đồng bộ sau thao tác, khi mở/quay lại app và khoảng 30 giây trong foreground. Phiếu lỗi nghiệp vụ được giữ để đối soát.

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
  platform/         Ảnh, in PDF QR, xuất CSV/JSON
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

Trên Windows: `CHAY_KHO_HOA.bat` mở app; `BUILD_WINDOWS.bat` và `BUILD_ANDROID.bat` kiểm thử rồi tạo bản chạy. Có thể chạy `flutter run -d windows` hoặc `flutter run -d <ID_ANDROID>`.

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
