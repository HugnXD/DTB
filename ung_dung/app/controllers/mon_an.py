"""Quản lý món ăn: danh sách (lọc, sắp xếp), xem chi tiết, thêm, sửa, xóa (yêu cầu 6.3)."""
from flask import Blueprint, abort, flash, redirect, render_template, request, url_for

from app.controllers import can_dang_nhap, so_nguyen
from app.db import LoiCSDL
from app.models import mon_an

bp = Blueprint("mon_an", __name__, url_prefix="/mon-an")


@bp.route("/")
@can_dang_nhap
def danh_sach():
    bo_loc = {
        "q": request.args.get("q", "").strip()[:100],
        "danh_muc": so_nguyen(request.args.get("danh_muc")),
        "trang_thai": request.args.get("trang_thai", ""),
        "sap_xep": request.args.get("sap_xep", "ma"),
        "chieu": request.args.get("chieu", "ASC").upper(),
    }
    if bo_loc["trang_thai"] not in ("", "Available", "Unavailable"):
        bo_loc["trang_thai"] = ""
    if bo_loc["sap_xep"] not in mon_an.COT_SAP_XEP:
        bo_loc["sap_xep"] = "ma"
    if bo_loc["chieu"] not in ("ASC", "DESC"):
        bo_loc["chieu"] = "ASC"

    ds, nhom = [], []
    try:
        nhom = mon_an.danh_muc_theo_nhom()
        ds = mon_an.danh_sach(bo_loc["q"], bo_loc["danh_muc"], bo_loc["trang_thai"],
                              bo_loc["sap_xep"], bo_loc["chieu"])
    except LoiCSDL as e:
        flash(e.thong_bao, "loi")

    def link_sap_xep(cot):
        """Bấm lần nữa vào cùng cột thì đảo chiều."""
        chieu = "DESC" if bo_loc["sap_xep"] == cot and bo_loc["chieu"] == "ASC" else "ASC"
        tham_so = {k: v for k, v in bo_loc.items() if v not in ("", None)}
        tham_so.update(sap_xep=cot, chieu=chieu)
        return url_for("mon_an.danh_sach", **tham_so)

    cau_goi = "CALL sp_DanhSachMon('{}', {}, {}, '{}', '{}')".format(
        bo_loc["q"], bo_loc["danh_muc"] if bo_loc["danh_muc"] else "NULL",
        f"'{bo_loc['trang_thai']}'" if bo_loc["trang_thai"] else "NULL",
        bo_loc["sap_xep"], bo_loc["chieu"])
    return render_template("mon_an/danh_sach.html", ds=ds, nhom=nhom, bo_loc=bo_loc,
                           link_sap_xep=link_sap_xep, cau_goi=cau_goi)


@bp.route("/<int:ma>")
@can_dang_nhap
def chi_tiet(ma):
    try:
        mon = mon_an.chi_tiet(ma)
    except LoiCSDL as e:
        flash(e.thong_bao, "loi")
        return redirect(url_for("mon_an.danh_sach"))
    if mon is None:
        abort(404)
    return render_template("mon_an/chi_tiet.html", mon=mon)


def _doc_form():
    """Đọc và kiểm tra form món ở phía ứng dụng. Trả về (dữ liệu, lỗi theo từng ô)."""
    du_lieu = {
        "ten": request.form.get("ten", "").strip(),
        "don_gia_chu": request.form.get("don_gia", "").strip(),
        "ma_danh_muc": so_nguyen(request.form.get("ma_danh_muc")),
        "trang_thai": request.form.get("trang_thai", "Available"),
        "nhan": request.form.get("nhan", "").strip(),
    }
    du_lieu["don_gia"] = so_nguyen(du_lieu["don_gia_chu"])
    loi = {}
    if not du_lieu["ten"]:
        loi["ten"] = "Hãy nhập tên món."
    elif len(du_lieu["ten"]) > 100:
        loi["ten"] = "Tên món dài tối đa 100 ký tự."
    if du_lieu["don_gia"] is None:
        loi["don_gia"] = "Đơn giá phải là số nguyên, ví dụ 35000."
    elif du_lieu["don_gia"] <= 0:
        loi["don_gia"] = "Đơn giá phải lớn hơn 0."
    elif du_lieu["don_gia"] > 5_000_000:
        loi["don_gia"] = "Đơn giá không vượt quá 5.000.000đ."
    elif du_lieu["don_gia"] % 1000:
        loi["don_gia"] = "Đơn giá phải là bội số của 1.000đ."
    if du_lieu["ma_danh_muc"] is None:
        loi["ma_danh_muc"] = "Hãy chọn danh mục."
    if du_lieu["trang_thai"] not in ("Available", "Unavailable"):
        loi["trang_thai"] = "Trạng thái không hợp lệ."
    nhan_qua_dai = [n.strip() for n in du_lieu["nhan"].split(",") if len(n.strip()) > 30]
    if nhan_qua_dai:
        loi["nhan"] = f"Nhãn \"{nhan_qua_dai[0][:20]}…\" dài quá 30 ký tự."
    return du_lieu, loi


@bp.route("/them", methods=["GET", "POST"])
@can_dang_nhap
def them():
    du_lieu = {"ten": "", "don_gia_chu": "", "ma_danh_muc": None, "trang_thai": "Available", "nhan": ""}
    loi, loi_csdl = {}, None
    if request.method == "POST":
        du_lieu, loi = _doc_form()
        if not loi:
            try:
                ma = mon_an.them(du_lieu["ten"], du_lieu["don_gia"], du_lieu["ma_danh_muc"],
                                 du_lieu["trang_thai"], du_lieu["nhan"])
                flash(f"Đã thêm món \"{du_lieu['ten']}\" (mã {ma}).", "ok")
                return redirect(url_for("mon_an.chi_tiet", ma=ma))
            except LoiCSDL as e:
                loi_csdl = e
    try:
        nhom = mon_an.danh_muc_theo_nhom()
    except LoiCSDL as e:
        nhom, loi_csdl = [], e
    return render_template("mon_an/form.html", che_do="them", du_lieu=du_lieu, loi=loi,
                           loi_csdl=loi_csdl, nhom=nhom)


@bp.route("/<int:ma>/sua", methods=["GET", "POST"])
@can_dang_nhap
def sua(ma):
    loi, loi_csdl = {}, None
    try:
        mon = mon_an.chi_tiet(ma)
        nhom = mon_an.danh_muc_theo_nhom()
    except LoiCSDL as e:
        flash(e.thong_bao, "loi")
        return redirect(url_for("mon_an.danh_sach"))
    if mon is None:
        abort(404)

    if request.method == "POST":
        du_lieu, loi = _doc_form()
        if not loi:
            try:
                mon_an.cap_nhat(ma, du_lieu["ten"], du_lieu["don_gia"], du_lieu["ma_danh_muc"],
                                du_lieu["trang_thai"], du_lieu["nhan"])
                flash("Đã lưu thay đổi.", "ok")
                return redirect(url_for("mon_an.chi_tiet", ma=ma))
            except LoiCSDL as e:
                loi_csdl = e
    else:
        du_lieu = {"ten": mon["ItemName"], "don_gia_chu": str(int(mon["UnitPrice"])),
                   "ma_danh_muc": mon["CategoryID"], "trang_thai": mon["Status"],
                   "nhan": ", ".join(mon["nhan"])}
    return render_template("mon_an/form.html", che_do="sua", ma=ma, du_lieu=du_lieu, loi=loi,
                           loi_csdl=loi_csdl, nhom=nhom)


@bp.route("/<int:ma>/xoa", methods=["POST"])
@can_dang_nhap
def xoa(ma):
    ten = request.form.get("ten", f"mã {ma}")
    try:
        mon_an.xoa(ma)
        flash(f"Đã xóa món \"{ten}\".", "ok")
        return redirect(url_for("mon_an.danh_sach"))
    except LoiCSDL as e:
        flash(f"Không xóa được \"{ten}\": {e.thong_bao}", "loi")
        quay_lai = request.form.get("quay_lai", "")
        if quay_lai.startswith("/") and not quay_lai.startswith("//"):
            return redirect(quay_lai)
        return redirect(url_for("mon_an.chi_tiet", ma=ma))
