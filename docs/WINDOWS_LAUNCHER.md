# Windows: tự tải đủ ứng dụng vào thư mục app

Đã kiểm chứng đầy đủ bằng [Windows CI, build 3](https://github.com/cuongihere/quanlykho-nxd/actions/runs/46808482422): tải launcher công khai, chạy BAT thật bằng PowerShell 5.1, tải đủ runtime và mở EXE. [Bản launcher đã kiểm tra](https://github.com/cuongihere/quanlykho-nxd/releases/download/windows-build-3/KhoHoa-Launcher.zip).

## Dùng bình thường

1. Tải [KhoHoa-Launcher.zip](https://github.com/cuongihere/quanlykho-nxd/releases/latest/download/KhoHoa-Launcher.zip).
2. Giải nén **toàn bộ ZIP** vào nơi có quyền ghi, ví dụ `D:\KhoHoa` hoặc một thư mục riêng trong Downloads. Không chạy BAT ngay bên trong trình xem ZIP.
3. Bấm `CHAY_KHO_HOA.bat`. Lần đầu cần Internet để tải gói Windows; app tự mở sau khi tải, kiểm tra và giải nén xong.
4. Lần sau bấm lại file BAT đó. Khi bản cài còn đầy đủ, bộ khởi chạy mở ngay bằng file trên máy; không kiểm tra mạng, không chạy Flutter.

Trong thư mục đã giải nén có:

| Đường dẫn | Vai trò |
|---|---|
| `CHAY_KHO_HOA.bat` | Bấm để mở app; tự tải lần đầu |
| `CAP_NHAT_KHO_HOA.bat` | Đóng app rồi bấm để lấy bản mới |
| `scripts/windows/Start-KhoHoa.ps1` | Bộ tải và khởi chạy bằng PowerShell có sẵn trong Windows |
| `app/versions/<commit>-<hash>/` | EXE, toàn bộ DLL, Flutter data và font đã tải |
| `app/current.json` | Bản đã kiểm tra được chọn để mở |
| `app/downloads/` | Nơi tải tạm; file tải lỗi bị loại bỏ |

Không cần cài Flutter, Dart, Node, Git, Visual Studio hoặc tự tìm DLL. Bản Windows dành cho Windows 64-bit. Các thư viện Visual C++ cần thiết được lấy từ thư mục Redist của Visual Studio trên máy build và đóng kèm gói phát hành.

Các file chương trình tải về nằm trong `app`. **Dữ liệu kho và khóa thiết bị tiếp tục ở vị trí riêng hiện tại do app quản lý trên Windows**, để cập nhật hoặc đổi thư mục launcher không làm mất tồn kho và phiếu chờ. Xóa thư mục launcher không thay cho xóa/khôi phục kho; dùng chức năng sao lưu trong app khi chuyển máy.

## Nếu đang dùng bản repo cũ

Ảnh lỗi `current Flutter SDK version is 3.50.0 ... requires >=3.50.1` xuất hiện vì BAT cũ gọi Flutter trên máy. Lấy bộ launcher mới ở liên kết trên hoặc cập nhật đầy đủ repo rồi chạy `CHAY_KHO_HOA.bat`. BAT mới không gọi `flutter pub get`, `flutter run` hoặc tự sửa Flutter toàn hệ thống.

`BUILD_WINDOWS.bat` vẫn dành riêng cho việc phát triển, cần SDK đúng phiên bản và Visual Studio C++. Để sử dụng app hằng ngày, dùng `CHAY_KHO_HOA.bat`.

## Cập nhật và tải bị gián đoạn

- Cập nhật có chủ đích qua `CAP_NHAT_KHO_HOA.bat`, sau khi đóng app.
- Bộ tải chỉ nhận manifest HTTPS và đường dẫn release đúng repo. Gói ZIP phải khớp SHA-256, có đủ thành phần bắt buộc và không chứa đường dẫn thoát thư mục.
- Bản mới được giải nén vào thư mục tạm; chỉ khi đầy đủ mới chuyển `current.json` sang bản mới. File tải lỗi không thay thế bản đang chạy.
- Nếu cập nhật thất bại, mở lại `CHAY_KHO_HOA.bat` để dùng bản cũ còn đầy đủ. Các phiên bản chương trình cũ được giữ; dữ liệu kho không bị trình cập nhật xóa hoặc chép đè.
- Bấm hai lần khi đang tải không tạo hai tiến trình cài đặt; khi app đã mở, bộ khởi chạy chuyển về cửa sổ đang có.
- Lần đầu không có mạng thì chưa tải được app; sau khi cài đủ, vẫn mở kho local khi mất mạng. Đồng bộ Google tiếp tục theo cơ chế hàng đợi của app.

## Đóng gói và kiểm chứng

Workflow Windows build Flutter trên GitHub, đóng kèm CRT x64, giải nén lại gói rồi mở EXE với PATH không chứa Flutter/Visual Studio. Kiểm tra cửa sổ phản hồi và các DLL CRT được nạp từ chính thư mục app. Bộ regression của launcher chạy bằng Windows PowerShell 5.1, không cần cài thêm thư viện kiểm thử.

Các asset được upload vào release nháp đầy đủ trước khi xuất bản; `windows-latest.json` trỏ đến URL theo tag bất biến. Release đã công khai không bị ghi đè khi chạy lại cùng job. [Kết quả thực tế](VALIDATION.md) phân biệt kiểm thử local, CI Windows và thao tác trên máy người dùng.

Tham khảo chính thức: [Flutter Windows](https://docs.flutter.dev/platform-integration/windows/building), [Microsoft: phân phối thư viện Visual C++](https://learn.microsoft.com/en-us/cpp/windows/redistributing-visual-cpp-files). Vì DLL được đóng kèm app, chúng được cập nhật qua bản phát hành Kho Hoa mới.
