# BTL2 – Quản lý Nhà hàng – Café (Nhóm 3)

Hệ quản trị: **MySQL 8** (dùng MySQL Workbench). Ứng dụng: **Python + Flask**, chia theo **MVC**.

## Trong thư mục này có gì

| File / thư mục | Phần của đề | Nội dung |
|---|---|---|
| `01_tao_bang_va_du_lieu.sql` | Phần 1 (4.1, 4.2) + 6.2 | Tạo 25 bảng, ràng buộc, mã có tiền tố, dữ liệu mẫu, tạo `sManager` |
| `02_ham_thu_tuc_trigger.sql` | Phần 2 (5.1, 5.2) | 2 hàm, 6 thủ tục chính (+5 thủ tục phụ), 16 trigger |
| `03_kiem_thu_phan2.sql` | Phần 2 (minh chứng) | Gọi thử mọi hàm, thủ tục, trigger; in bảng 34 trường hợp đúng/sai |
| `04_demo_phan1.sql` | Phần 1 (minh chứng) | Demo từng ràng buộc: khóa tự tăng, mã tiền tố, DEFAULT, CHECK, UNIQUE, NOT NULL, khóa ngoại, CASCADE, SET NULL, cột GENERATED; chạy từng câu, cuối cùng ROLLBACK |
| `ung_dung/` | Phần 3 (6.3, 6.4) | Ứng dụng web (phương án 1): đăng nhập, quản lý món ăn, thống kê |

## Bước 1 – Tạo CSDL (MySQL Workbench, tài khoản **root**)

1. Mở kết nối **root** trong Workbench.
2. Mở `01_tao_bang_va_du_lieu.sql`, bấm ⚡ (Execute). Kết quả: 72 câu lệnh, không lỗi.
3. Mở `02_ham_thu_tuc_trigger.sql`, bấm ⚡. Không lỗi.
4. (Tùy chọn) Mở `03_kiem_thu_phan2.sql`, bấm ⚡. Tab kết quả cuối cùng là bảng 34 trường hợp:
   10 "Thành công", 24 "Bị chặn" kèm câu thông báo. File này **thay đổi dữ liệu**; muốn về dữ liệu gốc thì chạy lại 01 rồi 02.

> Phải dùng **root** cho file 01 và 02. Lỡ mở bằng sManager thì file dừng ngay ở câu đầu (lỗi 1227 hoặc 1142), không mất dữ liệu.

## Bước 2 – Chạy ứng dụng

**Cách dễ nhất:** bấm đúp `ung_dung/chay_ung_dung.bat`. Lần đầu nó tự cài thư viện (cần mạng), sau đó tự mở trình duyệt.

**Hoặc bằng dòng lệnh** (PowerShell, trong thư mục `ung_dung`):

```powershell
python -m venv .venv                         # chỉ làm lần đầu
.venv\Scripts\python -m pip install -r requirements.txt   # chỉ làm lần đầu
.venv\Scripts\python run.py
```

Mở <http://127.0.0.1:5000>, đăng nhập **sManager / sManager@2026**. Nhấn `Ctrl+C` trong cửa sổ đen để tắt ứng dụng.

MySQL chạy ở cổng khác 3306? Đặt biến môi trường trước khi chạy: `$env:DB_PORT = "3307"`.

## Ứng dụng làm gì (đối chiếu yêu cầu 6.3 – 6.4)

| Yêu cầu | Điểm | Nằm ở đâu |
|---|---|---|
| Đăng nhập / đăng xuất bằng sManager | 0.5 | Trang đăng nhập: ứng dụng kết nối MySQL bằng chính tài khoản nhập vào. Nút Đăng xuất ở góc trái dưới |
| CRUD một đối tượng, ≥ 1 màn hình dùng ≥ 2 bảng, kiểm tra dữ liệu, báo lỗi rõ | 1 | **Món ăn**: thêm/sửa ghi vào MENU_ITEM + MENU_ITEM_TAG qua `sp_ThemMon`/`sp_CapNhatMon`; xóa qua `sp_XoaMon`. Kiểm tra 3 lớp: trình duyệt, Controller, thủ tục trong MySQL. Trang chi tiết món đọc 7 bảng |
| Danh sách có lọc, sắp xếp; xóa / xem chi tiết / thêm từ màn hình này | 1 | **Món ăn**: tìm theo tên, lọc danh mục và trạng thái, bấm tiêu đề cột để sắp xếp (gọi `sp_DanhSachMon`); mỗi dòng có nút Xem, Sửa, Xóa; nút "+ Thêm món" ở đầu trang |
| Gọi hàm / thủ tục | 0.5 | **Thống kê**: `fn_DoanhThuThang`, `sp_DoanhThuTheoNgay`, `sp_ThongKeMonBanChay`. Cột "Còn làm được" gọi `fn_SoPhanCoTheLam` |
| Giao diện thân thiện (thưởng) | 0.5 | Giao diện tiếng Việt, định dạng tiền VNĐ, thông báo lỗi tại từng ô, hỏi xác nhận trước khi xóa |
| Kiến trúc MVC (thưởng) | 0.5 | `app/models` (SQL) – `app/templates` (giao diện) – `app/controllers` (điều phối) |

Ứng dụng làm theo **phương án 1** như thầy giải thích: đủ các yêu cầu 6.3, chọn **một** đối tượng để
thêm/xem/sửa/xóa (Món ăn), có lọc, sắp xếp và gọi hàm, thủ tục để hiện thống kê. Ứng dụng không làm thêm
nghiệp vụ khác như gọi món, thanh toán (đó là phương án 3, phải bổ sung Admin vào ERD).

Các trigger về đơn hàng, hóa đơn, khuyến mãi, bàn (Phần 2) vẫn có trong CSDL và được demo trong
Workbench bằng file `03_kiem_thu_phan2.sql`.

## Cấu trúc mã nguồn

```
ung_dung/
├── run.py, config.py, requirements.txt, chay_ung_dung.bat
└── app/
    ├── __init__.py          khởi tạo Flask, định dạng tiền / ngày, đăng ký Controller
    ├── db.py                kết nối MySQL theo tài khoản đăng nhập, dịch lỗi MySQL sang tiếng Việt
    ├── models/              MODEL: mon_an.py, thong_ke.py (mọi câu SQL nằm ở đây)
    ├── controllers/         CONTROLLER: auth.py, mon_an.py, thong_ke.py
    ├── templates/           VIEW: các trang HTML (Jinja2)
    └── static/              CSS, JavaScript
```

## Khi nộp bài

Nén thành 1 file .zip gồm: báo cáo PDF, bốn file `.sql`, thư mục `ung_dung` **trừ** thư mục `.venv` và các thư mục `__pycache__`
(người chấm tự cài lại bằng `requirements.txt`).
