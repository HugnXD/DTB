"""Tầng truy cập CSDL dùng chung cho mọi Model.

Đăng nhập: ứng dụng thử mở kết nối MySQL bằng chính tài khoản người dùng nhập
(sManager). Kết nối được nghĩa là đăng nhập thành công. Tài khoản được giữ trong
bộ nhớ của máy chủ ứng dụng; cookie trình duyệt chỉ giữ một mã phiên ngẫu nhiên.

Mỗi yêu cầu (request) mở một kết nối riêng và đóng lại khi xử lý xong.
Mọi lỗi MySQL được đổi thành LoiCSDL kèm câu tiếng Việt dễ hiểu.
"""
import re
import secrets
import threading
from contextlib import contextmanager

import pymysql
from flask import current_app, g, session

_PHIEN = {}                 # mã phiên -> {"ten", "mat_khau", "tai_khoan"}
_KHOA = threading.Lock()


class LoiCSDL(Exception):
    """Lỗi từ MySQL, đã được dịch sang câu tiếng Việt để hiện cho người dùng."""

    def __init__(self, thong_bao, ma_loi=None):
        super().__init__(thong_bao)
        self.thong_bao = thong_bao
        self.ma_loi = ma_loi

    def __str__(self):
        return self.thong_bao


# Tên ràng buộc CHECK (trong file 01) -> câu giải thích
_THONG_BAO_CHECK = {
    "chk_order_table": "Đơn tại chỗ phải chọn bàn; đơn mang đi thì không chọn bàn.",
    "chk_order_type": "Loại đơn chỉ được là tại chỗ hoặc mang đi.",
    "chk_order_status": "Trạng thái đơn không hợp lệ.",
    "chk_line_qty": "Số lượng phải lớn hơn 0.",
    "chk_line_price": "Giá món phải lớn hơn 0.",
    "chk_item_price": "Giá món phải lớn hơn 0.",
    "chk_item_status": "Trạng thái món chỉ được là đang bán hoặc tạm ngưng.",
    "chk_invoice_method": "Hình thức thanh toán không hợp lệ.",
    "chk_invoice_amount": "Số tiền thanh toán không hợp lệ.",
}

# Tên khóa UNIQUE / PRIMARY -> câu giải thích
_THONG_BAO_TRUNG = {
    "uq_menu_item_name": "Tên món đã tồn tại.",
    "uq_invoice_order": "Đơn này đã có hóa đơn.",
    "APPLIES_PROMO.PRIMARY": "Khuyến mãi này đã được áp cho đơn.",
    "uq_customer_phone": "Số điện thoại khách đã tồn tại.",
}


def dich_loi(loi):
    """Đổi lỗi của PyMySQL thành LoiCSDL có câu tiếng Việt."""
    ma = loi.args[0] if loi.args else None
    goc = loi.args[1] if len(loi.args) > 1 else str(loi)
    cfg = current_app.config

    if ma == 1644:                      # SIGNAL SQLSTATE '45000' trong thủ tục / trigger
        tb = goc
    elif ma == 1045:
        tb = "Sai tên đăng nhập hoặc mật khẩu."
    elif ma in (2002, 2003, 2013):
        tb = (f"Không kết nối được MySQL ở {cfg['DB_HOST']}:{cfg['DB_PORT']}. "
              "Hãy kiểm tra dịch vụ MySQL đang chạy.")
    elif ma == 1049:
        tb = f"Không tìm thấy CSDL {cfg['DB_NAME']}. Hãy chạy file 01 và 02 bằng tài khoản root."
    elif ma in (1146, 1305):
        tb = "CSDL thiếu bảng, hàm hoặc thủ tục. Hãy chạy lại file 01 rồi 02 bằng tài khoản root."
    elif ma in (1044, 1142, 1143, 1227, 1370):
        tb = "Tài khoản đang dùng không có quyền thực hiện thao tác này."
    elif ma == 3819:
        tim = re.search(r"'([^']+)'", goc)
        ten = tim.group(1) if tim else ""
        tb = _THONG_BAO_CHECK.get(ten, f"Dữ liệu vi phạm ràng buộc {ten}.")
    elif ma == 1062:
        tim = re.search(r"for key '([^']+)'", goc)
        khoa = tim.group(1) if tim else ""
        tb = (_THONG_BAO_TRUNG.get(khoa) or _THONG_BAO_TRUNG.get(khoa.split(".")[-1])
              or "Dữ liệu bị trùng với một dòng đã có.")
    elif ma == 1451:
        tb = "Không thể xóa vì dữ liệu này đang được dùng ở nơi khác."
    elif ma == 1452:
        tb = "Giá trị được chọn không tồn tại (ví dụ mã bàn, mã khách, mã nhân viên)."
    elif ma == 1048:
        tb = "Thiếu dữ liệu bắt buộc."
    elif ma in (1264, 1265, 1292, 1366, 1406):
        tb = "Giá trị nhập không đúng định dạng hoặc vượt giới hạn cho phép."
    else:
        tb = f"MySQL báo lỗi: {goc}"
    return LoiCSDL(tb, ma)


def _ket_noi(ten, mat_khau):
    cfg = current_app.config
    return pymysql.connect(
        host=cfg["DB_HOST"],
        port=cfg["DB_PORT"],
        user=ten,
        password=mat_khau,
        database=cfg["DB_NAME"],
        charset="utf8mb4",
        autocommit=True,
        cursorclass=pymysql.cursors.DictCursor,
        connect_timeout=5,
    )


# ---------------------------------------------------------------------------
# Đăng nhập / đăng xuất
# ---------------------------------------------------------------------------
def dang_nhap(ten, mat_khau):
    """Thử kết nối MySQL; thành công thì ghi nhớ phiên và trả về tài khoản thật (CURRENT_USER)."""
    try:
        ket_noi = _ket_noi(ten, mat_khau)
        try:
            with ket_noi.cursor() as cur:
                cur.execute("SELECT CURRENT_USER() AS tai_khoan")
                tai_khoan = cur.fetchone()["tai_khoan"]
        finally:
            ket_noi.close()
    except pymysql.MySQLError as loi:
        raise dich_loi(loi) from None

    ma_phien = secrets.token_urlsafe(32)
    with _KHOA:
        _PHIEN[ma_phien] = {"ten": ten, "mat_khau": mat_khau, "tai_khoan": tai_khoan}
    session.clear()
    session["ma_phien"] = ma_phien
    return tai_khoan


def dang_xuat():
    ma_phien = session.pop("ma_phien", None)
    if ma_phien:
        with _KHOA:
            _PHIEN.pop(ma_phien, None)
    session.clear()


def phien_hien_tai():
    ma_phien = session.get("ma_phien")
    return _PHIEN.get(ma_phien) if ma_phien else None


# ---------------------------------------------------------------------------
# Kết nối theo từng yêu cầu
# ---------------------------------------------------------------------------
def lay_ket_noi():
    if "ket_noi" not in g:
        phien = phien_hien_tai()
        if phien is None:
            raise LoiCSDL("Phiên đăng nhập đã hết, hãy đăng nhập lại.")
        try:
            g.ket_noi = _ket_noi(phien["ten"], phien["mat_khau"])
        except pymysql.MySQLError as loi:
            raise dich_loi(loi) from None
    return g.ket_noi


def dong_ket_noi(_loi=None):
    ket_noi = g.pop("ket_noi", None)
    if ket_noi is not None:
        try:
            ket_noi.close()
        except Exception:
            pass


def _chay(sql, tham_so, kieu):
    ket_noi = lay_ket_noi()
    try:
        with ket_noi.cursor() as cur:
            cur.execute(sql, tham_so)
            if kieu == "tat_ca":
                ket_qua = list(cur.fetchall())
            elif kieu == "mot":
                ket_qua = cur.fetchone()
            else:
                ket_qua = cur.rowcount
            while cur.nextset():        # CALL trả thêm một gói trạng thái: đọc bỏ
                pass
            return ket_qua
    except pymysql.MySQLError as loi:
        raise dich_loi(loi) from None


def truy_van(sql, tham_so=None):
    """Chạy câu SELECT hoặc CALL có bảng kết quả; trả về danh sách dict."""
    return _chay(sql, tham_so, "tat_ca")


def mot_dong(sql, tham_so=None):
    """Trả về dòng đầu tiên (dict) hoặc None."""
    return _chay(sql, tham_so, "mot")


def thuc_thi(sql, tham_so=None):
    """Chạy INSERT / UPDATE / DELETE / CALL không có bảng kết quả; trả về số dòng bị ảnh hưởng."""
    return _chay(sql, tham_so, "so_dong")


@contextmanager
def giao_dich():
    """Gom nhiều câu lệnh thành một giao dịch: lỗi ở đâu thì hủy hết."""
    ket_noi = lay_ket_noi()
    ket_noi.begin()
    try:
        yield
        ket_noi.commit()
    except Exception:
        ket_noi.rollback()
        raise
