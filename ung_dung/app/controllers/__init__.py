"""Controller: nhận yêu cầu từ trình duyệt, kiểm tra dữ liệu nhập, gọi Model, chọn View."""
from functools import wraps

from flask import flash, redirect, request, url_for

from app import db


def can_dang_nhap(ham):
    """Chặn các trang cần đăng nhập: chưa đăng nhập thì chuyển về trang đăng nhập."""
    @wraps(ham)
    def boc(*args, **kwargs):
        if db.phien_hien_tai() is None:
            flash("Vui lòng đăng nhập bằng tài khoản sManager.", "info")
            return redirect(url_for("auth.dang_nhap", next=request.full_path))
        return ham(*args, **kwargs)
    return boc


def so_nguyen(gia_tri):
    """Đổi chuỗi người dùng nhập ('32.000', '32,000đ', ' 32000 ') thành int; sai thì None."""
    if gia_tri is None:
        return None
    sach = str(gia_tri).strip().lower().replace("đ", "").replace(".", "").replace(",", "").replace(" ", "")
    if sach.lstrip("-").isdigit():
        return int(sach)
    return None
