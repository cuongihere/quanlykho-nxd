# In tem QR bằng máy in LAN

Từ bản **0.2.0**, app có tem cuộn theo kích thước milimét, xem trước, chọn từng UID, in thử và in hàng loạt. Tem dùng tên sản phẩm, SKU, mã của từng món và QR chứa nguyên UID. In lại giữ nguyên UID và không tạo giao dịch kho.

![Giao diện in tem Windows, render bằng Flutter với UID mẫu](ui/screenshots/desktop-1366-label-print.png)

[Giao diện điện thoại](ui/screenshots/android-390-label-print.png) · [Mẫu tem 50 × 30 mm](printing/samples/tem-50x30-203dpi.png) · [PDF tem cuộn mẫu](printing/samples/tem-cuon-50x30.pdf). Các mẫu minh họa dùng UID thử nghiệm, không phải hàng trong kho thật.

## 1. Chọn cách kết nối

| Cách in | Windows | Android | Chuẩn bị |
|---|---|---|---|
| Máy in hệ thống / PDF | Chọn máy in LAN đã thêm vào Windows qua trình điều khiển của hãng | Dùng dịch vụ in Android tương thích với máy | Cài đúng trình điều khiển/dịch vụ; chọn đúng khổ tem |
| LAN trực tiếp · TSPL | Có | Có, không cần PC bật | Máy hỗ trợ TSPL/TSPL2 và TCP raw; biết IP/cổng |
| LAN trực tiếp · ZPL | Có | Có, không cần PC bật | Máy hỗ trợ ZPL và TCP raw; biết IP/cổng |

Việc máy in có cổng mạng không tự xác định ngôn ngữ lệnh mà máy hỗ trợ. Kiểm tra **hãng/model, khổ tem, DPI, chế độ TSPL/ZPL và địa chỉ IP** trên nhãn máy, trang cấu hình hoặc tài liệu hãng. Khi chưa biết giao thức, dùng trình điều khiển Windows. App chưa gửi ESC/POS, CPCL, EPL hoặc giao thức riêng của hãng.

PC/Android phải truy cập được cùng mạng với máy in. Điện thoại dùng Wi-Fi nội bộ; Wi-Fi khách có thể chặn truy cập máy in. Cổng thường dùng là **9100**, nhưng phải lấy cổng đang được cấu hình trên máy. Nên giữ IP ổn định bằng DHCP reservation trên router. App chỉ kết nối địa chỉ đã nhập, không quét toàn mạng.

## 2. Thiết lập một lần trên từng thiết bị

1. Mở **Cài đặt → Máy in tem → Cài đặt máy in tem**; hoặc bấm một nút **In tem** trong app.
2. Chọn cách in. Nếu in trực tiếp, nhập **IP/tên máy in** và **cổng TCP**.
3. Chọn khổ tem **40 × 30**, **50 × 30**, **60 × 40 mm**, hoặc nhập kích thước khác: rộng 30–100 mm, cao 20–100 mm.
4. Đặt đúng **203/300 DPI** theo máy. Nhập khe giữa hai tem; khe không tính vào chiều cao mặt tem.
5. Bấm **Lưu cấu hình**. Mỗi thiết bị giữ cấu hình riêng.
6. Với LAN trực tiếp, **Kiểm tra kết nối** chỉ mở/đóng TCP, không in giấy. Kết nối thành công chưa xác minh máy hiểu TSPL/ZPL.

Hỗ trợ cuộn **một tem trên mỗi hàng**, giấy có khe hoặc giấy liên tục (khe 0). Chưa có bố trí hai/ba tem ngang hoặc cảm biến vạch đen. Với TSPL, app gửi kích thước và khe theo mm. Với ZPL, máy dùng cảm biến và cấu hình căn chỉnh giấy; khe lớn hơn 0 chọn chế độ giấy có khe, không đặt lại độ dài khe bằng con số này. Căn chỉnh cảm biến bằng chức năng của máy/hãng sau khi thay cuộn giấy.

## 3. In một lượt

1. Sau nhập kho bấm **In tem**; hoặc vào sản phẩm chọn **In tem trong kho**, trang từng đơn vị chọn **In tem danh sách**, hoặc chi tiết UID chọn **In lại tem**.
2. Tick đúng các món cần in. Có thể tìm theo tên, SKU, mã tem hoặc UID. Tìm kiếm không xóa các lựa chọn trước đó; tổng số tem luôn hiển thị ở cuối màn hình.
3. Xem trước tem của UID đầu tiên được chọn. QR và chữ dùng cùng ảnh đơn sắc với dữ liệu gửi in; kích thước xem trên màn hình được phóng to, không phải kích thước vật lý.
4. Bấm **In thử 1 tem**, lấy tem quét lại bằng app và kiểm tra đúng món. Nút này luôn gửi đúng một bản của UID đầu tiên được chọn.
5. Bấm **In N tem**. Một lượt tối đa 500 tem; từ 1–20 bản cho mỗi UID. Các bản sao của một UID đều chỉ cùng một món vật lý, không dán chúng lên các cành/bình khác nhau.

Khi in qua Windows/Android, chọn khổ giấy đúng với mặt tem, tỉ lệ **100%**, tắt co giãn vừa trang nếu trình điều khiển có tùy chọn này. PDF tem cuộn có một trang cho mỗi tem. Tùy chọn giấy A4 xếp nhiều tem theo kích thước đã nhập, lề 10 mm và khoảng cách 2 mm; không mặc định trùng với mọi tờ decal A4 đã bế sẵn.

## 4. Khi máy không in hoặc mất mạng

- **Chưa kết nối được:** kiểm tra nguồn, IP/cổng, mạng Wi-Fi và chế độ TCP của máy; chưa có dữ liệu tem được gửi.
- **Đã gửi:** dữ liệu đã được chuyển tới hệ thống in hoặc socket. App không có phản hồi cảm biến giấy nên không báo chắc chắn tem đã ra đủ.
- **Gián đoạn khi gửi:** có thể máy đã nhận hoặc in một phần. Đếm/kiểm tra tem thực tế, chọn lại các UID còn thiếu rồi chủ động in lại. App không tự retry để tránh in lặp.
- **Tem đen trắng đảo ngược / máy ra ký tự lạ:** kiểm tra giao thức và tài liệu đúng model. TSPL và ZPL có quy ước bit ảnh khác nhau; app đã tách riêng hai bộ mã hóa.
- **Tem lệch, chạy giấy trống hoặc co nhỏ:** kiểm tra khổ mặt tem, DPI, khe, cảm biến và tỉ lệ của trình điều khiển; thử một tem trước.
- **Mã chữ dài không vừa:** tăng khổ tem. App không cắt ngắn UID trong QR hoặc âm thầm bỏ ký tự của mã tem.

## 5. Chi tiết triển khai và kiểm chứng

- Module `lib/printing/` tách khỏi controller tồn kho. Không đổi SKU/UID, không ghi ledger/outbox, không đưa IP máy in lên Google.
- Cấu hình tại `getApplicationSupportDirectory()/nxd_printer_settings.json`, ghi tệp tạm, flush rồi thay thế; giữ bản trước để phục hồi ghi bị gián đoạn. Không nằm trong dữ liệu sao lưu kho JSON. Trên web, cấu hình chỉ nằm trong bộ nhớ và không gửi TCP.
- Toàn bộ lượt in được kiểm tra/tạo xong trước khi mở socket; giới hạn payload 32 MiB. Chỉ một lệnh in/kiểm tra kết nối chạy trong app tại một thời điểm. Không có hàng đợi in offline tự phát lại khi mở ứng dụng.
- Font tiếng Việt được đóng gói. QR dùng nguyên UID, vùng trắng bốn module, mỗi module có số pixel nguyên ở DPI được chọn. PDF dùng cùng bitmap với bản xem trước và lệnh in LAN.
- Flutter 3.50.1 hiện đặt Android target SDK 36; quyền `INTERNET` đã có trong manifest. Khi nâng target lên SDK 37 trở lên, phải triển khai yêu cầu quyền LAN theo hướng dẫn Android trước khi phát hành; không tự thêm quyền mới cho target 36.
- Test kiểm tra bitmap, lệnh TSPL/ZPL, kích thước/số trang PDF, TCP loopback, lỗi kết nối và ghi cấu hình; UI kiểm tra desktop/điện thoại. Mẫu PNG/PDF và ảnh UI được tạo từ code thật trong artifact CI **KhoHoa-Label-Preview**. Kết quả thực thi xem [VALIDATION.md](VALIDATION.md).
- **Chưa kiểm chứng trên máy in vật lý của gia đình**: cần đúng model/khổ tem và một lần in thử/quét lại. CI không thay thế kiểm tra giấy, driver, cảm biến và firmware của máy thật.

### Tài liệu gốc dùng khi triển khai

- [TSC TSPL/TSPL2 Programming Manual 3.0 — SIZE, GAP, BITMAP, PRINT](https://fs.tscprinters.com/system/files/31-0000001-00_tspl_tspl2_programming_3_0.pdf).
- [Zebra ZPL — Graphic Field](https://docs.zebra.com/us/en/printers/software/zpl-pg/c-zpl-zpl-commands/r-zpl-gf.html) và [TCP ip.port](https://docs.zebra.com/us/en/printers/software/zpl-pg/r-sgd-wireless-sgd-wireless-commands/r-sgd-wireless-ip-port.html).
- [Flutter printing — layoutPdf](https://pub.dev/documentation/printing/5.15.1/printing/Printing/layoutPdf.html).
- [Dart Socket.flush/close](https://api.dart.dev/dart-io/Socket-class.html).
- [Android — Local network permission](https://developer.android.com/privacy-and-security/local-network-permission).
