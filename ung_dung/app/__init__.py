"""Khởi tạo ứng dụng Flask theo mô hình MVC.

    app/models/       Model      : làm việc với CSDL (gọi bảng, hàm, thủ tục)
    app/templates/    View       : giao diện HTML
    app/controllers/  Controller : nhận yêu cầu, kiểm tra dữ liệu, gọi Model, chọn View
"""
from datetime import date, datetime
from decimal import Decimal

from flask import Flask, redirect, url_for

from config import Config
from app import db

NHAN = {
    # trạng thái món
    "Available": "Đang bán",
    "Unavailable": "Tạm ngưng",
    # trạng thái đơn
    "Pending": "Chờ phục vụ",
    "Serving": "Đang phục vụ",
    "Completed": "Đã thanh toán",
    "Cancelled": "Đã hủy",
    # loại đơn
    "Dine-in": "Tại chỗ",
    "Takeaway": "Mang đi",
    # hình thức thanh toán
    "Cash": "Tiền mặt",
    "QR": "Chuyển khoản QR",
    "Card": "Thẻ",
    # trạng thái bàn
    "Empty": "Trống",
    "Occupied": "Có khách",
    "Reserved": "Đặt trước",
}


def _tien(gia_tri):
    if gia_tri is None or gia_tri == "":
        return "—"
    so = int(Decimal(gia_tri))
    return f"{so:,}".replace(",", ".") + "đ"


def _so(gia_tri):
    if gia_tri is None:
        return "—"
    # Kiểu Việt Nam: dấu chấm ngăn nghìn, dấu phẩy thập phân (12.500 ; 0,15)
    phan_nguyen, _, phan_le = f"{Decimal(gia_tri).normalize():f}".partition(".")
    phan_nguyen = f"{int(phan_nguyen):,}".replace(",", ".")
    return phan_nguyen + ("," + phan_le if phan_le else "")


def _ngay_gio(gia_tri):
    if isinstance(gia_tri, datetime):
        return gia_tri.strftime("%d/%m/%Y %H:%M")
    if isinstance(gia_tri, date):
        return gia_tri.strftime("%d/%m/%Y")
    return gia_tri or "—"


def create_app():
    app = Flask(__name__)
    app.config.from_object(Config)
    app.teardown_appcontext(db.dong_ket_noi)

    app.add_template_filter(_tien, "tien")
    app.add_template_filter(_so, "so")
    app.add_template_filter(_ngay_gio, "ngay_gio")
    app.add_template_filter(lambda k: NHAN.get(k, k), "nhan")

    from app.controllers.auth import bp as auth_bp
    from app.controllers.don_hang import bp as don_hang_bp
    from app.controllers.mon_an import bp as mon_an_bp
    from app.controllers.thong_ke import bp as thong_ke_bp

    app.register_blueprint(auth_bp)
    app.register_blueprint(mon_an_bp)
    app.register_blueprint(don_hang_bp)
    app.register_blueprint(thong_ke_bp)

    @app.context_processor
    def _bien_chung():
        return {"phien": db.phien_hien_tai()}

    @app.route("/")
    def trang_chu():
        return redirect(url_for("mon_an.danh_sach"))

    return app
