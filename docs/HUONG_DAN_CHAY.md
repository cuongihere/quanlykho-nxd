# Cài và sử dụng Kho Hoa Gia Đình

Ứng dụng dùng chung mã Flutter cho **Windows và Android**. Windows/Android lưu dữ liệu vào SQLite trên từng máy. Đồng bộ chung qua tài khoản Google của gia đình sau khi cài backend một lần. Máy tính không cần bật để điện thoại hoạt động.

## 1. Lấy bản chạy

**Windows:** tải [KhoHoa-Launcher.zip](https://github.com/cuongihere/quanlykho-nxd/releases/latest/download/KhoHoa-Launcher.zip), giải nén toàn bộ vào thư mục có quyền ghi rồi bấm **`CHAY_KHO_HOA.bat`**. Lần đầu tự tải EXE, DLL và dữ liệu chạy vào thư mục `app`; những lần sau mở bản đã có, không cần mạng để khởi động. Không cần Flutter hoặc Visual Studio trên máy sử dụng. Khi cần cập nhật, đóng app rồi bấm `CAP_NHAT_KHO_HOA.bat`.

Nếu đã tải mã nguồn, cập nhật đủ các file trong repo rồi chạy BAT trên. Chi tiết cấu trúc thư mục và xử lý sự cố: [WINDOWS_LAUNCHER.md](WINDOWS_LAUNCHER.md).

**Android:** mở [GitHub Actions của repo](https://github.com/cuongihere/quanlykho-nxd/actions/workflows/build.yml), chọn lần build thành công gần nhất và tải APK trong **Artifacts**. Các commit chỉ sửa tài liệu không tạo bản cài mới.

| File | Cách dùng |
|---|---|
| [KhoHoa-Windows-x64 — tải sẵn đầy đủ](https://github.com/cuongihere/quanlykho-nxd/releases/latest/download/KhoHoa-Windows-x64.zip) | Tải ZIP, giải nén **toàn bộ** ra một thư mục, chạy `quanlykho_nxd.exe`. Giữ các DLL và thư mục `data` cạnh EXE. |
| [KhoHoa-Android-debug — bản 0.2.0](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46829738227/artifacts/15580460431) | Tải ZIP, giải nén lấy `app-debug.apk`, chép sang điện thoại rồi cài. Đây là bản thử nghiệm nội bộ. |

Windows Releases chỉ được xuất bản sau khi build, đóng gói và kiểm tra mở EXE thành công; các gói được tải công khai. Android Artifacts có thể cần đăng nhập GitHub, lưu 30 ngày; nút **Run workflow** cho phép tạo lại từ mã nguồn.

APK từ CI dùng khóa debug của máy build, chưa phải bản phát hành với khóa ký riêng của gia đình. Giữ khóa ký ổn định trước khi dùng các bản cập nhật lâu dài. Nếu Android báo chữ ký không khớp khi cài bản khác, **xuất sao lưu và hoàn tất đồng bộ trước** khi cân nhắc gỡ bản cũ. Gỡ app có thể xóa dữ liệu chưa đồng bộ.

Gói Windows mới đã kèm DLL Visual C++ phù hợp ngay cạnh EXE; không tải DLL rời từ website khác hoặc chỉ chép riêng EXE.

## 2. Mở lần đầu

Kho thật bắt đầu trống. **Cài đặt → Mở dữ liệu mẫu** cho phép thử hoa hồng, bình sứ, cành lá và mẫu cắm; banner màu vàng luôn chỉ rõ đang dùng dữ liệu minh họa. Các thao tác trong kho mẫu không gửi lên Google và không ghi đè kho thật. Chọn **Về kho thật** để quay lại.

Thử theo thứ tự:

1. **Sản phẩm**: thêm SKU, chọn theo từng UID hoặc theo số lượng; đặt đơn vị, giá bán và ngưỡng tồn thấp.
2. **Nhập kho**: chọn sản phẩm, số lượng, giá vốn nếu biết, lô và vị trí. Hàng theo UID được tạo một mã riêng cho mỗi đơn vị. Có thể in lại tem mà không tạo đơn vị mới.
3. **Quét mã**: Android dùng camera; Windows dùng máy quét USB dạng bàn phím hoặc nhập mã thủ công. QR encode ID bất biến; chữ trên tem giúp đối chiếu bằng mắt.
4. **Cắm hoa**: tạo phiếu tự do hoặc từ mẫu; quét đúng các UID lấy ra; trả lại UID thừa; nhập vật tư theo số lượng, công cắm, giá bán. Hoàn thành sẽ tạo UID thành phẩm và chuyển nguyên liệu sang thuộc thành phẩm.
5. **Xuất kho / Bán hàng**: quét UID vào phiếu, kiểm tra giá và tổng tiền rồi xác nhận. Quét trùng không tăng số lượng. Có thể ghi nhận nhận lại hàng theo phiếu bán gốc.
6. **Kiểm kê**: đối chiếu quét thực tế với danh sách, xem thiếu/thừa trước khi xác nhận điều chỉnh. Với vật tư theo số lượng, nhập số kiểm đếm và lý do.

Bình đã cắm từ trước: tạo SKU nhóm **Thành phẩm**, nhập trực tiếp từng bình vào kho. Có thể bỏ trống giá vốn nếu chưa biết; không tự trừ hoa/bình nguyên liệu lần nữa.

## 3. Nối PC với Android

Làm theo [GOOGLE_SETUP.md](GOOGLE_SETUP.md). Trong app, mỗi máy có một **ID thiết bị** riêng ở Cài đặt. Sao chép đúng ID này sang Apps Script để cấp khóa; sau đó nhập URL backend và khóa trên thiết bị tương ứng. Các máy dùng cùng một URL, mỗi máy dùng khóa riêng.

App đồng bộ ngay sau nghiệp vụ, khi quay lại foreground và khoảng 30 giây khi đang mở. Khi không có mạng, phiếu được giữ trên máy. **Tồn xác nhận** là số tại lần tải máy chủ gần nhất; **biến động chờ** và **tồn dự kiến** được hiển thị riêng. Máy khác chưa biết phiếu offline cho tới khi đồng bộ.

Nếu hai máy cùng xử lý một UID offline, server chỉ nhận một phiếu. Phiếu còn lại nằm ở **Đồng bộ → Cần đối soát** để kiểm tra thực tế; app không âm thầm bỏ phiếu hay xuất lần hai. Đồng bộ tức thì không thể bảo đảm khi mất mạng hoặc hệ điều hành đóng app.

Ảnh có hàng đợi riêng. Lỗi ảnh không chặn việc xác nhận các phiếu kho; thiết bị khác tạm hiện ảnh thay thế và thử tải lại.

## 4. In tem và xuất dữ liệu

- In tem từ danh sách UID/chi tiết SKU hoặc phiếu nhập: chọn đúng UID, xem trước, chọn khổ tem/DPI và in thử một tem trước khi in hàng loạt. Mỗi QR giữ nguyên UID của món hàng.
- **Cài đặt → Máy in tem**: lưu cách in trên từng thiết bị. Dùng máy in LAN đã thêm vào Windows qua driver; hoặc nhập IP/cổng để gửi trực tiếp TSPL/ZPL từ Windows/Android nếu máy hỗ trợ.
- Có tem cuộn một trang/tem và giấy A4 nhiều tem/trang; khổ phổ biến 40 × 30, 50 × 30, 60 × 40 mm hoặc tùy chỉnh. App không tự gửi lại lượt in bị gián đoạn. [Cách thiết lập máy in LAN, khổ giấy và xử lý lỗi](IN_TEM_LAN.md).
- **Cài đặt → Xuất dữ liệu**: CSV theo SKU, CSV từng UID hoặc JSON sao lưu đầy đủ thiết bị. CSV có BOM UTF-8 để Excel đọc tiếng Việt.
- JSON bao gồm dữ liệu local, ảnh và phiếu chờ; không chứa khóa thiết bị. Lưu ở vị trí riêng của gia đình.
- Khôi phục JSON chỉ vào kho local trống. Đây là phục hồi thiết bị thay thế: ngừng dùng thiết bị cũ, nhập lại khóa sau khi phục hồi. Với máy thứ hai còn hoạt động, nên cấp ID riêng và tải từ cùng backend thay vì nhân bản danh tính máy cũ.
- Sao lưu máy chủ theo ngày được thiết lập riêng trong Apps Script; xem phần sao lưu trong hướng dẫn Google.

## 5. Tự chạy từ mã nguồn

Công cụ được dùng cho phiên bản này: **Flutter 3.50.1 / Dart 3.14**, Node 22 trở lên để kiểm thử backend. `pubspec.lock` khóa các phiên bản thư viện đã kiểm tra.

### Windows

Cài [Flutter](https://docs.flutter.dev/install) và [Visual Studio với Desktop development with C++](https://docs.flutter.dev/platform-integration/windows/setup). Mở terminal tại thư mục repo:

```powershell
flutter doctor -v
flutter pub get
flutter run -d windows
```

`CHAY_KHO_HOA.bat` dùng bản đã build từ Releases, không tự biên dịch nguồn. Để tự build, chạy `BUILD_WINDOWS.bat`; kết quả ở `build/windows/x64/runner/Release/`. Quy trình CI còn đóng kèm Visual C++ runtime, kiểm tra mở app và tạo ZIP hoàn chỉnh bằng `scripts/windows/Package-Windows.ps1`.

### Android

Cài Android Studio/Android SDK theo [hướng dẫn Flutter](https://docs.flutter.dev/platform-integration/android/setup), chấp nhận SDK licenses, cắm điện thoại bật USB debugging:

```powershell
flutter doctor --android-licenses
flutter devices
flutter pub get
flutter run -d ID_THIET_BI
```

Chạy `BUILD_ANDROID.bat` để tạo APK thử nghiệm tại `build/app/outputs/flutter-apk/app-debug.apk`. Máy build từ đầu sẽ tải thêm Android SDK/Gradle và cần mạng.

### Bản xem trước trên trình duyệt

```sh
flutter run -d chrome
```

Web chỉ mở **kho mẫu tạm thời**, không dùng làm kho thật và không đồng bộ Google. Nền tảng sử dụng thật là Windows/Android có SQLite và nơi giữ khóa thiết bị của hệ điều hành.

## 6. Kiểm thử cho người phát triển

```sh
flutter pub get
flutter analyze
flutter test --reporter expanded
node --test backend/tests/*.test.cjs
```

Có Node trên PATH để chạy các kiểm thử hợp đồng dùng cả Dart và JavaScript. Chụp lại giao diện từ Flutter renderer:

```sh
flutter test test/smoke/screens_test.dart --dart-define=DUMP_UI=true --reporter expanded
```

Ảnh xuất ra `docs/ui/screenshots/`. Đây là ảnh render widget thật với dữ liệu mẫu, không phải ảnh tạo bởi AI hoặc ảnh chụp trên điện thoại vật lý. Các test không thay thế việc thử camera, máy in và đồng bộ deployment Google bằng hai thiết bị thật.

## 7. Phạm vi bản đầu

Đã triển khai luồng kho cốt lõi, CRUD SKU/UID, ảnh, nhập hàng, xuất/bán và nhận lại theo phiếu, cắm tự do/mẫu, giữ/trả nguyên liệu, tháo bình, kiểm kê, lịch sử, CSV/backup, QR và backend Google. Giá vốn chưa biết được giữ là chưa biết.

Theo dõi lô hiện là thông tin lô trên từng UID; vật tư theo số lượng dùng tồn và giá vốn bình quân. Chưa có sổ kế toán, quản lý công nợ/nhà cung cấp chuyên sâu, báo cáo thuế, kết nối sàn bán hàng hoặc thiết kế tem riêng cho mọi loại máy in. Trạng thái kiểm thử/build thực tế được ghi ở [VALIDATION.md](VALIDATION.md).
