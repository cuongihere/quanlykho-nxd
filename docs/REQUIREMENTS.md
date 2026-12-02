# Yêu cầu nghiệp vụ ban đầu — Quản lý kho NXD

Ứng dụng quản lý kho gia đình chuyên cho hoa giả, bình hoa, phụ kiện và bình hoa thành phẩm. Windows và Android cùng sử dụng một nguồn dữ liệu, không cần duy trì PC làm máy chủ.

**Ngày ghi nhận:** 02/12/2026

**Trạng thái tài liệu:** Bản yêu cầu được ghi nhận trước triển khai. Tiến độ và tính năng thực tế xem [README](../README.md) và [kết quả kiểm thử](VALIDATION.md). Các mục “đề xuất” dưới đây không tự động trở thành chức năng đã làm.

## 1. Mục tiêu và phạm vi

### Bổ sung đã yêu cầu: in tem qua LAN (02/12/2026)

- Máy in tem ở cùng mạng LAN; thêm chức năng in tem mã cho từng đơn vị vật lý.
- Triển khai chọn UID, xem trước, khổ tem tùy chỉnh, in thử/in lại và lưu cấu hình riêng thiết bị.
- Có đường in qua trình điều khiển hệ thống và LAN trực tiếp cho TSPL/ZPL. Không tự suy đoán giao thức chỉ từ việc máy có cổng mạng; model/khổ tem thực tế còn chờ người dùng cung cấp.
- In lại giữ UID cũ, không làm thay đổi tồn. Lỗi gửi một phần không tự retry để tránh lặp tem.
- Hướng dẫn, giới hạn và cách kiểm tra máy thật: [IN_TEM_LAN.md](IN_TEM_LAN.md).

### Yêu cầu người dùng
- Quản lý tồn kho thực tế chính xác là ưu tiên hàng đầu.
- Có ứng dụng Windows và Android dùng chung dữ liệu; PC tắt vẫn sử dụng Android được.
- Không thuê máy chủ, không có phí dịch vụ định kỳ; ưu tiên hạ tầng miễn phí của Google, trong hạn mức.
- Thiết bị có dữ liệu local; phát sinh nghiệp vụ thì đồng bộ lên/xuống ngay khi có mạng, không phải ghi trực tiếp mọi thao tác nháp lên Google.
- Chống trùng, chống ghi đè, xử lý hai thiết bị thao tác đồng thời và mất kết nối.
- Hoa, bình và thành phẩm có mã chủng loại chung nhưng mỗi đơn vị vật lý có ID riêng; quét chính xác từng đơn vị để tránh nhầm lẫn.
- Cắm hoa theo mẫu có sẵn hoặc tạo bình mới tự do bằng quét nguyên liệu; cho phép nhập bình đã cắm trước đây mà chưa biết công thức.

### Định hướng đề xuất (chưa phải yêu cầu cuối cùng)
Tự phát triển ứng dụng chuyên biệt, không fork nguyên ERP. Flutter cho Windows/Android, SQLite trên từng máy, Google Apps Script API + Google Sheets làm dữ liệu trung tâm, Google Drive lưu ảnh/sao lưu. InvenTree là nguồn tham khảo nghiệp vụ (https://github.com/inventree/InvenTree và https://github.com/inventree/inventree-app); ERPNext, Dolibarr là các phương án tham khảo khác. FloraStock chỉ là tên gợi ý, tên repo chính thức hiện là quanlykho-nxd.

## 2. Quản lý danh mục và từng đơn vị hàng

| Khái niệm | Ý nghĩa |
|---|---|
| SKU | Mã chung của chủng loại/biến thể, ví dụ HHT = hoa hồng trắng |
| UID | ID bất biến duy nhất của một đơn vị vật lý |
| Lô nhập | Nguồn hàng, ngày nhập, nhà cung cấp, giá vốn thực tế |
| BOM | Công thức mẫu, định mức theo SKU |
| Assembly | Thành phẩm thực tế và các UID/nguyên liệu cấu thành |
| Transaction | Giao dịch kho có ID duy nhất, nhật ký lịch sử |

Ví dụ nhập 10 cành HHT: sinh 10 UID, mỗi cành một QR; tên tem có thể là HHT-000001 ... HHT-000010. Các mã minh họa không phải cơ chế cấp ID cuối cùng: dùng UUID sinh offline, tránh hai máy sinh trùng mã; mã dễ đọc phải có cơ chế đảm bảo duy nhất (ví dụ prefix thiết bị hoặc cấp số tại server). Không tái sử dụng UID kể cả khi đã bán/xóa mềm. Đổi tên hoặc in lại tem không đổi UID.

Thông tin danh mục đề xuất: tên, SKU, nhóm (hoa/bình/phụ kiện/thành phẩm), màu, kích thước, chất liệu, đơn vị, ảnh, giá bán, ngưỡng tồn thấp, ghi chú. Đơn vị vật lý lưu UID, SKU, lô, giá vốn, trạng thái, vị trí, lịch sử, liên kết thành phẩm. Một SKU có nhiều lô và giá nhập khác nhau.

Ba chế độ theo SKU (đề xuất):
- SERIALIZED: theo UID từng cành hoa, bình, thành phẩm; mặc định cho các nhóm chính.
- LOT: theo lô/bó/túi.
- QUANTITY: theo số lượng cho keo, dây thép, xốp/vật tư nhỏ. Không bắt buộc dán tem từng vật tư giá trị thấp.

Không cho quét trùng một UID trong cùng phiếu, xuất UID đã bán, xuất UID thuộc bình khác, hoặc dùng lại UID đã thanh lý. Với SKU theo UID, tồn kho được tính từ số đơn vị ở trạng thái khả dụng, không nhập tay số tổng. Các số lượng tổng hợp chỉ là dữ liệu dẫn xuất. Tồn nguyên liệu rời không bao gồm nguyên liệu đã nằm trong thành phẩm. Phân biệt tồn khả dụng, đang giữ/cắm, thành phẩm và đã bán.

## 3. Vòng đời và giao dịch kho

Trạng thái đề xuất: AVAILABLE (trong kho), RESERVED (đang giữ/cắm), ASSEMBLED (thuộc thành phẩm), SOLD (đã bán), DAMAGED/DISPOSED (hỏng/thanh lý). Trạng thái đồng bộ là thuộc tính riêng, không trộn vào trạng thái nghiệp vụ.

- Nhập hàng: tạo phiếu, chọn SKU, số lượng, lô/giá nhập, sinh UID tự động, in tem QR hàng loạt. Nhập tăng tồn sau xác nhận.
- Xuất bán lẻ: quét UID hoặc SKU/số lượng tương ứng chế độ theo dõi; lưu phiếu và giá vốn.
- Kiểm kê: quét UID, nhận diện thiếu/thừa/nhầm vị trí; chênh lệch xử lý bằng phiếu điều chỉnh, không ghi đè trực tiếp số tồn.
- Hủy/trả hàng: ghi giao dịch đảo ngược có tham chiếu bản gốc, kiểm tra điều kiện; không xóa lịch sử.
- Hư hỏng/thanh lý: đổi trạng thái bằng giao dịch ghi nhận lý do.
- Lưu nhật ký người thao tác, thiết bị, thời gian, trước/sau và mã giao dịch.

## 4. Cắm hoa, thành phẩm và combo

Hỗ trợ:
1. Theo mẫu BOM: chọn công thức, số lượng, chọn/quét các UID thực tế; có thể gợi ý UID khả dụng nhưng phải xác nhận vật lý, không mặc định dùng UID bất kỳ.
2. Cắm tự do: tạo phiếu cắm, quét bình và từng cành hoa, thêm phụ kiện theo chế độ quản lý; chụp ảnh, tính giá vốn, tiền công, nhập giá bán; xác nhận tạo thành phẩm có UID và QR riêng. Có thể lưu công thức SKU thành mẫu mới.
3. Theo mẫu có chỉnh sửa: thêm/bớt nguyên liệu, lưu thành phần thực tế và phiên bản BOM, không làm thay đổi lịch sử bình cũ.
4. Phiếu đang cắm: ghi số đã lấy/đã trả/thực tế dùng; UID được giữ khi xác nhận lấy hàng, không thể xuất cho phiếu khác. Trả thừa về kho; hoàn thành chuyển nguyên liệu giữ sang ASSEMBLED và nhập thành phẩm trong cùng giao dịch. Không trừ kho hai lần.
5. Combo bán hàng: bán nhóm sản phẩm rời cùng nhau, phân biệt với thành phẩm đã lắp ráp.
6. Bình đã cắm trước khi dùng app: nhập tồn đầu kỳ trực tiếp theo ảnh, UID, SKU, số lượng, giá bán; giá vốn có thể chưa biết hoặc ước tính và phải đánh dấu. Không bắt buộc khai BOM và không xuất nguyên liệu lần nữa. Chỉ hồi tố liên kết sau khi đối soát tồn đầu kỳ.
7. Tháo bình: chuyển thành phẩm khỏi tồn, trả nguyên liệu còn tốt về AVAILABLE theo UID cũ; vật tư hỏng ghi nhận riêng. Không tạo lại nguyên liệu đã bán/không còn thực tế.

Giá vốn thành phẩm = tổng giá vốn nguyên liệu thực tế + công cắm + chi phí trực tiếp nếu có. Chốt giá vốn lịch sử tại giao dịch, không đổi theo giá danh mục sau này. Lợi nhuận gộp = doanh thu thuần - giá vốn; thiếu giá vốn phải cảnh báo, không coi là 0.

## 5. Kiến trúc và đồng bộ

```mermaid
flowchart TD
  W[Windows Flutter] <--> L1[SQLite + outbox PC]
  A[Android Flutter] <--> L2[SQLite + outbox Android]
  L1 <--> S[Apps Script API]
  L2 <--> S
  S <--> G[Google Sheets: ledger và trạng thái xác nhận]
  S <--> D[Google Drive: ảnh và backup]
```

### Nguyên tắc
- Local-first + event-driven sync + transaction ledger + outbox. Không đồng bộ nguyên file SQLite qua Drive, không ghi đè snapshot tồn.
- Lưu giao dịch local và outbox trong cùng SQLite transaction. Gửi payload với transaction UUID bất biến, device ID, loại nghiệp vụ, UID/biến động, phiên bản mong đợi, thời gian local.
- Mở app, quay lại foreground, xác nhận nhập/xuất/cắm/bán/sửa/kiểm kê, có mạng trở lại: kích hoạt đồng bộ ngay. Chu kỳ kiểm tra khi app mở đề xuất 30 giây (điều chỉnh theo quota); có nút đồng bộ thủ công. Không cam kết đồng bộ tức thì khi app bị hệ điều hành đình chỉ.
- Mỗi thiết bị chỉ một sync worker đang chạy. Tải thay đổi kể từ cursor xác nhận, gửi hàng đợi theo thứ tự phụ thuộc, tải lại thay đổi/ACK; không áp dụng thay đổi hai lần. Giữ dữ liệu pending riêng với bản sao đã xác nhận, tránh tính trùng tồn.
- Tất cả ghi dữ liệu chính thức phải qua một Apps Script backend. Dùng ScriptLock bao quanh kiểm tra idempotency, phiên bản, tồn, ghi dữ liệu. Nếu lock timeout thì thử lại. Không chỉnh tay bảng dữ liệu gốc hay dùng backend ghi khác bỏ qua lock.
- Kiểm tra transaction UUID đã xử lý: nếu cùng payload trả ACK cũ; nếu cùng ID khác payload báo lỗi. Dùng server sequence tăng dần cho feed; cursor chỉ tiến sau khi đã commit local thành công.
- Ghi ledger, cập nhật trạng thái UID/tồn dẫn xuất, liên kết thành phẩm, kết quả idempotency và sequence trong một Sheets API batchUpdate nguyên tử trên cùng spreadsheet. Không chia nghiệp vụ cắm hoa thành nhiều lần ghi. Lock không tự biến nhiều lệnh ghi độc lập thành transaction.
- Server xác thực quyền, kiểm tra trạng thái/phiên bản UID, tính đủ tồn, không cho tồn xác nhận âm. Hai thiết bị xuất cùng UID: chỉ một được xác nhận; giao dịch kia vào đối soát. Sửa cùng danh mục kiểm tra revision, không mặc định last-write-wins.
- Offline: vẫn lưu thao tác nhưng chưa xác nhận kho chính thức, hiển thị rõ tồn xác nhận/tồn dự kiến/số pending/thời điểm sync. Không thể đảm bảo không bán vượt tồn vật lý nếu cả hai thiết bị cùng offline; nếu bắt buộc chắc chắn, yêu cầu online khi xác nhận xuất hoặc dùng phân bổ tồn (chưa chốt). Không tự xóa giao dịch lỗi; đối soát thực tế.
- Mất ACK sau khi server ghi: retry cùng UUID, không thực hiện lần hai. Mất mạng/429/timeout: backoff tăng dần + jitter, queue bền vững qua crash. Lỗi nghiệp vụ vào đối soát, không retry vô hạn.
- Ảnh upload riêng, có trạng thái pending, ID ổn định chống trùng; lỗi ảnh không làm mất giao dịch kho. Sao lưu định kỳ; kiểm tra khả năng phục hồi; thiết bị mất chỉ khôi phục dữ liệu đã đồng bộ.

## 6. Mô hình dữ liệu dự kiến

| Bảng | Vai trò |
|---|---|
| products | Danh mục SKU và tracking mode |
| product_units | UID, trạng thái, cost, lô, revision |
| import_batches | Lô nhập, nguồn và chi phí |
| stock_transactions / transaction_lines | Ledger giao dịch bất biến, UID/quantity |
| assembly_templates / template_lines | BOM và phiên bản |
| assemblies / assembly_components | Phiếu cắm và nguyên liệu thực tế |
| sales_orders / sales_order_lines | Bán hàng, hủy/trả |
| suppliers / customers | Đối tác (nếu cần) |
| stocktakes | Kiểm kê và đối soát |
| image_refs | Tham chiếu ảnh |
| sync_queue / sync_cursor | Outbox local và cursor |
| devices / users | Thiết bị, quyền truy cập |

Schema này là thiết kế khái niệm, chưa phải migration. Tiền VND nên lưu số nguyên; số lượng UID là nguyên; vật tư cần đơn vị đo rõ ràng.

## 7. Giao diện và chức năng dự kiến

Windows: tổng quan, danh mục hoa/bình/phụ kiện/thành phẩm, nhập/xuất, in QR hàng loạt, phiếu cắm, mẫu cắm, bán hàng, kiểm kê, nhật ký, đối soát, báo cáo, cài đặt. Hỗ trợ tìm bằng mã/tên/ảnh; nhập/xuất Excel hoặc CSV khi cần.

Android: camera chụp ảnh, quét QR/barcode, tra cứu tồn, nhập/xuất, tạo phiếu cắm theo mẫu hoặc tự do, hoàn thành/tháo bình, bán, kiểm kê, nút sync, cảnh báo quét sai. Giao diện tiếng Việt, tối ưu thao tác tại kho.

Trạng thái sync hiển thị: đã đồng bộ, đang đồng bộ, số giao dịch chờ, lỗi/đối soát, lần đồng bộ cuối. Không hiển thị trạng thái xanh khi còn giao dịch chưa xác nhận.

Báo cáo đề xuất: tồn khả dụng theo SKU/UID, giá trị tồn, hàng sắp hết, lịch sử nhập/xuất, nguồn hàng, giá vốn thành phẩm; doanh thu/lợi nhuận và khách hàng là mở rộng, không làm phức tạp MVP kho gia đình.

## 8. Hạ tầng miễn phí, bảo mật

- Flutter, SQLite, GitHub, Google Sheets, Apps Script và Drive trong hạn mức miễn phí; không yêu cầu VPS, tên miền hay PC bật liên tục. Quota và chính sách miễn phí có thể thay đổi; kiểm tra tài liệu chính thức khi triển khai.
- Drive lưu ảnh nén, thư mục riêng, backup có chính sách giữ phiên bản. Sheets lưu dữ liệu cấu trúc và ledger. Dung lượng Google miễn phí dùng chung các dịch vụ của tài khoản.
- Đề xuất tài khoản Google riêng cho kho. Chốt thiết kế xác thực API trước triển khai; không dùng endpoint ghi công khai vô bảo vệ, không nhúng bí mật dài hạn vào APK/EXE/repo. Giới hạn quyền và xác thực thiết bị/người dùng, bảo vệ dữ liệu local/backup.
- Repo hiện công khai: tuyệt đối không commit thông tin đăng nhập, token, ảnh/dữ liệu kinh doanh thật hoặc database sản xuất. Chỉ mã nguồn, tài liệu, dữ liệu giả.
- Tài liệu tham khảo: https://developers.google.com/apps-script/reference/lock/lock-service ; https://developers.google.com/workspace/sheets/api/guides/batch ; https://developers.google.com/apps-script/guides/services/quotas .

## 9. Roadmap đề xuất

- [ ] P0: chốt luồng nghiệp vụ, tracking mode, schema/state machine, xác thực và sync contract.
- [ ] P1: Flutter Windows/Android skeleton, SQLite, danh mục SKU/UID, nhập tồn đầu kỳ, sinh/in QR, quét QR, nhập/xuất/kiểm kê.
- [ ] P2: Apps Script + Sheets, outbox/ACK/idempotency/lock/cursor, đồng bộ 2 thiết bị, lỗi/offline và backup. Bắt buộc đạt kiểm thử trước sử dụng dữ liệu thật.
- [ ] P3: phiếu cắm tự do, giữ/trả nguyên liệu, BOM, thành phẩm, tháo bình, giá vốn và ảnh.
- [ ] P4: bán hàng/combo, hoàn/hủy, báo cáo, giao diện tối ưu, xuất Excel/CSV; build Windows và Android.
- [ ] P5: kiểm thử thực tế, tài liệu cài đặt, phục hồi, tối ưu quota.

Thứ tự ưu tiên: tồn kho chính xác > ổn định > thao tác nhanh > giao diện đẹp. Không mở rộng thành ERP nếu không cần.

## 10. Tiêu chí nghiệm thu tối thiểu

- Nhập 10 cành cùng SKU sinh 10 UID khác nhau; in lại giữ UID; hai máy nhập offline không trùng ID.
- Quét một UID hai lần không tăng số đã lấy; UID đã bán/thuộc thành phẩm khác không xuất được.
- Hai máy đồng bộ cùng lúc xuất cùng UID: một thành công, một cần đối soát; tổng tồn không âm.
- Hai máy xuất hai UID khác nhau của cùng SKU: cả hai được ghi nhận, tồn chính xác.
- Gửi lại sau mất ACK/crash không tạo giao dịch hay trừ kho lần hai; cursor và local outbox khôi phục chính xác.
- Cắm bình: nếu một nguyên liệu không hợp lệ, không ghi một phần giao dịch; hoàn thành đúng không trừ lần hai nếu đã giữ.
- Trả thừa/tháo bình/hủy hợp lệ khôi phục UID cũ; lịch sử còn nguyên.
- Nhập bình cũ chưa BOM không tự trừ nguyên liệu; giá vốn chưa biết hiển thị đúng.
- PC tắt, Android vẫn sync; PC mở lại tải được thay đổi. Offline hiển thị pending và tự sync khi có mạng.
- Thay đổi giá/phiên bản BOM không sửa giá vốn và cấu thành đã chốt.
- Phục hồi dữ liệu từ backup và kiểm tra tổng tồn theo UID/ledger; API từ chối yêu cầu không được xác thực.

## 11. Những điểm cần trao đổi tiếp

Quy cách phân loại SKU/biến thể; quy tắc mã dễ đọc và kích thước tem; nhập hàng theo cành/bó; vị trí kho; quy trình kiểm kê ban đầu; số thiết bị/tài khoản; cách xác thực Google; chấp nhận xuất offline hay bắt buộc online; báo cáo tối thiểu; tên thương mại và thiết kế UI. Các thông số 30 giây, lịch backup hằng ngày và danh sách module là đề xuất có thể điều chỉnh.

## 12. Quy tắc cập nhật dự án

Đọc README trước khi viết code. Khi có yêu cầu mới, cập nhật tài liệu và phân biệt yêu cầu người dùng, đề xuất và tính năng thực sự đã triển khai. Không đánh dấu hoàn thành nếu chưa có code/kiểm thử. Khi tài liệu lớn hơn, tách thành docs/REQUIREMENTS.md, docs/ARCHITECTURE.md, docs/ROADMAP.md và liên kết từ README. Không đưa dữ liệu thật hoặc bí mật lên GitHub.

## 13. Thiết kế giao diện tạm duyệt (02/12/2026)

- [Mockup vector sáu màn hình Windows/Android](ui/mockup-v0.1.svg).
- [Đặc tả UI và design tokens](ui/UI_SPEC.md).
- [Hướng dẫn bắt buộc cho coding agent](../AGENTS.md).

Dựng giao diện với dữ liệu mẫu trước, đối chiếu screenshot build thật rồi mới kết nối backend. Mockup là bản vector tái dựng, không phải PNG gốc hoặc app đã build.
