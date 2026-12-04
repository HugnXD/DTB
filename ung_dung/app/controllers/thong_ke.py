"""Thống kê doanh thu: gọi hàm fn_DoanhThuThang và 2 thủ tục (yêu cầu 6.3 "Gọi hàm/thủ tục")."""
import re
from datetime import date, timedelta

from flask import Blueprint, flash, render_template, request

from app.controllers import can_dang_nhap, so_nguyen
from app.db import LoiCSDL
from app.models import thong_ke

bp = Blueprint("thong_ke", __name__, url_prefix="/thong-ke")


def _thang_truoc(nam, thang):
    return (nam - 1, 12) if thang == 1 else (nam, thang - 1)


@bp.route("/")
@can_dang_nhap
def tong_quan():
    hom_nay = date.today()
    nam = so_nguyen(request.args.get("nam")) or hom_nay.year
    thang = so_nguyen(request.args.get("thang")) or hom_nay.month

    dau_thang_truoc = (hom_nay.replace(day=1) - timedelta(days=1)).replace(day=1)
    tu_ngay = request.args.get("tu_ngay") or dau_thang_truoc.isoformat()
    den_ngay = request.args.get("den_ngay") or hom_nay.isoformat()
    for gia_tri in (tu_ngay, den_ngay):
        if not re.match(r"^\d{4}-\d{2}-\d{2}$", gia_tri):
            tu_ngay, den_ngay = dau_thang_truoc.isoformat(), hom_nay.isoformat()
    toi_thieu = so_nguyen(request.args.get("toi_thieu"))
    if toi_thieu is None:
        toi_thieu = 1

    kq = {"doanh_thu": None, "doanh_thu_truoc": None, "theo_ngay": [], "ban_chay": []}
    try:
        kq["doanh_thu"] = thong_ke.doanh_thu_thang(nam, thang)
        kq["theo_ngay"] = thong_ke.doanh_thu_theo_ngay(nam, thang)
        kq["doanh_thu_truoc"] = thong_ke.doanh_thu_thang(*_thang_truoc(nam, thang))
    except LoiCSDL as e:
        flash(f"Doanh thu tháng: {e.thong_bao}", "loi")
    try:
        kq["ban_chay"] = thong_ke.mon_ban_chay(tu_ngay, den_ngay, toi_thieu)
    except LoiCSDL as e:
        flash(f"Món bán chạy: {e.thong_bao}", "loi")

    so_hoa_don = sum(d["SoHoaDon"] for d in kq["theo_ngay"])
    tong_giam = sum(d["GiamGia"] for d in kq["theo_ngay"])
    cao_nhat = max((d["DoanhThu"] for d in kq["theo_ngay"]), default=0)
    return render_template(
        "thong_ke/tong_quan.html", kq=kq, nam=nam, thang=thang,
        tu_ngay=tu_ngay, den_ngay=den_ngay, toi_thieu=toi_thieu,
        so_hoa_don=so_hoa_don, tong_giam=tong_giam, cao_nhat=cao_nhat,
        thang_truoc=_thang_truoc(nam, thang),
    )
