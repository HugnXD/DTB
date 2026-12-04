"""Đăng nhập / đăng xuất bằng tài khoản MySQL sManager (yêu cầu 6.3)."""
from flask import Blueprint, flash, redirect, render_template, request, url_for

from app import db

bp = Blueprint("auth", __name__)


@bp.route("/dang-nhap", methods=["GET", "POST"])
def dang_nhap():
    if db.phien_hien_tai() is not None:
        return redirect(url_for("mon_an.danh_sach"))

    ten = request.form.get("ten", "sManager").strip()
    loi = None
    if request.method == "POST":
        mat_khau = request.form.get("mat_khau", "")
        if not ten or not mat_khau:
            loi = "Hãy nhập đủ tên đăng nhập và mật khẩu."
        else:
            try:
                tai_khoan = db.dang_nhap(ten, mat_khau)
                flash(f"Đăng nhập thành công với tài khoản MySQL {tai_khoan}.", "ok")
                tiep = request.args.get("next", "")
                # chỉ cho quay lại trang nội bộ, tránh chuyển hướng sang trang lạ
                if not tiep.startswith("/") or tiep.startswith("//"):
                    tiep = url_for("mon_an.danh_sach")
                return redirect(tiep)
            except db.LoiCSDL as e:
                loi = e.thong_bao
    return render_template("dang_nhap.html", ten=ten, loi=loi)


@bp.route("/dang-xuat", methods=["POST"])
def dang_xuat():
    db.dang_xuat()
    flash("Đã đăng xuất.", "info")
    return redirect(url_for("auth.dang_nhap"))
