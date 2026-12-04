"""Model đơn hàng: ORDER_TICKET, ORDER_LINE, APPLIES_PROMO, INVOICE và các bảng tra cứu.

Các luật nghiệp vụ (món tạm ngưng, đơn đã đóng, bàn đang có khách, khuyến mãi hết hạn,
tính tổng tiền, tính tiền phải trả, điểm tích lũy) đều do TRIGGER ở Phần 2 thực hiện.
Model chỉ ghi dữ liệu; trigger tự kiểm tra và tự tính.
"""
from app.db import giao_dich, mot_dong, thuc_thi, truy_van

# khóa sắp xếp nhận từ giao diện -> biểu thức SQL (chỉ nhận các khóa có trong danh sách này)
COT_SAP_XEP = {
    "thoigian": "o.OrderTime",
    "ma": "o.OrderID",
    "tien": "o.SubTotal",
}
TRANG_THAI = ("Pending", "Serving", "Completed", "Cancelled")
LOAI_DON = ("Dine-in", "Takeaway")
HINH_THUC = ("Cash", "QR", "Card")


def danh_sach(trang_thai="", loai="", tu_ngay="", den_ngay="", sap_xep="thoigian", chieu="DESC"):
    dieu_kien, tham_so = [], []
    if trang_thai:
        dieu_kien.append("o.OrderStatus = %s")
        tham_so.append(trang_thai)
    if loai:
        dieu_kien.append("o.OrderType = %s")
        tham_so.append(loai)
    if tu_ngay:
        dieu_kien.append("o.OrderTime >= %s")
        tham_so.append(tu_ngay)
    if den_ngay:
        dieu_kien.append("o.OrderTime < DATE_ADD(%s, INTERVAL 1 DAY)")
        tham_so.append(den_ngay)
    where = ("WHERE " + " AND ".join(dieu_kien)) if dieu_kien else ""
    order = f"{COT_SAP_XEP.get(sap_xep, 'o.OrderTime')} {'ASC' if chieu == 'ASC' else 'DESC'}"

    return truy_van(
        f"""SELECT o.OrderID, o.OrderTime, o.OrderType, o.OrderStatus, o.SubTotal, o.TableID,
                   z.ZoneName, cu.CustomerName,
                   CONCAT(e.LastName, ' ', e.FirstName) AS WaiterName,
                   i.FinalAmount,
                   (SELECT COUNT(*) FROM ORDER_LINE ol WHERE ol.OrderID = o.OrderID) AS SoDong
            FROM ORDER_TICKET o
            LEFT JOIN DINING_TABLE t ON t.TableID = o.TableID
            LEFT JOIN ZONE z         ON z.ZoneID = t.ZoneID
            LEFT JOIN CUSTOMER cu    ON cu.CustomerID = o.CustomerID
            LEFT JOIN EMPLOYEE e     ON e.EmpID = o.WaiterID
            LEFT JOIN INVOICE i      ON i.OrderID = o.OrderID
            {where}
            ORDER BY {order}, o.OrderID DESC""",
        tham_so,
    )


def chi_tiet(ma_don):
    don = mot_dong(
        """SELECT o.*, t.Capacity, t.TableStatus, z.ZoneName,
                  cu.CustomerName, cu.Phone, cu.Tier, cu.TotalPoints,
                  CONCAT(e.LastName, ' ', e.FirstName) AS WaiterName
           FROM ORDER_TICKET o
           LEFT JOIN DINING_TABLE t ON t.TableID = o.TableID
           LEFT JOIN ZONE z         ON z.ZoneID = t.ZoneID
           LEFT JOIN CUSTOMER cu    ON cu.CustomerID = o.CustomerID
           LEFT JOIN EMPLOYEE e     ON e.EmpID = o.WaiterID
           WHERE o.OrderID = %s""",
        (ma_don,),
    )
    if don is None:
        return None
    don["dong"] = truy_van(
        """SELECT ol.LineNo, ol.Quantity, ol.UnitPrice, ol.LineTotal, ol.Note,
                  m.ItemID, m.ItemName, m.UnitPrice AS GiaHienTai
           FROM ORDER_LINE ol
           JOIN MENU_ITEM m ON m.ItemID = ol.ItemID
           WHERE ol.OrderID = %s
           ORDER BY ol.LineNo""",
        (ma_don,),
    )
    don["khuyen_mai"] = truy_van(
        """SELECT p.PromoID, p.PromoName, p.DiscountPercent, a.DiscountAmount
           FROM APPLIES_PROMO a
           JOIN PROMOTION p ON p.PromoID = a.PromoID
           WHERE a.OrderID = %s""",
        (ma_don,),
    )
    don["tong_giam"] = sum(km["DiscountAmount"] for km in don["khuyen_mai"])
    don["hoa_don"] = mot_dong(
        """SELECT i.InvoiceID, i.PaymentTime, i.PaymentMethod, i.FinalAmount,
                  CONCAT(e.LastName, ' ', e.FirstName) AS CashierName
           FROM INVOICE i
           JOIN EMPLOYEE e ON e.EmpID = i.CashierID
           WHERE i.OrderID = %s""",
        (ma_don,),
    )
    return don


def tao_don(loai, ma_ban, ma_khach, ma_phuc_vu):
    """Thêm đơn mới; mã ORDxxxxx do trigger sinh. Trả về mã đơn vừa tạo."""
    with giao_dich():
        thuc_thi(
            """INSERT INTO ORDER_TICKET (OrderType, OrderStatus, CustomerID, TableID, WaiterID)
               VALUES (%s, 'Pending', %s, %s, %s)""",
            (loai, ma_khach, ma_ban, ma_phuc_vu),
        )
        # Dòng bộ đếm vẫn đang bị khóa bởi giao dịch này nên đọc ra đúng mã vừa cấp
        ma = mot_dong(
            """SELECT CONCAT(Prefix, LPAD(LastNo, NumWidth, '0')) AS ma
               FROM ID_SEQUENCE WHERE SeqName = 'ORDER_TICKET'"""
        )["ma"]
    return ma


def them_mon(ma_don, ma_mon, so_luong, ghi_chu):
    # LineNo = 0 và UnitPrice = 0: để trigger tự điền số dòng và giá lúc gọi
    thuc_thi(
        """INSERT INTO ORDER_LINE (OrderID, LineNo, Quantity, UnitPrice, Note, ItemID)
           VALUES (%s, 0, %s, 0, %s, %s)""",
        (ma_don, so_luong, ghi_chu or None, ma_mon),
    )


def xoa_mon(ma_don, so_dong):
    return thuc_thi("DELETE FROM ORDER_LINE WHERE OrderID = %s AND LineNo = %s", (ma_don, so_dong))


def doi_trang_thai(ma_don, trang_thai):
    return thuc_thi("UPDATE ORDER_TICKET SET OrderStatus = %s WHERE OrderID = %s", (trang_thai, ma_don))


def ap_khuyen_mai(ma_don, ma_km):
    thuc_thi("INSERT INTO APPLIES_PROMO (OrderID, PromoID) VALUES (%s, %s)", (ma_don, ma_km))


def thanh_toan(ma_don, hinh_thuc, ma_thu_ngan):
    thuc_thi(
        "INSERT INTO INVOICE (PaymentMethod, OrderID, CashierID) VALUES (%s, %s, %s)",
        (hinh_thuc, ma_don, ma_thu_ngan),
    )


# ---------------------------------------------------------------------------
# Dữ liệu cho các ô chọn
# ---------------------------------------------------------------------------
def ds_ban():
    return truy_van(
        """SELECT t.TableID, t.Capacity, t.TableStatus, z.ZoneName
           FROM DINING_TABLE t JOIN ZONE z ON z.ZoneID = t.ZoneID
           ORDER BY t.TableID"""
    )


def ds_khach():
    return truy_van("SELECT CustomerID, CustomerName, Phone, Tier FROM CUSTOMER ORDER BY CustomerName")


def ds_phuc_vu():
    return truy_van(
        """SELECT e.EmpID, CONCAT(e.LastName, ' ', e.FirstName) AS HoTen, w.AssignedArea
           FROM WAITER w JOIN EMPLOYEE e ON e.EmpID = w.EmpID
           ORDER BY e.EmpID"""
    )


def ds_thu_ngan():
    return truy_van(
        """SELECT e.EmpID, CONCAT(e.LastName, ' ', e.FirstName) AS HoTen, c.CounterNo
           FROM CASHIER c JOIN EMPLOYEE e ON e.EmpID = c.EmpID
           ORDER BY e.EmpID"""
    )


def ds_mon_goi():
    """Tất cả món (kể cả tạm ngưng: chọn món tạm ngưng sẽ bị trigger chặn và báo lỗi)."""
    return truy_van(
        """SELECT m.ItemID, m.ItemName, m.UnitPrice, m.Status, c.CategoryName
           FROM MENU_ITEM m JOIN CATEGORY c ON c.CategoryID = m.CategoryID
           ORDER BY c.CategoryName, m.ItemName"""
    )


def ds_khuyen_mai():
    return truy_van(
        """SELECT PromoID, PromoName, DiscountPercent, MinOrderValue, StartDate, EndDate
           FROM PROMOTION ORDER BY StartDate DESC"""
    )
