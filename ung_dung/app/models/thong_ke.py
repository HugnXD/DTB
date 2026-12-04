"""Model thống kê: chỉ gọi hàm và thủ tục của Phần 2."""
from app.db import mot_dong, truy_van


def doanh_thu_thang(nam, thang):
    """Hàm fn_DoanhThuThang: tổng tiền khách đã trả trong tháng."""
    return mot_dong("SELECT fn_DoanhThuThang(%s, %s) AS DoanhThu", (nam, thang))["DoanhThu"]


def doanh_thu_theo_ngay(nam, thang):
    """Thủ tục sp_DoanhThuTheoNgay: doanh thu từng ngày trong tháng."""
    return truy_van("CALL sp_DoanhThuTheoNgay(%s, %s)", (nam, thang))


def mon_ban_chay(tu_ngay, den_ngay, so_luong_toi_thieu):
    """Thủ tục sp_ThongKeMonBanChay: món bán từ N phần trở lên trong khoảng ngày."""
    return truy_van(
        "CALL sp_ThongKeMonBanChay(%s, %s, %s)",
        (tu_ngay, den_ngay, so_luong_toi_thieu),
    )
