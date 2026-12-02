# AGENTS.md — hướng dẫn phát triển quanlykho-nxd

## Đọc trước khi làm việc
1. [README.md](README.md) — nghiệp vụ, phạm vi, kiến trúc và tiêu chí nghiệm thu.
2. [docs/ui/UI_SPEC.md](docs/ui/UI_SPEC.md) — design system, responsive shell, route, component, nghiệm thu giao diện.
3. [docs/ui/mockup-v0.1.svg](docs/ui/mockup-v0.1.svg) — bản vector tham chiếu sáu màn hình người dùng đã tạm duyệt.

## Quy tắc bắt buộc
- Ưu tiên tồn kho chính xác, không ghi đè snapshot, UID bất biến, ledger/outbox chống trùng.
- Windows và Android chung code Flutter, UI thích ứng kích thước màn hình, toàn bộ label tiếng Việt.
- Bám bố cục mockup và token UI; không dùng ảnh làm giao diện; không tự thay theme hoặc thiết kế lại dashboard. Các màn hình chưa có mẫu phải dùng component chung.
- Giai đoạn đầu dựng UI với dữ liệu giả và các trạng thái, chụp screenshot chạy thật để đối chiếu, không tuyên bố đã build nếu chưa build.
- Không hiển thị sync thành công khi còn pending/conflict. Không cho serialized UID có số lượng >1; QR hiển thị trong app phải encode UID thật.
- Đọc code/tài liệu hiện hữu trước khi thay đổi; cập nhật tài liệu và tiêu chí test khi có yêu cầu mới; không commit credential/dữ liệu thật/ảnh kho thật vào repo public.
- Mockup là bản tham chiếu tạm duyệt, không phải bằng chứng chức năng đã hoạt động. Nếu có mâu thuẫn, README về nghiệp vụ ưu tiên hơn hình ảnh.
