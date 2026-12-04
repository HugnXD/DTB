"""Model món ăn: bảng MENU_ITEM, CATEGORY, MENU_ITEM_TAG, REQUIRES_INGREDIENT, INGREDIENT.

Thêm / sửa / xóa / lấy danh sách đều gọi thủ tục ở Phần 2, nên mọi luật kiểm tra
dữ liệu nằm một chỗ trong CSDL và ứng dụng chỉ việc hiện thông báo lỗi trả về.
"""
from app.db import mot_dong, thuc_thi, truy_van

COT_SAP_XEP = ("ma", "ten", "gia", "danhmuc", "daban")


def danh_sach(tu_khoa="", ma_danh_muc=None, trang_thai="", sap_xep="ma", chieu="ASC"):
    """Gọi thủ tục sp_DanhSachMon (lọc + sắp xếp nằm trong thủ tục)."""
    return truy_van(
        "CALL sp_DanhSachMon(%s, %s, %s, %s, %s)",
        (tu_khoa, ma_danh_muc, trang_thai, sap_xep, chieu),
    )


def danh_muc_theo_nhom():
    """Danh mục chia theo nhóm cha: [{id, ten, con: [{id, ten}]}]."""
    dong = truy_van(
        "SELECT CategoryID, CategoryName, ParentCategoryID FROM CATEGORY ORDER BY CategoryName"
    )
    nhom = {d["CategoryID"]: {"id": d["CategoryID"], "ten": d["CategoryName"], "con": []}
            for d in dong if d["ParentCategoryID"] is None}
    for d in dong:
        if d["ParentCategoryID"] in nhom:
            nhom[d["ParentCategoryID"]]["con"].append({"id": d["CategoryID"], "ten": d["CategoryName"]})
    return list(nhom.values())


def chi_tiet(ma_mon):
    """Thông tin đầy đủ của một món, lấy từ 6 bảng; None nếu không có."""
    mon = mot_dong(
        """SELECT m.ItemID, m.ItemName, m.UnitPrice, m.Status, m.CategoryID,
                  c.CategoryName, cha.CategoryName AS ParentCategoryName,
                  fn_SoPhanCoTheLam(m.ItemID) AS SoPhanCoTheLam
           FROM MENU_ITEM m
           JOIN CATEGORY c        ON c.CategoryID   = m.CategoryID
           LEFT JOIN CATEGORY cha ON cha.CategoryID = c.ParentCategoryID
           WHERE m.ItemID = %s""",
        (ma_mon,),
    )
    if mon is None:
        return None

    mon["nhan"] = [d["Tag"] for d in truy_van(
        "SELECT Tag FROM MENU_ITEM_TAG WHERE ItemID = %s ORDER BY Tag", (ma_mon,))]

    mon["cong_thuc"] = truy_van(
        """SELECT i.IngredientName, i.Unit, r.RequiredQty, i.StockQty,
                  FLOOR(i.StockQty / r.RequiredQty) AS SoPhan
           FROM REQUIRES_INGREDIENT r
           JOIN INGREDIENT i ON i.IngredientID = r.IngredientID
           WHERE r.ItemID = %s
           ORDER BY SoPhan, i.IngredientName""",
        (ma_mon,),
    )

    mon["ban_hang"] = mot_dong(
        """SELECT COUNT(DISTINCT o.OrderID)    AS SoDon,
                  IFNULL(SUM(ol.Quantity), 0)  AS SoPhan,
                  IFNULL(SUM(ol.LineTotal), 0) AS DoanhThu
           FROM ORDER_LINE ol
           JOIN ORDER_TICKET o ON o.OrderID = ol.OrderID
           WHERE ol.ItemID = %s AND o.OrderStatus = 'Completed'""",
        (ma_mon,),
    )

    mon["don_gan_day"] = truy_van(
        """SELECT o.OrderID, o.OrderTime, o.OrderStatus, ol.Quantity, ol.UnitPrice, ol.LineTotal
           FROM ORDER_LINE ol
           JOIN ORDER_TICKET o ON o.OrderID = ol.OrderID
           WHERE ol.ItemID = %s
           ORDER BY o.OrderTime DESC
           LIMIT 5""",
        (ma_mon,),
    )
    return mon


def them(ten, don_gia, ma_danh_muc, trang_thai, nhan):
    """Gọi sp_ThemMon; trả về mã món mới (tham số OUT)."""
    thuc_thi(
        "CALL sp_ThemMon(%s, %s, %s, %s, %s, @ma_mon_moi)",
        (ten, don_gia, ma_danh_muc, trang_thai, nhan),
    )
    return mot_dong("SELECT @ma_mon_moi AS ma")["ma"]


def cap_nhat(ma_mon, ten, don_gia, ma_danh_muc, trang_thai, nhan):
    thuc_thi(
        "CALL sp_CapNhatMon(%s, %s, %s, %s, %s, %s)",
        (ma_mon, ten, don_gia, ma_danh_muc, trang_thai, nhan),
    )


def xoa(ma_mon):
    thuc_thi("CALL sp_XoaMon(%s)", (ma_mon,))
