-- =====================================================================
--  BTL2 - HỆ CƠ SỞ DỮ LIỆU (CO2013) - NHÓM 3
--  Đề tài: Restaurant and Café Management
--  PHẦN 2: HÀM VÀ THỦ TỤC (5.1) + TRIGGER (5.2)
--
--  Cách chạy: chạy SAU file 01_tao_bang_va_du_lieu.sql, bằng tài khoản root.
--  sManager không tạo được hàm và trigger khi MySQL bật binary log (lỗi 1419).
--  Chạy lại bao nhiêu lần cũng được: mọi đối tượng đều được xóa trước khi tạo.
--
--  ĐỐI CHIẾU YÊU CẦU 5.1 (mỗi yêu cầu có ít nhất một ví dụ):
--    Truy vấn có WHERE + ORDER BY trên >= 2 bảng ... sp_DanhSachMon, sp_ThongKeMonBanChay
--    Tham số đầu vào dùng trong WHERE / HAVING ...... sp_DanhSachMon (WHERE), sp_ThongKeMonBanChay (HAVING)
--    Hàm tổng hợp + GROUP BY + HAVING ................ sp_ThongKeMonBanChay, sp_DoanhThuTheoNgay
--    Câu lệnh điều khiển IF / vòng lặp ............... fn_SoPhanCoTheLam (LOOP + con trỏ), sp_GhiNhanMon (WHILE)
--    Kiểm tra hợp lệ tham số đầu vào ................. mọi hàm và thủ tục chính (báo lỗi bằng SIGNAL)
--  ĐỐI CHIẾU YÊU CẦU 5.2:
--    Trigger sinh giá trị cột dẫn xuất ............... nhóm T1 (ORDER_TICKET.SubTotal), T3 (FinalAmount, TotalPoints)
--    Trigger áp dụng quy tắc nghiệp vụ ............... nhóm T2 (món tạm ngưng, đơn đã đóng), T4, T5, T6
-- =====================================================================

-- Gửi chữ tiếng Việt đúng bảng mã utf8mb4, dù chạy bằng Workbench hay dòng lệnh mysql.
SET NAMES utf8mb4;

-- Kiểm tra quyền: chỉ DBA đọc được bảng tài khoản mysql.user.
-- Chạy bằng sManager sẽ báo lỗi 1142 và dừng ngay tại đây, chưa tạo gì.
SELECT COUNT(*) INTO @kiem_tra_quyen FROM mysql.user;

USE restaurant_cafe;

-- Xóa bản cũ (nếu đã chạy file này trước đó)
DROP FUNCTION  IF EXISTS fn_SoPhanCoTheLam;
DROP FUNCTION  IF EXISTS fn_DoanhThuThang;
DROP PROCEDURE IF EXISTS sp_KiemTraThangNam;
DROP PROCEDURE IF EXISTS sp_KiemTraThongTinMon;
DROP PROCEDURE IF EXISTS sp_GhiNhanMon;
DROP PROCEDURE IF EXISTS sp_ThemMon;
DROP PROCEDURE IF EXISTS sp_CapNhatMon;
DROP PROCEDURE IF EXISTS sp_XoaMon;
DROP PROCEDURE IF EXISTS sp_DanhSachMon;
DROP PROCEDURE IF EXISTS sp_ThongKeMonBanChay;
DROP PROCEDURE IF EXISTS sp_DoanhThuTheoNgay;
DROP PROCEDURE IF EXISTS sp_KiemTraDonDangMo;
DROP PROCEDURE IF EXISTS sp_CapNhatTongDon;
DROP TRIGGER IF EXISTS trg_OrderLine_BeforeInsert;
DROP TRIGGER IF EXISTS trg_OrderLine_BeforeUpdate;
DROP TRIGGER IF EXISTS trg_OrderLine_BeforeDelete;
DROP TRIGGER IF EXISTS trg_OrderLine_AfterInsert;
DROP TRIGGER IF EXISTS trg_OrderLine_AfterUpdate;
DROP TRIGGER IF EXISTS trg_OrderLine_AfterDelete;
DROP TRIGGER IF EXISTS trg_Invoice_BeforeInsert;
DROP TRIGGER IF EXISTS trg_Invoice_AfterInsert;
DROP TRIGGER IF EXISTS trg_AppliesPromo_BeforeInsert;
DROP TRIGGER IF EXISTS trg_Order_BeforeInsert;
DROP TRIGGER IF EXISTS trg_Order_AfterInsert;
DROP TRIGGER IF EXISTS trg_Order_BeforeUpdate;
DROP TRIGGER IF EXISTS trg_Order_AfterUpdate;
DROP TRIGGER IF EXISTS trg_Employee_BeforeUpdate;
DROP TRIGGER IF EXISTS trg_Category_BeforeUpdate;
DROP TRIGGER IF EXISTS trg_Contains_BeforeInsert;

DELIMITER $$

-- =====================================================================
--  A. THỦ TỤC PHỤ DÙNG CHUNG
-- =====================================================================

-- sp_KiemTraThangNam: báo lỗi nếu năm/tháng không hợp lệ.
--   Vào: p_Nam INT, p_Thang INT        Ra: không có (sai thì SIGNAL)
CREATE PROCEDURE sp_KiemTraThangNam(IN p_Nam INT, IN p_Thang INT)
BEGIN
    IF p_Nam IS NULL OR p_Nam < 2000 OR p_Nam > 2100 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Năm không hợp lệ (phải từ 2000 đến 2100)';
    END IF;
    IF p_Thang IS NULL OR p_Thang < 1 OR p_Thang > 12 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tháng không hợp lệ (phải từ 1 đến 12)';
    END IF;
END$$


-- =====================================================================
--  B. HÀM (5.1)
-- =====================================================================

-- ---------------------------------------------------------------------
-- HÀM 1. fn_SoPhanCoTheLam
--   Vào : p_ItemID INT   mã món
--   Ra  : INT            số phần món còn làm được với tồn kho hiện tại;
--                        NULL nếu món chưa có công thức
--   Cách tính: với mỗi nguyên liệu trong công thức, số phần = FLOOR(tồn kho / định lượng).
--   Nguyên liệu cho ít phần nhất quyết định kết quả (lấy giá trị nhỏ nhất).
--   Minh họa: kiểm tra tham số, con trỏ (CURSOR) + vòng lặp LOOP, câu lệnh IF.
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_SoPhanCoTheLam(p_ItemID INT)
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_het       BOOLEAN DEFAULT FALSE;
    DECLARE v_ton       DECIMAL(10,2);
    DECLARE v_dinhLuong DECIMAL(10,3);
    DECLARE v_soPhan    INT;
    DECLARE v_ketQua    INT DEFAULT NULL;
    DECLARE cur_congThuc CURSOR FOR
        SELECT i.StockQty, r.RequiredQty
        FROM REQUIRES_INGREDIENT r
        JOIN INGREDIENT i ON i.IngredientID = r.IngredientID
        WHERE r.ItemID = p_ItemID;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_het = TRUE;

    IF p_ItemID IS NULL OR NOT EXISTS (SELECT 1 FROM MENU_ITEM WHERE ItemID = p_ItemID) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Mã món không tồn tại';
    END IF;

    OPEN cur_congThuc;
    duyet_nguyen_lieu: LOOP
        FETCH cur_congThuc INTO v_ton, v_dinhLuong;
        IF v_het THEN
            LEAVE duyet_nguyen_lieu;
        END IF;
        SET v_soPhan = FLOOR(v_ton / v_dinhLuong);
        IF v_ketQua IS NULL OR v_soPhan < v_ketQua THEN
            SET v_ketQua = v_soPhan;
        END IF;
    END LOOP duyet_nguyen_lieu;
    CLOSE cur_congThuc;

    RETURN v_ketQua;
END$$

-- ---------------------------------------------------------------------
-- HÀM 2. fn_DoanhThuThang
--   Vào : p_Nam INT, p_Thang INT
--   Ra  : DECIMAL(14,0)  tổng tiền khách đã trả (FinalAmount) trong tháng
--   Minh họa: kiểm tra tham số, hàm tổng hợp SUM, tham số dùng trong WHERE.
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_DoanhThuThang(p_Nam INT, p_Thang INT)
RETURNS DECIMAL(14,0)
READS SQL DATA
BEGIN
    DECLARE v_tong DECIMAL(14,0);

    CALL sp_KiemTraThangNam(p_Nam, p_Thang);

    SELECT IFNULL(SUM(i.FinalAmount), 0) INTO v_tong
    FROM INVOICE i
    WHERE YEAR(i.PaymentTime) = p_Nam
      AND MONTH(i.PaymentTime) = p_Thang;

    RETURN v_tong;
END$$


-- =====================================================================
--  C. THỦ TỤC (5.1)
-- =====================================================================

-- ---------------------------------------------------------------------
-- THỦ TỤC 1. sp_DanhSachMon: danh sách món để hiển thị, có lọc và sắp xếp
--   Vào : p_TuKhoa    VARCHAR(100)  một phần tên món ('' = không lọc)
--         p_MaDanhMuc INT           mã danh mục; chọn nhóm lớn thì lấy cả danh mục con (NULL = tất cả)
--         p_TrangThai VARCHAR(20)   'Available' / 'Unavailable' (NULL hoặc '' = tất cả)
--         p_SapXep    VARCHAR(10)   'ma' | 'ten' | 'gia' | 'danhmuc' | 'daban'
--         p_Chieu     VARCHAR(4)    'ASC' | 'DESC'
--   Ra  : bảng kết quả gồm ItemID, ItemName, UnitPrice, Status, CategoryID, CategoryName,
--         ParentCategoryName, SoLuongDaBan, Tags, SoPhanCoTheLam
--   Minh họa: JOIN 4 bảng, tham số trong WHERE, ORDER BY theo tham số, kiểm tra tham số.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_DanhSachMon(
    IN p_TuKhoa    VARCHAR(100),
    IN p_MaDanhMuc INT,
    IN p_TrangThai VARCHAR(20),
    IN p_SapXep    VARCHAR(10),
    IN p_Chieu     VARCHAR(4))
BEGIN
    SET p_TuKhoa    = TRIM(IFNULL(p_TuKhoa, ''));
    SET p_TrangThai = NULLIF(TRIM(p_TrangThai), '');
    SET p_SapXep    = LOWER(IFNULL(NULLIF(TRIM(p_SapXep), ''), 'ma'));
    SET p_Chieu     = UPPER(IFNULL(NULLIF(TRIM(p_Chieu), ''), 'ASC'));

    IF p_SapXep NOT IN ('ma', 'ten', 'gia', 'danhmuc', 'daban') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cột sắp xếp không hợp lệ';
    END IF;
    IF p_Chieu NOT IN ('ASC', 'DESC') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chiều sắp xếp chỉ được là ASC hoặc DESC';
    END IF;
    IF p_TrangThai IS NOT NULL AND p_TrangThai NOT IN ('Available', 'Unavailable') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Trạng thái lọc không hợp lệ';
    END IF;
    IF p_MaDanhMuc IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CATEGORY WHERE CategoryID = p_MaDanhMuc) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Danh mục lọc không tồn tại';
    END IF;

    SELECT m.ItemID, m.ItemName, m.UnitPrice, m.Status,
           c.CategoryID, c.CategoryName, cha.CategoryName AS ParentCategoryName,
           IFNULL(b.SoLuongDaBan, 0)    AS SoLuongDaBan,
           t.Tags,
           fn_SoPhanCoTheLam(m.ItemID)  AS SoPhanCoTheLam
    FROM MENU_ITEM m
    JOIN CATEGORY c        ON c.CategoryID   = m.CategoryID
    LEFT JOIN CATEGORY cha ON cha.CategoryID = c.ParentCategoryID
    LEFT JOIN (SELECT ol.ItemID, SUM(ol.Quantity) AS SoLuongDaBan
               FROM ORDER_LINE ol
               JOIN ORDER_TICKET o ON o.OrderID = ol.OrderID
               WHERE o.OrderStatus = 'Completed'
               GROUP BY ol.ItemID) b ON b.ItemID = m.ItemID
    LEFT JOIN (SELECT ItemID, GROUP_CONCAT(Tag ORDER BY Tag SEPARATOR ', ') AS Tags
               FROM MENU_ITEM_TAG
               GROUP BY ItemID) t ON t.ItemID = m.ItemID
    WHERE (p_TuKhoa = '' OR m.ItemName LIKE CONCAT('%', p_TuKhoa, '%'))
      AND (p_MaDanhMuc IS NULL OR c.CategoryID = p_MaDanhMuc OR c.ParentCategoryID = p_MaDanhMuc)
      AND (p_TrangThai IS NULL OR m.Status = p_TrangThai)
    ORDER BY
      CASE WHEN p_SapXep = 'ten'     AND p_Chieu = 'ASC'  THEN m.ItemName END ASC,
      CASE WHEN p_SapXep = 'ten'     AND p_Chieu = 'DESC' THEN m.ItemName END DESC,
      CASE WHEN p_SapXep = 'gia'     AND p_Chieu = 'ASC'  THEN m.UnitPrice END ASC,
      CASE WHEN p_SapXep = 'gia'     AND p_Chieu = 'DESC' THEN m.UnitPrice END DESC,
      CASE WHEN p_SapXep = 'danhmuc' AND p_Chieu = 'ASC'  THEN c.CategoryName END ASC,
      CASE WHEN p_SapXep = 'danhmuc' AND p_Chieu = 'DESC' THEN c.CategoryName END DESC,
      CASE WHEN p_SapXep = 'daban'   AND p_Chieu = 'ASC'  THEN IFNULL(b.SoLuongDaBan, 0) END ASC,
      CASE WHEN p_SapXep = 'daban'   AND p_Chieu = 'DESC' THEN IFNULL(b.SoLuongDaBan, 0) END DESC,
      CASE WHEN p_SapXep = 'ma'      AND p_Chieu = 'DESC' THEN m.ItemID END DESC,
      m.ItemID ASC;
END$$

-- ---------------------------------------------------------------------
-- THỦ TỤC 2. sp_ThongKeMonBanChay: món bán chạy trong một khoảng ngày
--   Vào : p_TuNgay DATE, p_DenNgay DATE
--         p_SoLuongToiThieu INT   chỉ lấy món bán được từ chừng này phần trở lên
--   Ra  : bảng kết quả ItemID, ItemName, CategoryName, TongSoLuong, SoDon, DoanhThuTruocGiam
--   Minh họa: JOIN 4 bảng, SUM/COUNT + GROUP BY + HAVING có tham số, ORDER BY, kiểm tra tham số.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_ThongKeMonBanChay(
    IN p_TuNgay DATE,
    IN p_DenNgay DATE,
    IN p_SoLuongToiThieu INT)
BEGIN
    IF p_TuNgay IS NULL OR p_DenNgay IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Phải nhập đủ ngày bắt đầu và ngày kết thúc';
    END IF;
    IF p_TuNgay > p_DenNgay THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ngày bắt đầu phải trước hoặc bằng ngày kết thúc';
    END IF;
    IF p_SoLuongToiThieu IS NULL OR p_SoLuongToiThieu < 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Số lượng tối thiểu phải từ 1 trở lên';
    END IF;

    SELECT m.ItemID, m.ItemName, c.CategoryName,
           SUM(ol.Quantity)          AS TongSoLuong,
           COUNT(DISTINCT o.OrderID) AS SoDon,
           SUM(ol.LineTotal)         AS DoanhThuTruocGiam
    FROM ORDER_LINE ol
    JOIN ORDER_TICKET o ON o.OrderID    = ol.OrderID
    JOIN MENU_ITEM m    ON m.ItemID     = ol.ItemID
    JOIN CATEGORY c     ON c.CategoryID = m.CategoryID
    WHERE o.OrderStatus = 'Completed'
      AND o.OrderTime >= p_TuNgay
      AND o.OrderTime <  DATE_ADD(p_DenNgay, INTERVAL 1 DAY)
    GROUP BY m.ItemID, m.ItemName, c.CategoryName
    HAVING SUM(ol.Quantity) >= p_SoLuongToiThieu
    ORDER BY TongSoLuong DESC, DoanhThuTruocGiam DESC, m.ItemName;
END$$

-- ---------------------------------------------------------------------
-- THỦ TỤC 3. sp_DoanhThuTheoNgay: doanh thu từng ngày trong một tháng
--   Vào : p_Nam INT, p_Thang INT
--   Ra  : bảng kết quả Ngay, SoHoaDon, TienHang, GiamGia, DoanhThu
--   Minh họa: JOIN 2 bảng, COUNT/SUM + GROUP BY, tham số trong WHERE, kiểm tra tham số.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_DoanhThuTheoNgay(IN p_Nam INT, IN p_Thang INT)
BEGIN
    CALL sp_KiemTraThangNam(p_Nam, p_Thang);

    SELECT DATE(i.PaymentTime)             AS Ngay,
           COUNT(*)                        AS SoHoaDon,
           SUM(o.SubTotal)                 AS TienHang,
           SUM(o.SubTotal - i.FinalAmount) AS GiamGia,
           SUM(i.FinalAmount)              AS DoanhThu
    FROM INVOICE i
    JOIN ORDER_TICKET o ON o.OrderID = i.OrderID
    WHERE YEAR(i.PaymentTime) = p_Nam
      AND MONTH(i.PaymentTime) = p_Thang
    GROUP BY DATE(i.PaymentTime)
    ORDER BY Ngay;
END$$

-- ---------------------------------------------------------------------
-- THỦ TỤC PHỤ. sp_KiemTraThongTinMon: kiểm tra dữ liệu món trước khi thêm/sửa
--   Vào : p_MaMon (NULL khi thêm mới), p_TenMon, p_DonGia, p_MaDanhMuc, p_TrangThai
--   Ra  : không có; dữ liệu sai thì báo lỗi bằng SIGNAL kèm câu tiếng Việt
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_KiemTraThongTinMon(
    IN p_MaMon     INT,
    IN p_TenMon    VARCHAR(255),
    IN p_DonGia    DECIMAL(12,0),
    IN p_MaDanhMuc INT,
    IN p_TrangThai VARCHAR(20))
BEGIN
    IF p_TenMon IS NULL OR TRIM(p_TenMon) = '' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tên món không được để trống';
    END IF;
    IF CHAR_LENGTH(TRIM(p_TenMon)) > 100 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tên món dài tối đa 100 ký tự';
    END IF;
    IF EXISTS (SELECT 1 FROM MENU_ITEM
               WHERE ItemName = TRIM(p_TenMon)
                 AND (p_MaMon IS NULL OR ItemID <> p_MaMon)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tên món đã tồn tại, hãy chọn tên khác';
    END IF;
    IF p_DonGia IS NULL OR p_DonGia <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn giá phải lớn hơn 0';
    END IF;
    IF p_DonGia > 5000000 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn giá không được vượt quá 5.000.000đ';
    END IF;
    IF MOD(p_DonGia, 1000) <> 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn giá phải là bội số của 1.000đ';
    END IF;
    IF p_MaDanhMuc IS NULL OR NOT EXISTS (SELECT 1 FROM CATEGORY WHERE CategoryID = p_MaDanhMuc) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Danh mục không tồn tại';
    END IF;
    IF EXISTS (SELECT 1 FROM CATEGORY WHERE ParentCategoryID = p_MaDanhMuc) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Hãy chọn danh mục con (ví dụ Cà phê), không chọn nhóm lớn';
    END IF;
    IF p_TrangThai IS NULL OR p_TrangThai NOT IN ('Available', 'Unavailable') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Trạng thái chỉ được là Available hoặc Unavailable';
    END IF;
END$$

-- ---------------------------------------------------------------------
-- THỦ TỤC PHỤ. sp_GhiNhanMon: ghi lại danh sách nhãn của một món
--   Vào : p_MaMon INT, p_Tags VARCHAR(500) các nhãn cách nhau bởi dấu phẩy, vd 'Healthy, Món mới'
--   Ra  : không có
--   Minh họa: vòng lặp WHILE tách chuỗi, IF.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_GhiNhanMon(IN p_MaMon INT, IN p_Tags VARCHAR(500))
BEGIN
    DECLARE v_conLai VARCHAR(500) DEFAULT IFNULL(p_Tags, '');
    DECLARE v_tag    VARCHAR(500);
    DECLARE v_viTri  INT;

    DELETE FROM MENU_ITEM_TAG WHERE ItemID = p_MaMon;

    WHILE v_conLai <> '' DO
        SET v_viTri = LOCATE(',', v_conLai);
        IF v_viTri = 0 THEN
            SET v_tag    = TRIM(v_conLai);
            SET v_conLai = '';
        ELSE
            SET v_tag    = TRIM(LEFT(v_conLai, v_viTri - 1));
            SET v_conLai = SUBSTRING(v_conLai, v_viTri + 1);
        END IF;

        IF v_tag <> '' THEN
            IF CHAR_LENGTH(v_tag) > 30 THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Mỗi nhãn dài tối đa 30 ký tự';
            END IF;
            INSERT IGNORE INTO MENU_ITEM_TAG (ItemID, Tag) VALUES (p_MaMon, v_tag);  -- bỏ qua nhãn trùng
        END IF;
    END WHILE;
END$$

-- ---------------------------------------------------------------------
-- THỦ TỤC 4. sp_ThemMon: thêm món mới (ghi vào 2 bảng MENU_ITEM và MENU_ITEM_TAG)
--   Vào : p_TenMon, p_DonGia, p_MaDanhMuc, p_TrangThai ('' = Available), p_Tags
--   Ra  : p_MaMonMoi INT   mã của món vừa thêm
--   Cả hai bảng được ghi trong một giao dịch: lỗi ở bất kỳ bước nào thì hủy toàn bộ.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_ThemMon(
    IN  p_TenMon    VARCHAR(255),
    IN  p_DonGia    DECIMAL(12,0),
    IN  p_MaDanhMuc INT,
    IN  p_TrangThai VARCHAR(20),
    IN  p_Tags      VARCHAR(500),
    OUT p_MaMonMoi  INT)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;   -- trả nguyên lỗi về cho ứng dụng
    END;

    SET p_TrangThai = IFNULL(NULLIF(TRIM(p_TrangThai), ''), 'Available');
    CALL sp_KiemTraThongTinMon(NULL, p_TenMon, p_DonGia, p_MaDanhMuc, p_TrangThai);

    START TRANSACTION;
    INSERT INTO MENU_ITEM (ItemName, UnitPrice, Status, CategoryID)
    VALUES (TRIM(p_TenMon), p_DonGia, p_TrangThai, p_MaDanhMuc);
    SET p_MaMonMoi = LAST_INSERT_ID();
    CALL sp_GhiNhanMon(p_MaMonMoi, p_Tags);
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- THỦ TỤC 5. sp_CapNhatMon: sửa thông tin món và danh sách nhãn
--   Vào : p_MaMon, p_TenMon, p_DonGia, p_MaDanhMuc, p_TrangThai, p_Tags
--   Ra  : không có
--   Đổi giá không ảnh hưởng đơn cũ vì ORDER_LINE đã lưu giá lúc gọi (UnitPrice).
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_CapNhatMon(
    IN p_MaMon     INT,
    IN p_TenMon    VARCHAR(255),
    IN p_DonGia    DECIMAL(12,0),
    IN p_MaDanhMuc INT,
    IN p_TrangThai VARCHAR(20),
    IN p_Tags      VARCHAR(500))
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_MaMon IS NULL OR NOT EXISTS (SELECT 1 FROM MENU_ITEM WHERE ItemID = p_MaMon) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Món cần sửa không tồn tại';
    END IF;
    SET p_TrangThai = IFNULL(NULLIF(TRIM(p_TrangThai), ''), 'Available');
    CALL sp_KiemTraThongTinMon(p_MaMon, p_TenMon, p_DonGia, p_MaDanhMuc, p_TrangThai);

    START TRANSACTION;
    UPDATE MENU_ITEM
    SET ItemName   = TRIM(p_TenMon),
        UnitPrice  = p_DonGia,
        Status     = p_TrangThai,
        CategoryID = p_MaDanhMuc
    WHERE ItemID = p_MaMon;
    CALL sp_GhiNhanMon(p_MaMon, p_Tags);
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- THỦ TỤC 6. sp_XoaMon: xóa món chưa từng được bán
--   Vào : p_MaMon INT        Ra: không có
--   Món đã có trong đơn thì không xóa (giữ lịch sử bán hàng), gợi ý chuyển sang tạm ngưng.
--   Nhãn và công thức của món tự xóa theo nhờ khóa ngoại ON DELETE CASCADE.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_XoaMon(IN p_MaMon INT)
BEGIN
    DECLARE v_soDong INT;
    DECLARE v_thongBao VARCHAR(128);

    IF p_MaMon IS NULL OR NOT EXISTS (SELECT 1 FROM MENU_ITEM WHERE ItemID = p_MaMon) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Món cần xóa không tồn tại';
    END IF;

    SELECT COUNT(*) INTO v_soDong FROM ORDER_LINE WHERE ItemID = p_MaMon;
    IF v_soDong > 0 THEN
        SET v_thongBao = CONCAT('Món đã có trong ', v_soDong,
                                ' dòng đơn hàng nên không thể xóa. Hãy chuyển sang tạm ngưng.');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_thongBao;
    END IF;

    DELETE FROM MENU_ITEM WHERE ItemID = p_MaMon;
END$$

-- ---------------------------------------------------------------------
-- THỦ TỤC PHỤ CHO TRIGGER
-- sp_KiemTraDonDangMo: báo lỗi nếu đơn không tồn tại hoặc đã thanh toán / đã hủy
-- sp_CapNhatTongDon : tính lại SubTotal của đơn và số tiền giảm của các khuyến mãi đã áp
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_KiemTraDonDangMo(IN p_OrderID VARCHAR(12))
BEGIN
    DECLARE v_trangThai VARCHAR(10) DEFAULT NULL;

    SELECT OrderStatus INTO v_trangThai FROM ORDER_TICKET WHERE OrderID = p_OrderID;
    IF v_trangThai IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn hàng không tồn tại';
    ELSEIF v_trangThai IN ('Completed', 'Cancelled') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn đã thanh toán hoặc đã hủy nên không thể thay đổi món';
    END IF;
END$$

CREATE PROCEDURE sp_CapNhatTongDon(IN p_OrderID VARCHAR(12))
BEGIN
    UPDATE ORDER_TICKET
    SET SubTotal = (SELECT IFNULL(SUM(LineTotal), 0) FROM ORDER_LINE WHERE OrderID = p_OrderID)
    WHERE OrderID = p_OrderID;

    UPDATE APPLIES_PROMO a
    JOIN ORDER_TICKET o ON o.OrderID = a.OrderID
    JOIN PROMOTION p    ON p.PromoID = a.PromoID
    SET a.DiscountAmount = ROUND(o.SubTotal * p.DiscountPercent / 100, 0)
    WHERE a.OrderID = p_OrderID;
END$$


-- =====================================================================
--  D. TRIGGER (5.2)
-- =====================================================================

-- ---------------------------------------------------------------------
-- NHÓM T1 - CỘT DẪN XUẤT: ORDER_TICKET.SubTotal = tổng LineTotal các dòng món.
-- Thêm, sửa hay xóa dòng món đều tính lại tổng của đơn tương ứng.
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_OrderLine_AfterInsert AFTER INSERT ON ORDER_LINE
FOR EACH ROW
BEGIN
    CALL sp_CapNhatTongDon(NEW.OrderID);
END$$

CREATE TRIGGER trg_OrderLine_AfterUpdate AFTER UPDATE ON ORDER_LINE
FOR EACH ROW
BEGIN
    CALL sp_CapNhatTongDon(NEW.OrderID);
END$$

CREATE TRIGGER trg_OrderLine_AfterDelete AFTER DELETE ON ORDER_LINE
FOR EACH ROW
BEGIN
    CALL sp_CapNhatTongDon(OLD.OrderID);
END$$

-- ---------------------------------------------------------------------
-- NHÓM T2 - QUY TẮC NGHIỆP VỤ khi gọi món (ràng buộc ngữ nghĩa 6 của BTL1):
--   * Chỉ thêm/sửa/xóa món khi đơn còn mở (Pending, Serving).
--   * Không được gọi món đang tạm ngưng bán (Unavailable).
--   * Tự điền giá lúc gọi và số thứ tự dòng nếu không ghi (gửi 0 hoặc NULL).
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_OrderLine_BeforeInsert BEFORE INSERT ON ORDER_LINE
FOR EACH ROW
BEGIN
    DECLARE v_trangThaiMon VARCHAR(12) DEFAULT NULL;
    DECLARE v_tenMon       VARCHAR(100);
    DECLARE v_giaHienTai   DECIMAL(10,0);
    DECLARE v_thongBao     VARCHAR(128);

    CALL sp_KiemTraDonDangMo(NEW.OrderID);

    SELECT Status, ItemName, UnitPrice INTO v_trangThaiMon, v_tenMon, v_giaHienTai
    FROM MENU_ITEM WHERE ItemID = NEW.ItemID;

    IF v_trangThaiMon IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Món không tồn tại';
    ELSEIF v_trangThaiMon = 'Unavailable' THEN
        SET v_thongBao = CONCAT('Món "', LEFT(v_tenMon, 60), '" đang tạm ngưng bán, không thể gọi');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_thongBao;
    END IF;

    IF NEW.UnitPrice IS NULL OR NEW.UnitPrice = 0 THEN
        SET NEW.UnitPrice = v_giaHienTai;
    END IF;
    IF NEW.LineNo IS NULL OR NEW.LineNo = 0 THEN
        SET NEW.LineNo = (SELECT IFNULL(MAX(LineNo), 0) + 1 FROM ORDER_LINE WHERE OrderID = NEW.OrderID);
    END IF;
END$$

CREATE TRIGGER trg_OrderLine_BeforeUpdate BEFORE UPDATE ON ORDER_LINE
FOR EACH ROW
BEGIN
    DECLARE v_trangThaiMon VARCHAR(12) DEFAULT NULL;

    CALL sp_KiemTraDonDangMo(OLD.OrderID);

    IF NEW.OrderID <> OLD.OrderID THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không được chuyển dòng món sang đơn khác';
    END IF;
    IF NEW.ItemID <> OLD.ItemID THEN
        SELECT Status INTO v_trangThaiMon FROM MENU_ITEM WHERE ItemID = NEW.ItemID;
        IF v_trangThaiMon = 'Unavailable' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Món mới đang tạm ngưng bán, không thể đổi sang';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_OrderLine_BeforeDelete BEFORE DELETE ON ORDER_LINE
FOR EACH ROW
BEGIN
    CALL sp_KiemTraDonDangMo(OLD.OrderID);
END$$

-- ---------------------------------------------------------------------
-- NHÓM T3 - THANH TOÁN (ràng buộc ngữ nghĩa 8 + cột dẫn xuất):
--   Trước khi lập hóa đơn: đơn phải còn mở và đã có món, giờ trả >= giờ gọi;
--   FinalAmount = SubTotal - tổng giảm giá.
--   Sau khi lập hóa đơn: đơn chuyển Completed (trigger của ORDER_TICKET trả bàn),
--   tính lại điểm tích lũy TotalPoints của khách (1 điểm mỗi 10.000đ).
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_Invoice_BeforeInsert BEFORE INSERT ON INVOICE
FOR EACH ROW FOLLOWS trg_INVOICE_GenID
BEGIN
    DECLARE v_trangThai   VARCHAR(10) DEFAULT NULL;
    DECLARE v_thoiGianGoi DATETIME;
    DECLARE v_tienHang    DECIMAL(12,0);
    DECLARE v_giam        DECIMAL(12,0);

    SELECT OrderStatus, OrderTime, SubTotal INTO v_trangThai, v_thoiGianGoi, v_tienHang
    FROM ORDER_TICKET WHERE OrderID = NEW.OrderID;

    IF v_trangThai IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn hàng không tồn tại';
    ELSEIF v_trangThai = 'Cancelled' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không thể lập hóa đơn cho đơn đã hủy';
    ELSEIF v_trangThai = 'Completed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn này đã được thanh toán';
    END IF;
    IF v_tienHang = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn chưa có món nào, chưa thể thanh toán';
    END IF;
    IF NEW.PaymentTime < v_thoiGianGoi THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Thời điểm thanh toán phải sau thời điểm gọi món';
    END IF;

    SELECT IFNULL(SUM(DiscountAmount), 0) INTO v_giam
    FROM APPLIES_PROMO WHERE OrderID = NEW.OrderID;
    SET NEW.FinalAmount = v_tienHang - v_giam;
END$$

CREATE TRIGGER trg_Invoice_AfterInsert AFTER INSERT ON INVOICE
FOR EACH ROW
BEGIN
    DECLARE v_khach VARCHAR(10) DEFAULT NULL;

    UPDATE ORDER_TICKET SET OrderStatus = 'Completed' WHERE OrderID = NEW.OrderID;

    SELECT CustomerID INTO v_khach FROM ORDER_TICKET WHERE OrderID = NEW.OrderID;
    IF v_khach IS NOT NULL THEN
        UPDATE CUSTOMER
        SET TotalPoints = (SELECT FLOOR(IFNULL(SUM(i.FinalAmount), 0) / 10000)
                           FROM INVOICE i
                           JOIN ORDER_TICKET o ON o.OrderID = i.OrderID
                           WHERE o.CustomerID = v_khach)
        WHERE CustomerID = v_khach;
    END IF;
END$$

-- ---------------------------------------------------------------------
-- NHÓM T4 - KHUYẾN MÃI (ràng buộc ngữ nghĩa 7 + cột dẫn xuất DiscountAmount):
--   chỉ áp cho đơn còn mở, ngày gọi món nằm trong thời hạn, tiền hàng đạt mức tối thiểu,
--   tổng giảm không vượt quá tiền hàng.
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_AppliesPromo_BeforeInsert BEFORE INSERT ON APPLIES_PROMO
FOR EACH ROW
BEGIN
    DECLARE v_trangThai VARCHAR(10) DEFAULT NULL;
    DECLARE v_ngayGoi   DATE;
    DECLARE v_tienHang  DECIMAL(12,0);
    DECLARE v_batDau    DATE DEFAULT NULL;
    DECLARE v_ketThuc   DATE;
    DECLARE v_toiThieu  DECIMAL(12,0);
    DECLARE v_phanTram  DECIMAL(5,2);
    DECLARE v_daGiam    DECIMAL(12,0);
    DECLARE v_thongBao  VARCHAR(128);

    SELECT OrderStatus, DATE(OrderTime), SubTotal INTO v_trangThai, v_ngayGoi, v_tienHang
    FROM ORDER_TICKET WHERE OrderID = NEW.OrderID;
    IF v_trangThai IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn hàng không tồn tại';
    ELSEIF v_trangThai IN ('Completed', 'Cancelled') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn đã thanh toán hoặc đã hủy, không thể áp khuyến mãi';
    END IF;

    SELECT StartDate, EndDate, MinOrderValue, DiscountPercent
    INTO v_batDau, v_ketThuc, v_toiThieu, v_phanTram
    FROM PROMOTION WHERE PromoID = NEW.PromoID;
    IF v_batDau IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khuyến mãi không tồn tại';
    END IF;
    IF v_ngayGoi < v_batDau OR v_ngayGoi > v_ketThuc THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Khuyến mãi không có hiệu lực vào ngày gọi món';
    END IF;
    IF v_tienHang < v_toiThieu THEN
        SET v_thongBao = CONCAT('Đơn chưa đạt giá trị tối thiểu ',
                                REPLACE(FORMAT(v_toiThieu, 0), ',', '.'), 'đ của khuyến mãi');
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_thongBao;
    END IF;

    SET NEW.DiscountAmount = ROUND(v_tienHang * v_phanTram / 100, 0);

    SELECT IFNULL(SUM(DiscountAmount), 0) INTO v_daGiam FROM APPLIES_PROMO WHERE OrderID = NEW.OrderID;
    IF v_daGiam + NEW.DiscountAmount > v_tienHang THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tổng tiền giảm vượt quá tiền hàng';
    END IF;
END$$

-- ---------------------------------------------------------------------
-- NHÓM T5 - VÒNG ĐỜI ĐƠN HÀNG VÀ TRẠNG THÁI BÀN:
--   * Không mở đơn mới trên bàn đang có khách.
--   * Mở đơn tại bàn thì bàn chuyển Occupied; đơn thanh toán/hủy thì bàn trở về Empty.
--   * Đơn đã thanh toán/hủy không đổi trạng thái được nữa;
--     chỉ chuyển sang Completed bằng cách lập hóa đơn.
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_Order_BeforeInsert BEFORE INSERT ON ORDER_TICKET
FOR EACH ROW FOLLOWS trg_ORDER_TICKET_GenID
BEGIN
    DECLARE v_trangThaiBan VARCHAR(10) DEFAULT NULL;

    IF NEW.TableID IS NOT NULL THEN
        SELECT TableStatus INTO v_trangThaiBan FROM DINING_TABLE WHERE TableID = NEW.TableID;
        IF v_trangThaiBan = 'Occupied' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bàn này đang có khách, hãy chọn bàn khác';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_Order_AfterInsert AFTER INSERT ON ORDER_TICKET
FOR EACH ROW
BEGIN
    IF NEW.TableID IS NOT NULL AND NEW.OrderStatus IN ('Pending', 'Serving') THEN
        UPDATE DINING_TABLE SET TableStatus = 'Occupied' WHERE TableID = NEW.TableID;
    END IF;
END$$

CREATE TRIGGER trg_Order_BeforeUpdate BEFORE UPDATE ON ORDER_TICKET
FOR EACH ROW
BEGIN
    IF OLD.OrderStatus IN ('Completed', 'Cancelled') AND NEW.OrderStatus <> OLD.OrderStatus THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn đã thanh toán hoặc đã hủy, không thể đổi trạng thái';
    END IF;
    IF NEW.OrderStatus = 'Completed' AND OLD.OrderStatus <> 'Completed'
       AND NOT EXISTS (SELECT 1 FROM INVOICE WHERE OrderID = NEW.OrderID) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Muốn hoàn tất đơn, hãy thanh toán (lập hóa đơn)';
    END IF;
END$$

CREATE TRIGGER trg_Order_AfterUpdate AFTER UPDATE ON ORDER_TICKET
FOR EACH ROW
BEGIN
    IF NEW.TableID IS NOT NULL
       AND NEW.OrderStatus IN ('Completed', 'Cancelled')
       AND OLD.OrderStatus NOT IN ('Completed', 'Cancelled') THEN
        UPDATE DINING_TABLE SET TableStatus = 'Empty' WHERE TableID = NEW.TableID;
    END IF;
END$$

-- ---------------------------------------------------------------------
-- NHÓM T6 - CÁC RÀNG BUỘC NGỮ NGHĨA CÒN LẠI CỦA BTL1 (CHECK không làm được):
--   RB4: nhân viên không tự giám sát mình; danh mục không làm cha của chính nó
--        (kể cả gián tiếp: đi ngược chuỗi danh mục cha bằng vòng lặp WHILE).
--   RB8: hạn sử dụng nguyên liệu phải sau ngày nhập của phiếu nhập.
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_Employee_BeforeUpdate BEFORE UPDATE ON EMPLOYEE
FOR EACH ROW
BEGIN
    IF NEW.SupervisorID IS NOT NULL AND NEW.SupervisorID = NEW.EmpID THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Nhân viên không thể tự giám sát chính mình';
    END IF;
END$$

CREATE TRIGGER trg_Category_BeforeUpdate BEFORE UPDATE ON CATEGORY
FOR EACH ROW
BEGIN
    DECLARE v_cha  INT DEFAULT NEW.ParentCategoryID;
    DECLARE v_buoc INT DEFAULT 0;

    WHILE v_cha IS NOT NULL AND v_buoc < 50 DO
        IF v_cha = NEW.CategoryID THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Danh mục không thể là cha (trực tiếp hay gián tiếp) của chính nó';
        END IF;
        SELECT ParentCategoryID INTO v_cha FROM CATEGORY WHERE CategoryID = v_cha;
        SET v_buoc = v_buoc + 1;
    END WHILE;
END$$

CREATE TRIGGER trg_Contains_BeforeInsert BEFORE INSERT ON CONTAINS_INGREDIENT
FOR EACH ROW
BEGIN
    DECLARE v_ngayNhap DATE DEFAULT NULL;

    SELECT ImportDate INTO v_ngayNhap FROM PURCHASE_ORDER WHERE PurchaseOrderID = NEW.PurchaseOrderID;
    IF v_ngayNhap IS NOT NULL AND NEW.ExpiryDate <= v_ngayNhap THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Hạn sử dụng phải sau ngày nhập hàng';
    END IF;
END$$

DELIMITER ;
-- ============================== HẾT ==================================
