# Kiểm chứng các phiên bản

Ngày 02/12/2026. Tài liệu ghi những gì đã thực thi, tách biệt với bước cài đặt thực tế còn lại.

## Phiên bản 0.2.0 — in tem cuộn và LAN

Mã ứng dụng tại commit [`1947edf`](https://github.com/cuongihere/quanlykho-nxd/commit/1947edf7659ff1f04c67944270d7dc3115a56c48). Workflow phát hành: [46829738227](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46829738227).

| Kiểm tra | Kết quả đã thực thi |
|---|---|
| Flutter analyzer | Không có lỗi/cảnh báo |
| Flutter tests | **90/90 pass** trong CI, gồm kiểm thử kho/SQLite/sync cũ và in tem mới |
| Backend Node | **18/18 pass**; code tồn kho/backend không thay đổi |
| Renderer tem | QR nguyên UID, vùng trắng bốn module, pixel nguyên, chữ tiếng Việt, mã đầy đủ; khổ nhỏ/lớn ở 203/300 DPI |
| PDF | Kiểm số trang/kích thước; đã render và xem từng trang: tem cuộn 50×30 mm có hai trang cho hai bản, A4 100×100 mm có hai trang cho ba tem |
| TCP | Server loopback nhận đủ **1 MiB** dữ liệu nhị phân đúng thứ tự, đúng một kết nối và EOF; probe không gửi byte, lỗi/timeout không tự retry |
| Cấu hình máy in | Ghi/mở lại trên đường dẫn có dấu, file hỏng, thay thế lỗi, bản trước, ghi đồng thời; không chạm DB kho |
| Luồng in | Chọn đúng UID, số bản, chặn UID trùng, toàn bộ lượt phải render xong trước khi gửi, khóa thao tác đồng thời, xử lý hủy hộp thoại/lỗi gửi |
| UI | Không overflow ở 360×800 và 1366×768; ảnh thật desktop 1366×768 và Android 390×844, chờ giải mã PNG trước khi chụp |
| Windows release | Build 0.2.0+2 thành công; 20 bootstrap tests PowerShell 5.1 pass, EXE từ ZIP mở được và nạp runtime C++ trong thư mục app |
| Android debug APK | Build thành công; [artifact 0.2.0](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46829738227/artifacts/15580460431), ZIP 109.987.060 byte |
| Phát hành công khai | [windows-build-6](https://github.com/cuongihere/quanlykho-nxd/releases/tag/windows-build-6); đủ launcher, runtime và manifest SHA-256 |
| Cài/mở từ bản công khai | Windows runner riêng không setup Flutter, BAT thật, PowerShell 5.1, đường dẫn có dấu/khoảng trắng, PATH sạch; EXE đúng commit phản hồi |

[Mẫu PNG/PDF](printing/samples/) · [Ảnh PC](ui/screenshots/desktop-1366-label-print.png) · [Ảnh Android](ui/screenshots/android-390-label-print.png). Các ảnh được render từ widget/renderer của Flutter bằng UID mẫu; không phải mockup AI hay ảnh chụp máy in vật lý.

Workflow main [46829738227](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46829738227) đã **thành công cả năm job**. Runtime Windows [KhoHoa-Windows-x64.zip](https://github.com/cuongihere/quanlykho-nxd/releases/download/windows-build-6/KhoHoa-Windows-x64.zip) có **18.768.250 byte**, SHA-256 `5a5db2fa7fe34eb34d9a4384687dc5587fe6ce150ea1941a3fef5127e2c7272d`. [KhoHoa-Launcher.zip](https://github.com/cuongihere/quanlykho-nxd/releases/download/windows-build-6/KhoHoa-Launcher.zip) có 6.317 byte. Bằng chứng log: `PASS: public BAT first-install, Windows PowerShell 5.1, Unicode/space path, clean PATH, commit 1947edf7659ff1f04c67944270d7dc3115a56c48`.

Bản kiểm tra trước phát hành [46828966230](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46828966230) cũng đã build thành công Windows/Android. Bộ kiểm thử mới được chạy bằng CI; phiên này không tuyên bố chạy Flutter local vì bước bootstrap local bị kiểm soát tự động chặn khi thử truy cập endpoint metadata của môi trường. Đã chuyển sang runner GitHub, không vượt qua chặn local.

**Giới hạn xác minh:** chưa có model/khổ tem của máy in gia đình và chưa in ra giấy thật. TSPL/ZPL được kiểm theo tài liệu hãng và byte fixtures; TCP loopback không xác minh firmware, cảm biến giấy, driver hoặc số tem thực tế đã ra. Cần in thử một tem và quét lại trên thiết bị theo [IN_TEM_LAN.md](IN_TEM_LAN.md).

Các phần bên dưới giữ bằng chứng của phiên bản 0.1.0 và bộ tải Windows ban đầu.

## Cập nhật bộ khởi chạy Windows

Đã thay đường chạy phụ thuộc Flutter bằng bộ tải runtime công khai vào `app`. [Hướng dẫn Windows](WINDOWS_LAUNCHER.md) mô tả cách dùng và vị trí dữ liệu.

- `scripts/windows/tests/Bootstrap.Tests.ps1`: **20/20 pass** trên PowerShell 7.7/Linux, không Pester. Kiểm tra cài lần đầu, đường dẫn Unicode/khoảng trắng, mở offline, mất DLL, thiếu AOT, SHA sai, ZIP traversal, tải gián đoạn, giữ bản cũ khi cập nhật lỗi, rebuild cùng commit, khóa cài đặt và response JSON dạng string/byte[]/UTF-8 BOM.
- **20/20 test cũng pass trên Windows PowerShell 5.1** trong CI, gồm regression cho JSON attachment của GitHub.
- Packaging kèm runtime C++ từ Visual Studio Redist, xác minh PE x64 và thử EXE từ ZIP với PATH chỉ Windows. Luồng tải release công khai được kiểm tra riêng sau phát hành.
- Không di chuyển hoặc thay đổi SQLite/token của thiết bị. Bộ tải chỉ quản lý các file chương trình trong `app`.

Workflow [46808482422](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46808482422), commit [`ada3566`](https://github.com/cuongihere/quanlykho-nxd/commit/ada3566057d5763513ffc0b1c60b0aa940e1de6d), đã **thành công cả năm job**:

| Kiểm tra cập nhật Windows | Kết quả thực tế |
|---|---|
| Kiểm thử ứng dụng/backend | Analyzer sạch, 41 Flutter tests và 18 Node tests pass |
| PowerShell 5.1 | 20 bootstrap tests pass |
| Đóng gói native | Build release, kiểm PE x64, mở EXE từ ZIP; MSVCP140/VCRUNTIME140/VCRUNTIME140_1 nạp từ thư mục app |
| Phát hành | [windows-build-3](https://github.com/cuongihere/quanlykho-nxd/releases/tag/windows-build-3), có launcher ZIP, runtime ZIP và manifest SHA-256 |
| Cài lần đầu từ bản công khai | Windows runner riêng, không setup Flutter; tải public không token, chạy BAT thật trong đường dẫn có dấu/khoảng trắng, PATH chỉ Windows; xác nhận đúng commit và cửa sổ EXE phản hồi |

Gói đã kiểm tra: [KhoHoa-Launcher.zip](https://github.com/cuongihere/quanlykho-nxd/releases/download/windows-build-3/KhoHoa-Launcher.zip) **6.317 byte**, tự tải [runtime Windows](https://github.com/cuongihere/quanlykho-nxd/releases/download/windows-build-3/KhoHoa-Windows-x64.zip) **18.982.251 byte**. SHA-256 runtime: `59a2a36f415c0226d3a79b3f6fe9c9fecfe6455c9c871d4c917e15197a64d239`.

Bằng chứng cài công khai từ log: `PASS: public BAT first-install, Windows PowerShell 5.1, Unicode/space path, clean PATH`. Luồng này đã bắt và giúp sửa lỗi Windows PowerShell đọc JSON attachment thành `byte[]`; hiện decode UTF-8 trước khi parse, có regression test cho string/bytes/BOM.

Các bằng chứng 0.1.0 bên dưới thuộc bản build ban đầu; các bước Google/camera/máy in vật lý vẫn cần nghiệm thu riêng.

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

Workflow [lần chạy 46791501262](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46791501262) đã **thành công cả ba job** ngày 02/12/2026, dùng mã nguồn commit [`22273bc`](https://github.com/cuongihere/quanlykho-nxd/commit/22273bc7e73753bb8441c9a02be06a4f0cc74350):

| Job | Kết quả | Artifact |
|---|---|---|
| Kiểm thử kho và đồng bộ | Analyzer, 41 Flutter tests, 18 Node tests thành công | — |
| Windows portable | `flutter build windows --release` thành công | [KhoHoa-Windows](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46791501262/artifacts/15561713722), ZIP 18.131.113 byte |
| Android APK thử nghiệm | `flutter build apk --debug` thành công | [KhoHoa-Android-debug](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46791501262/artifacts/15561108595), ZIP 109.918.985 byte |

Đã đối chiếu log build, xác nhận file `quanlykho_nxd.exe` và `app-debug.apk`, artifact có dung lượng và chưa hết hạn. Các ZIP này lưu đến 01/01/2027 theo chính sách 30 ngày; có thể chạy workflow để tạo lại.

SHA-256 của ZIP do GitHub Actions trả về:

```text
Windows: 55e8f9159698b06d4aecae4ace049b6a8bc14d7cbc83f9b884502654a2c25508
Android: d3bed3c925a579f0329986153bdd7d518f7c7da0c27a35fa3c0831c39711cdd1
```

Build thành công không đồng nghĩa đã cài/chạy trên thiết bị vật lý. Các bước dưới đây vẫn cần nghiệm thu bằng máy và tài khoản của chủ kho.

## Các bước nghiệm thu thực tế còn lại

1. Cài Apps Script bằng tài khoản Google chủ kho theo [GOOGLE_SETUP.md](GOOGLE_SETUP.md), cấp khóa riêng cho UUID từng máy.
2. Windows nhập 10 cành; Android tải đủ 10 UID. Tắt Windows, Android bán một cành; mở lại Windows để kiểm tra còn 9.
3. Hai máy cùng chọn một UID: chỉ một phiếu được xác nhận, phiếu kia hiện đối soát. Kiểm tra xử lý vật lý trước khi loại phiếu lỗi khỏi tồn dự kiến.
4. Ngắt mạng rồi nhập/cắm/bán; đóng/mở app để kiểm tra phiếu chờ; có mạng lại đồng bộ, không tạo đôi UID hoặc trừ hai lần.
5. Thử camera Android, scanner USB Windows, chụp/chọn ảnh và in QR bằng máy in thực tế.
6. Thử xuất JSON và khôi phục trên thiết bị thử nghiệm trống; khôi phục server backup trên dữ liệu thử trước khi dùng cho kho thật.
7. Chuẩn bị khóa ký Android ổn định trước chuỗi cập nhật lâu dài. APK CI hiện là bản thử nghiệm ký debug.

Không đánh dấu các bước trên hoàn thành chỉ vì kiểm thử tự động hoặc build đã thành công.
