"""Đơn hàng: danh sách, mở đơn, gọi món, áp khuyến mãi, thanh toán, hủy.

Các thao tác ở đây kích hoạt trigger của Phần 2, nên rất hợp để demo trigger:
gọi món tạm ngưng, sửa đơn đã thanh toán, mở đơn trên bàn có khách... đều bị chặn
và hiện đúng câu thông báo do trigger trả về.
"""
import re

from flask import Blueprint, abort, flash, redirect, render_template, request, url_for

from app.controllers import can_dang_nhap, so_nguyen
from app.db import LoiCSDL
from app.models import don_hang

bp = Blueprint("don_hang", __name__, url_prefix="/don-hang")
MA_DON = re.compile(r"^ORD\d{5}$")


def _kiem_tra_ma(ma):
    if not MA_DON.match(ma):
        abort(404)


@bp.route("/")
@can_dang_nhap
def danh_sach():
    bo_loc = {
        "trang_thai": request.args.get("trang_thai", ""),
        "loai": request.args.get("loai", ""),
        "tu_ngay": request.args.get("tu_ngay", ""),
        "den_ngay": request.args.get("den_ngay", ""),
        "sap_xep": request.args.get("sap_xep", "thoigian"),
        "chieu": request.args.get("chieu", "DESC").upper(),
    }
    if bo_loc["trang_thai"] not in ("",) + don_hang.TRANG_THAI:
        bo_loc["trang_thai"] = ""
    if bo_loc["loai"] not in ("",) + don_hang.LOAI_DON:
        bo_loc["loai"] = ""
    for k in ("tu_ngay", "den_ngay"):
        if bo_loc[k] and not re.match(r"^\d{4}-\d{2}-\d{2}$", bo_loc[k]):
            bo_loc[k] = ""
    if bo_loc["sap_xep"] not in don_hang.COT_SAP_XEP:
        bo_loc["sap_xep"] = "thoigian"
    if bo_loc["chieu"] not in ("ASC", "DESC"):
        bo_loc["chieu"] = "DESC"
    if bo_loc["tu_ngay"] and bo_loc["den_ngay"] and bo_loc["tu_ngay"] > bo_loc["den_ngay"]:
        flash("Ngày bắt đầu phải trước hoặc bằng ngày kết thúc.", "loi")
        bo_loc["den_ngay"] = ""

    ds = []
    try:
        ds = don_hang.danh_sach(**bo_loc)
    except LoiCSDL as e:
        flash(e.thong_bao, "loi")

    def link_sap_xep(cot):
        chieu = "ASC" if bo_loc["sap_xep"] == cot and bo_loc["chieu"] == "DESC" else "DESC"
        tham_so = {k: v for k, v in bo_loc.items() if v}
        tham_so.update(sap_xep=cot, chieu=chieu)
        return url_for("don_hang.danh_sach", **tham_so)

    return render_template("don_hang/danh_sach.html", ds=ds, bo_loc=bo_loc,
                           link_sap_xep=link_sap_xep, trang_thai=don_hang.TRANG_THAI)


@bp.route("/tao", methods=["GET", "POST"])
@can_dang_nhap
def tao():
    du_lieu = {"loai": "Dine-in", "ma_ban": None, "ma_khach": "", "ma_phuc_vu": ""}
    loi = {}
    if request.method == "POST":
        du_lieu = {
            "loai": request.form.get("loai", ""),
            "ma_ban": so_nguyen(request.form.get("ma_ban")),
            "ma_khach": request.form.get("ma_khach", ""),
            "ma_phuc_vu": request.form.get("ma_phuc_vu", ""),
        }
        if du_lieu["loai"] not in don_hang.LOAI_DON:
            loi["loai"] = "Hãy chọn loại đơn."
        elif du_lieu["loai"] == "Dine-in" and du_lieu["ma_ban"] is None:
            loi["ma_ban"] = "Đơn tại chỗ phải chọn bàn."
        if du_lieu["loai"] == "Takeaway":
            du_lieu["ma_ban"] = None
        if not loi:
            try:
                ma = don_hang.tao_don(du_lieu["loai"], du_lieu["ma_ban"],
                                      du_lieu["ma_khach"] or None, du_lieu["ma_phuc_vu"] or None)
                flash(f"Đã mở đơn {ma}. Hãy gọi món cho đơn.", "ok")
                return redirect(url_for("don_hang.chi_tiet", ma=ma))
            except LoiCSDL as e:
                loi["chung"] = e.thong_bao
    try:
        ban, khach, phuc_vu = don_hang.ds_ban(), don_hang.ds_khach(), don_hang.ds_phuc_vu()
    except LoiCSDL as e:
        flash(e.thong_bao, "loi")
        return redirect(url_for("don_hang.danh_sach"))
    return render_template("don_hang/tao.html", du_lieu=du_lieu, loi=loi,
                           ban=ban, khach=khach, phuc_vu=phuc_vu)


@bp.route("/<ma>")
@can_dang_nhap
def chi_tiet(ma):
    _kiem_tra_ma(ma)
    try:
        don = don_hang.chi_tiet(ma)
        if don is None:
            abort(404)
        mon = don_hang.ds_mon_goi()
        khuyen_mai = don_hang.ds_khuyen_mai()
        thu_ngan = don_hang.ds_thu_ngan()
    except LoiCSDL as e:
        flash(e.thong_bao, "loi")
        return redirect(url_for("don_hang.danh_sach"))
    return render_template("don_hang/chi_tiet.html", don=don, mon=mon,
                           khuyen_mai=khuyen_mai, thu_ngan=thu_ngan,
                           hinh_thuc=don_hang.HINH_THUC)


def _thuc_hien(ma, ham, thanh_cong):
    """Chạy một thao tác trên đơn; hiện thông báo thành công hoặc lỗi từ trigger."""
    _kiem_tra_ma(ma)
    try:
        ham()
        flash(thanh_cong, "ok")
    except LoiCSDL as e:
        flash(e.thong_bao, "loi")
    return redirect(url_for("don_hang.chi_tiet", ma=ma))


@bp.route("/<ma>/goi-mon", methods=["POST"])
@can_dang_nhap
def goi_mon(ma):
    ma_mon = so_nguyen(request.form.get("ma_mon"))
    so_luong = so_nguyen(request.form.get("so_luong"))
    ghi_chu = request.form.get("ghi_chu", "").strip()[:200]
    if ma_mon is None:
        flash("Hãy chọn món.", "loi")
        return redirect(url_for("don_hang.chi_tiet", ma=ma))
    if so_luong is None or not 1 <= so_luong <= 99:
        flash("Số lượng phải là số nguyên từ 1 đến 99.", "loi")
        return redirect(url_for("don_hang.chi_tiet", ma=ma))
    return _thuc_hien(ma, lambda: don_hang.them_mon(ma, ma_mon, so_luong, ghi_chu),
                      "Đã thêm món vào đơn. Tổng tiền được trigger tính lại.")


@bp.route("/<ma>/bo-mon/<int:so_dong>", methods=["POST"])
@can_dang_nhap
def bo_mon(ma, so_dong):
    return _thuc_hien(ma, lambda: don_hang.xoa_mon(ma, so_dong), f"Đã bỏ dòng món số {so_dong}.")


@bp.route("/<ma>/trang-thai", methods=["POST"])
@can_dang_nhap
def trang_thai(ma):
    moi = request.form.get("trang_thai", "")
    if moi not in ("Serving", "Cancelled"):
        flash("Thao tác không hợp lệ.", "loi")
        return redirect(url_for("don_hang.chi_tiet", ma=ma))
    thong_bao = "Đơn chuyển sang đang phục vụ." if moi == "Serving" else "Đã hủy đơn, bàn được trả lại."
    return _thuc_hien(ma, lambda: don_hang.doi_trang_thai(ma, moi), thong_bao)


@bp.route("/<ma>/khuyen-mai", methods=["POST"])
@can_dang_nhap
def khuyen_mai(ma):
    ma_km = so_nguyen(request.form.get("ma_km"))
    if ma_km is None:
        flash("Hãy chọn khuyến mãi.", "loi")
        return redirect(url_for("don_hang.chi_tiet", ma=ma))
    return _thuc_hien(ma, lambda: don_hang.ap_khuyen_mai(ma, ma_km), "Đã áp khuyến mãi.")


@bp.route("/<ma>/thanh-toan", methods=["POST"])
@can_dang_nhap
def thanh_toan(ma):
    hinh_thuc = request.form.get("hinh_thuc", "")
    thu_ngan = request.form.get("ma_thu_ngan", "")
    if hinh_thuc not in don_hang.HINH_THUC or not thu_ngan:
        flash("Hãy chọn hình thức thanh toán và thu ngân.", "loi")
        return redirect(url_for("don_hang.chi_tiet", ma=ma))
    return _thuc_hien(ma, lambda: don_hang.thanh_toan(ma, hinh_thuc, thu_ngan),
                      "Thanh toán thành công. Đơn đã hoàn tất, bàn được trả lại.")
