# Kết nối Google miễn phí cho Kho Hoa Gia Đình

App lưu dữ liệu trên thiết bị để thao tác nhanh. Muốn PC và Android dùng chung kho, cần **cài backend một lần trên tài khoản Google của gia đình**, rồi nhập thông tin kết nối trên từng máy. Chưa có backend hay quyền Google nào được tạo tự động từ repository này.

## 1. Tạo dự án Apps Script

1. Đăng nhập tài khoản Google dùng cho kho, mở [script.google.com](https://script.google.com/), chọn **Dự án mới / New project**; đặt tên `Kho Hoa Gia Đình`.
2. Sao chép toàn bộ nội dung [backend/Code.gs](../backend/Code.gs) vào file `Code.gs` mặc định.
3. Bấm dấu **+ → Script**, tạo file `Domain` và dán [backend/Domain.gs](../backend/Domain.gs). Apps Script tự dùng đuôi `.gs`.
4. Vào **Project Settings / Cài đặt dự án**, bật hiển thị file `appsscript.json`; mở file này và thay bằng [backend/appsscript.json](../backend/appsscript.json).
5. Kiểm tra mục **Services / Dịch vụ** có **Google Sheets API v4**, tên ký hiệu `Sheets`. Nếu chưa có, bấm **+**, chọn Google Sheets API và thêm. Nếu Google yêu cầu bật Sheets API trong Cloud project, làm theo liên kết của dự án.
6. Lưu dự án. Không dán khóa kết nối hoặc dữ liệu kho vào mã nguồn/repository.

## 2. Tạo database và thư mục ảnh

Chọn hàm **`setupNxd`** ở thanh trên rồi bấm **Run / Chạy**. Lần đầu Google yêu cầu cấp quyền Sheets/Drive và quản lý trigger cho script do chính bro vừa tạo; kiểm tra đúng tài khoản và đúng dự án trước khi cấp quyền.

Hàm tạo thư mục `Kho Hoa Gia Đình — dữ liệu`, trong đó có:

- Spreadsheet `Kho Hoa Gia Đình — cơ sở dữ liệu` với các tab `Entities`, `Events`, `Meta`.
- Thư mục `Ảnh sản phẩm` riêng tư.
- Thư mục `Sao lưu`.

URL spreadsheet xuất hiện trong **Execution log / Nhật ký thực thi**. Chạy lại setup sẽ trả về kho cũ, không tạo kho mới khi Script Properties đã cấu hình. Không sửa, sắp xếp hoặc xóa hàng trong các tab dữ liệu. App dùng số thứ tự nhật ký để đồng bộ và phát hiện dữ liệu bị sửa ngoài hệ thống.

## 3. Cấp khóa cho từng thiết bị

Mỗi máy có một ID và khóa riêng để có thể thu hồi độc lập khi mất thiết bị.

1. Mở app trên máy cần kết nối, vào **Cài đặt → Đồng bộ Google**, sao chép **Mã thiết bị** đang hiển thị. App tự tạo UUID riêng và lưu ổn định trên máy; không tự đặt hoặc thay mã này.
2. Trong Apps Script, vào **Project Settings → Script Properties → Add script property**. Thêm `DEVICE_ID_TO_REGISTER` với **đúng UUID vừa sao chép từ app**, không dùng tên máy thay cho UUID.
3. Có thể thêm `DEVICE_NAME_TO_REGISTER` = `Máy tính cửa hàng` hoặc tên dễ nhớ tùy ý. Chỉ tên này được tự đặt; tên không thay thế mã thiết bị.
4. Lưu. Quay lại editor, chạy **`registerDevice`**. Nhật ký hiển thị **Mã thiết bị** và **Khóa kết nối**. Kiểm tra mã khớp với app rồi sao chép khóa ngay vào nơi riêng tư. Server lưu hash, không cung cấp chức năng đọc lại khóa.
5. Lặp lại trên điện thoại: mở app Android, sao chép UUID của chính điện thoại rồi đăng ký khóa riêng. Hai máy dùng hai UUID khác nhau.

Khi mất khóa hoặc mất máy: đặt Script Property `DEVICE_ID_TO_REVOKE` = UUID cần thu hồi, chạy **`revokeDevice`**. Nếu vẫn dùng máy cũ, đăng ký lại đúng UUID đang hiển thị để cấp khóa mới. Máy thay thế dùng UUID do app trên máy đó tạo. Không đổi mã thiết bị để xử lý phiếu đang chờ đồng bộ. Những máy khác tiếp tục hoạt động.

## 4. Triển khai API

1. Bấm **Deploy → New deployment / Triển khai → Bản triển khai mới**.
2. Chọn loại **Web app / Ứng dụng web**.
3. **Execute as / Thực thi dưới danh tính:** chọn **Me / Tôi** (tài khoản chủ kho).
4. **Who has access / Ai có quyền truy cập:** chọn **Anyone / Bất kỳ ai**, để app native gọi được mà không phải đăng nhập trong trình duyệt. Mọi API đọc/ghi dữ liệu vẫn yêu cầu khóa thiết bị hợp lệ trong request.
5. Triển khai, sao chép **Web app URL** dạng `https://script.google.com/macros/s/.../exec`. Dùng `/exec`, không dùng URL thử nghiệm `/dev`.

Nếu tài khoản cơ quan chặn lựa chọn “Anyone”, cần quản trị viên cho phép hoặc dùng tài khoản Google cá nhân dành riêng cho kho. Không chia sẻ token OAuth của tài khoản Google. Endpoint chỉ trả thông tin giới thiệu nếu mở trực tiếp trong trình duyệt; dữ liệu kho chỉ có qua POST đã xác thực.

## 5. Cài kết nối trong app

Trong **Cài đặt → Đồng bộ Google**, nhập URL `/exec` và khóa đã cấp cho UUID đang hiển thị trên máy này. App dùng mã thiết bị đã tạo sẵn; không có bước nhập ID mới. Lưu rồi chọn **Đồng bộ ngay**. Tất cả máy dùng cùng URL, mỗi máy dùng khóa được đăng ký cho UUID riêng của mình.

Trước khi nhập hàng thật, thử kho trống bằng một SKU và hai UID thử nghiệm:

1. PC tạo sản phẩm và nhập 2 UID; đồng bộ. Android phải thấy đúng 2 UID sau khi đồng bộ.
2. Android xuất 1 UID; PC tải lại còn 1 UID khả dụng.
3. Tạm ngắt mạng trên hai máy, cùng chọn UID còn lại để xuất. Kết nối lại: chỉ một giao dịch được xác nhận; phiếu còn lại phải hiện cần đối soát. Không tự sửa phiếu lỗi bằng cách đổi phiên bản.
4. Quét cùng UID hai lần trong một phiếu: không tăng thành hai đơn vị.
5. Tạo phiếu cắm, giữ nguyên liệu, trả thừa, hoàn thành: nguyên liệu chuyển trạng thái và thành phẩm xuất hiện đúng một lần.
6. Tắt PC, thao tác trên Android; mở PC và đồng bộ lại để kiểm tra dữ liệu chung.

Dữ liệu chưa được máy chủ xác nhận phải có nhãn chờ đồng bộ; offline không thể đảm bảo biết thao tác vừa phát sinh trên máy khác. Giữ nguyên cơ chế đối soát nếu có xung đột thực tế.

## 6. Sao lưu và khôi phục

Chạy **`enableDailyBackup`** một lần để tạo lịch sao lưu khoảng 02:00 mỗi ngày theo múi giờ Việt Nam. Có thể chạy **`backupNxd`** để sao lưu ngay. Backend giữ 14 bản database gần nhất; chỉ các file có tên `NXD_backup_...` trong thư mục backup được xoay vòng. Ảnh nằm trong thư mục ảnh riêng, không nhân bản vào mỗi spreadsheet backup.

Khi cần phục hồi:

1. Dừng thao tác kho và đồng bộ trên các thiết bị. Giữ bản sao local cùng những phiếu chưa đồng bộ; không xóa app khi chưa lưu được pending.
2. Tạo **bản sao mới** từ spreadsheet backup để giữ nguyên bản backup gốc. Kiểm tra có đủ `Entities`, `Events`, `Meta`.
3. Trong Script Properties, thay `NXD_SPREADSHEET_ID` bằng ID bản sao mới. Giữ nguyên `NXD_IMAGES_FOLDER_ID` nếu ảnh vẫn còn.
4. ID kho thay đổi giúp client phát hiện đây là dataset phục hồi. Không tự ép cursor cũ vào kho đã phục hồi. Khôi phục thiết bị bằng bản local mới sau khi đã bảo toàn pending, tải lại toàn bộ nhật ký, rồi đối soát giao dịch phát sinh sau thời điểm backup.
5. Kiểm kê thực tế trước khi tiếp tục bán/xuất. Với dữ liệu đã thay đổi sau backup, cần kiểm tra phiếu thiếu/đã thực hiện; không nhập lại hàng loạt mù quáng.

Luồng phục hồi dataset trên nhiều máy cần được thử với dữ liệu mẫu trước. Bản sao lưu chưa thể chứa giao dịch đang chỉ có trên một điện thoại chưa đồng bộ.

## 7. Cập nhật backend

Sao lưu trước khi thay code. Dán bản mới `Code.gs`/`Domain.gs`, lưu và chạy test cục bộ nếu có môi trường Node. Chọn **Deploy → Manage deployments → Edit → New version → Deploy** để giữ URL cũ. Chỉ sửa code mà không cập nhật version deployment sẽ không đổi backend `/exec` đang chạy.

Không tạo dự án Apps Script thứ hai cùng ghi một spreadsheet: khóa chỉ áp dụng trong từng script. Tránh cho người khác quyền sửa sheet gốc.

## 8. Lỗi thường gặp

| Hiển thị | Cách kiểm tra |
|---|---|
| Chưa cấu hình | Chạy `setupNxd`, kiểm tra Script Properties |
| Khóa kết nối không đúng | ID và token đúng thiết bị; không có khoảng trắng thừa; chưa bị thu hồi |
| Nhận trang HTML/đăng nhập | Đúng URL `/exec`, deployment cho phép Anyone, đã triển khai phiên bản mới |
| `Sheets is not defined` | Bật Advanced Google Sheets service và dùng đúng manifest |
| Máy khác đang đồng bộ | Chờ app thử lại; không tạo phiếu mới cho cùng giao dịch |
| Cần đối soát | UID/phiên bản đã thay đổi; kiểm tra hàng thực tế và lịch sử phiếu |
| Cursor vượt máy chủ/đổi kho | Có thể đang nối nhầm URL hoặc vừa phục hồi; dừng ghi và kiểm tra dataset |
| Ảnh chưa có | Ảnh có queue riêng; đồng bộ từ thiết bị tạo ảnh trước |
| Google quota/timeout | Giảm tần suất kiểm tra, nén ảnh, chia phiếu nhập lớn; kiểm tra Executions, không sửa sheet để bỏ qua lỗi |

## Tài liệu chính thức

[Apps Script web apps](https://developers.google.com/apps-script/guides/web) · [Sheets service](https://developers.google.com/apps-script/advanced/sheets) · [LockService](https://developers.google.com/apps-script/reference/lock/lock-service) · [Atomic batch](https://developers.google.com/workspace/sheets/api/guides/batch) · [Quotas](https://developers.google.com/apps-script/guides/services/quotas).

Phần mềm không yêu cầu mua VPS/tên miền. Google có hạn mức và chính sách có thể thay đổi; kiểm tra mức sử dụng thực tế trong tài khoản của gia đình. Các test trong repo là test mô phỏng, chưa thay thế việc kiểm tra deployment và hai thiết bị thật.
