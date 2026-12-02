# UI specification — Kho Hoa Gia Đình v0.1
Ngày 02/12/2026. Người dùng tạm duyệt bố cục mockup sáu màn hình. Tài liệu này là baseline để implement Flutter, không phải ảnh chụp app đã chạy.

![Mockup sáu màn hình](mockup-v0.1.svg)

## Phạm vi và nguồn thiết kế
- SVG là bản dựng lại bằng vector từ ảnh concept đã duyệt, không phải PNG AI nguyên gốc. Các thumbnail là minh họa; QR trong SVG chỉ là họa tiết, không dùng để quét. Bản gốc nếu được thêm sau thì lưu tại docs/ui/mockup-original.png.
- Thiết kế ưu tiên nội dung kho, tiếng Việt, ít trang trí; màu xanh lá, nền trắng/xám nhạt, điểm hồng nhẹ cho nghiệp vụ cắm hoa.
- README.md là nguồn nghiệp vụ chính; khi ảnh concept mâu thuẫn với quy tắc tồn kho, ưu tiên quy tắc nghiệp vụ. Mỗi UID serialized có số lượng 1; không gộp 3 cành vào một UID. Số trong mockup chỉ là dữ liệu giả.

## Design tokens (đề xuất để hiện thực nhất quán)
Dùng Material 3 + ThemeData, font sans hỗ trợ tiếng Việt (Roboto hoặc Noto Sans). Không cần tải ảnh trang trí ngoài.
| Token | Giá trị |
|---|---|
| primary | #32783D |
| primaryContainer | #E9F4E8 |
| background | #F5F7F5 |
| surface | #FFFFFF |
| onSurface | #202824 |
| muted | #68736C |
| outline | #DEE5DF |
| assembly | #FCE7EE |
| pending | #FFF1DD / #A76713 |
| error | #B92B40 |
| assembled | #EEE7FA / #6544A0 |
| radius | 8–12dp, badge 999dp |
| spacing | 4, 8, 12, 16, 24, 32dp |
| typography | 12 caption, 14 body, 16 section, 20–24 page heading, 24–28 KPI |
| touch targets | Android >=48dp; desktop >=32dp với hỗ trợ keyboard |

## Responsive shell
- >= 1000dp: sidebar rộng khoảng 224dp; header 56dp, padding 24dp, nội dung cuộn riêng; DataTable/SliverList, thanh tìm kiếm, trạng thái sync.
- 600–999dp: NavigationRail hoặc drawer, bố cục 1–2 cột; bảng cuộn ngang khi cần.
- <600dp: app bar, bottom navigation Tổng quan / Sản phẩm / Quét mã / Giao dịch / Khác; safe area, nút chính dưới cùng, padding 16dp.
- Kiểm tra Windows 1366x768 và 1920x1080; Android 360x800 và 412x915 logical pixels; không khóa kích thước theo ảnh.
- Windows dùng scanner USB/keyboard wedge và nhập mã thủ công; Android camera QR + nhập mã thủ công. Không yêu cầu camera Windows để dùng chức năng kho.

## Sáu màn hình baseline
| ID | Route | Nội dung bắt buộc |
|---|---|---|
| D01 | /dashboard | sidebar, header tìm kiếm SKU/UID, tình trạng sync, KPI SKU/UID/tồn xác nhận/pending/thành phẩm; bảng ảnh, tên, SKU, tồn xác nhận, biến động chờ, tồn dự kiến |
| D02 | /products/:sku | ảnh, SKU, nhóm, đơn vị, giá, tồn; quét mã, nhập, xuất, dùng cắm; tabs UID/thống kê/lịch sử; mỗi UID một dòng, trạng thái, lô, vị trí, tìm/lọc |
| D03 | /assemblies/new | tên/sku/giá bán, ảnh, chọn BOM hoặc cắm tự do, quét UID, danh sách nguyên liệu, trả thừa, giá vốn + công, lưu nháp, hoàn thành |
| M01 | /dashboard | trạng thái sync, 4 thao tác nhanh quét/nhập/xuất/cắm, tìm kiếm, danh sách tồn với thumbnail, giao dịch gần đây, bottom navigation |
| M02 | /units/:uid | QR thật, UID, SKU, ảnh, trạng thái, lô/giá/vị trí, lịch sử vòng đời, xuất/sử dụng, điều chuyển; vô hiệu hóa thao tác không hợp lệ |
| M03 | /sync | số đã xác nhận/pending/đối soát, danh sách giao dịch, last sync, cảnh báo lỗi, đồng bộ ngay, chi tiết đối soát |

Các route trên áp dụng cả hai form factor. Cần thêm giao diện nhập hàng, xuất hàng, kiểm kê, danh mục, BOM, bán hàng, cài đặt, in tem; chưa có mockup ảnh riêng, triển khai theo cùng component và xin duyệt trước khi thay đổi layout lớn.

## Shared components
AppShell, AppHeader, SyncStatus, KpiCard, ProductThumbnail, StockSummary, ProductTable, ProductListTile, UnitStatusChip, UnitTimeline, ScanInput, TransactionEditor, AssemblyEditor, PendingQueue, EmptyState, ConfirmDialog, ErrorPanel, PrimaryButton.
- Sử dụng dữ liệu typed model, widget tái sử dụng; không render ảnh mockup làm nền giao diện, không fake nút.
- Các action có label tiếng Việt; icon chuẩn Material; tooltip với nút icon desktop.
- Tồn xác nhận, pending có dấu +/−, tồn dự kiến và thời điểm cập nhật phải phân biệt. Chỉ báo xanh khi không có giao dịch pending/xung đột; nếu dữ liệu offline cũ hiển thị rõ.
- Hiển thị loading, empty, error, offline, pending, conflict, disabled, validation; không ghi kho do thao tác nháp. Có xác nhận trước nghiệp vụ ảnh hưởng kho.
- Cắm hoa serialized: quét mỗi UID một lần, số lượng 1; hiển thị lỗi UID đã bán/đã giữ/đã thuộc bình khác, không cho xác nhận. Vật tư quantity/lot mới dùng số lượng >1. Không hiển thị lợi nhuận chắc chắn nếu giá vốn chưa biết.
- Giá VND định dạng vi-VN; ảnh sản phẩm thực đọc từ nguồn dữ liệu khi có, fallback placeholder.

## Quy trình nghiệm thu UI
1. Tạo Flutter app theme, shell, component; triển khai 6 màn hình với fake repository và dữ liệu mẫu không chứa thông tin thật.
2. Build/run Windows và Android, kiểm tra navigation, responsive, không overflow, thao tác bàn phím/touch, accessibility, các trạng thái sync.
3. Lưu ảnh chụp thực tế vào docs/ui/screenshots/ theo tên route + kích thước (không chứa dữ liệu thật); đối chiếu mockup và tài liệu, ghi lại sai khác.
4. Chỉ đánh dấu hoàn thành sau khi có ảnh chụp build và kiểm thử. Sau khi duyệt UI mới tích hợp SQLite/API Google, vẫn giữ mock repository để test.
5. Không đổi chủ đạo, thêm chức năng ERP thừa, hoặc bỏ màn hình khi chưa có yêu cầu. Nếu cần thay đổi thiết kế, cập nhật spec và ghi lý do.

## Trạng thái triển khai 0.1.0

Đã có Flutter source trong `lib/ui`, theme Noto Sans đóng gói offline, sidebar PC và thanh điều hướng điện thoại. Ảnh widget render từ code nằm tại [screenshots](screenshots/), dùng dữ liệu mẫu tách khỏi kho thật. Kết quả kiểm thử và build thực tế xem [VALIDATION.md](../VALIDATION.md).

Các màn hình mở rộng (nhập/bán, từng UID, mẫu cắm, kiểm kê, lịch sử, cài đặt) dùng chung theme/component. Phiếu cắm mới mở bằng dialog rồi chuyển sang trang chi tiết; phần nguyên liệu và tổng giá vốn được xếp dọc trên điện thoại. Trạng thái ảnh chờ được hiển thị cùng giao dịch chờ để không báo đồng bộ xong khi ảnh còn thiếu.

Mockup giữ vai trò tham chiếu bố cục; các con số được lấy từ controller và QR encode UID thật. Ảnh render widget không thay thế kiểm tra camera, máy in hoặc app trên Windows/Android vật lý.

## Bổ sung 0.2.0: in tem cuộn và LAN

Các nút in hiện có mở dialog chung `LabelPrintDialog`. PC dùng hai cột cấu hình/danh sách và xem trước; điện thoại xếp dọc, footer giữ số tem và nút thao tác. Theme, shell và bố cục các trang kho giữ theo token hiện hữu. Mục Máy in tem trong Cài đặt mở cùng phần thiết lập, không tự in.

Cho chọn UID, tìm kiếm, chọn/bỏ chọn, số bản, khổ mm, DPI, giấy cuộn/A4 và cách in hệ thống/TSPL/ZPL. LAN hiển thị IP/cổng và nút kiểm tra kết nối. Xem trước sử dụng bitmap thật của UID đầu tiên được chọn. In thử luôn là một bản; nút chính ghi rõ tổng số tem, tối đa 500 tem/lượt. Khóa thao tác trong lúc gửi, hiển thị riêng lỗi, đã gửi và hủy hộp thoại; không báo giấy đã in xong từ kết quả TCP.

Ảnh thực sinh từ widget với `DUMP_LABEL_UI=true`; test kiểm tra 360×800 và 1366×768, thêm ảnh kiểm tra 390×844. Hướng dẫn nghiệp vụ in tại [IN_TEM_LAN.md](../IN_TEM_LAN.md).

[Ảnh in tem PC](screenshots/desktop-1366-label-print.png) · [Ảnh in tem Android](screenshots/android-390-label-print.png). Ảnh dùng PNG từ renderer tem thật, nạp đầy đủ font chữ/biểu tượng và chờ giải mã ảnh trước khi chụp.
