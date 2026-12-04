-- =====================================================================
--  BTL2 - KIỂM THỬ PHẦN 2 (dùng để chụp hình báo cáo và quay video demo)
--
--  Chạy sau 01 và 02. Chạy được bằng root hoặc sManager.
--  File THAY ĐỔI dữ liệu (thêm món, gọi món, thanh toán...). Muốn trả dữ liệu
--  về như ban đầu: chạy lại 01 rồi 02.
--
--  Các lệnh CỐ Ý SAI được chạy qua thủ tục kt_Thu: lỗi không làm dừng script
--  mà được ghi vào bảng kt_KetQua. Cuối file in bảng này ra để đối chiếu.
-- =====================================================================
SET NAMES utf8mb4;
USE restaurant_cafe;

DROP PROCEDURE IF EXISTS kt_Thu;
DELIMITER $$
CREATE PROCEDURE kt_Thu(IN p_MoTa VARCHAR(200), IN p_Lenh TEXT)
BEGIN
    DECLARE v_loi TEXT DEFAULT NULL;
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        GET DIAGNOSTICS CONDITION 1 v_loi = MESSAGE_TEXT;

    SET @kt_lenh = p_Lenh;
    PREPARE kt_cau FROM @kt_lenh;
    EXECUTE kt_cau;
    DEALLOCATE PREPARE kt_cau;

    INSERT INTO kt_KetQua (MoTa, KetQua, ThongBao)
    VALUES (p_MoTa, IF(v_loi IS NULL, 'Thành công', 'Bị chặn'), v_loi);
END$$
DELIMITER ;

DROP TEMPORARY TABLE IF EXISTS kt_KetQua;
CREATE TEMPORARY TABLE kt_KetQua (
    STT      INT AUTO_INCREMENT PRIMARY KEY,
    MoTa     VARCHAR(200),
    KetQua   VARCHAR(20),
    ThongBao TEXT
);

-- =====================================================================
-- 1. HÀM
-- =====================================================================
-- Mong đợi: Sinh tố bơ = 0 (bơ hết hàng), Cà phê sữa đá = 206 (sữa đặc 6,2kg / 0,03kg)
SELECT ItemID, ItemName, fn_SoPhanCoTheLam(ItemID) AS SoPhanCoTheLam FROM MENU_ITEM;

-- Mong đợi: tháng 11 = 1.768.900 ; tháng 12 = 287.300
SELECT fn_DoanhThuThang(2026, 11) AS DoanhThuThang11, fn_DoanhThuThang(2026, 12) AS DoanhThuThang12;

CALL kt_Thu('Hàm: tháng 13 không hợp lệ',      'SELECT fn_DoanhThuThang(2026, 13) INTO @x');
CALL kt_Thu('Hàm: mã món không tồn tại',       'SELECT fn_SoPhanCoTheLam(999) INTO @x');

-- =====================================================================
-- 2. THỦ TỤC TRUY VẤN
-- =====================================================================
-- Món có chữ "cà phê", giá giảm dần
CALL sp_DanhSachMon('cà phê', NULL, NULL, 'gia', 'DESC');
-- Nhóm "Đồ uống" (mã 2, gồm cả danh mục con), đang bán, bán chạy nhất trước
CALL sp_DanhSachMon('', 2, 'Available', 'daban', 'DESC');
-- Món bán từ 3 phần trở lên trong tháng 11-12
CALL sp_ThongKeMonBanChay('2026-11-01', '2026-12-31', 3);
-- Doanh thu từng ngày của tháng 11
CALL sp_DoanhThuTheoNgay(2026, 11);

CALL kt_Thu('Danh sách: cột sắp xếp sai',      'CALL sp_DanhSachMon('''', NULL, NULL, ''abc'', ''ASC'')');
CALL kt_Thu('Thống kê: ngày bắt đầu sau ngày kết thúc',
            'CALL sp_ThongKeMonBanChay(''2026-12-31'', ''2026-11-01'', 1)');

-- =====================================================================
-- 3. THỦ TỤC THÊM / SỬA / XÓA MÓN
-- =====================================================================
CALL kt_Thu('Thêm món hợp lệ',                 'CALL sp_ThemMon(''Trà chanh giã tay'', 30000, 6, ''Available'', ''Món mới, Healthy'', @mon_moi)');
SELECT @mon_moi AS MaMonVuaThem;
SELECT * FROM MENU_ITEM_TAG WHERE ItemID = @mon_moi;

CALL kt_Thu('Thêm món: tên trống',             'CALL sp_ThemMon(''   '', 30000, 6, '''', '''', @x)');
CALL kt_Thu('Thêm món: giá bằng 0',            'CALL sp_ThemMon(''Món thử'', 0, 6, '''', '''', @x)');
CALL kt_Thu('Thêm món: giá lẻ 25.500đ',        'CALL sp_ThemMon(''Món thử'', 25500, 6, '''', '''', @x)');
CALL kt_Thu('Thêm món: trùng tên (khác hoa thường)', 'CALL sp_ThemMon(''cà phê muối'', 30000, 5, '''', '''', @x)');
CALL kt_Thu('Thêm món: chọn nhóm lớn Đồ uống', 'CALL sp_ThemMon(''Món thử'', 30000, 2, '''', '''', @x)');

SET @lenh = CONCAT('CALL sp_CapNhatMon(', @mon_moi, ', ''Trà chanh giã tay'', 32000, 6, ''Available'', ''Món mới'')');
CALL kt_Thu('Sửa món vừa thêm: giá 32.000đ, bỏ nhãn Healthy', @lenh);
SELECT ItemID, ItemName, UnitPrice FROM MENU_ITEM WHERE ItemID = @mon_moi;

CALL kt_Thu('Xóa món đã bán (Cà phê sữa đá)',  'CALL sp_XoaMon(6)');
SET @lenh = CONCAT('CALL sp_XoaMon(', @mon_moi, ')');
CALL kt_Thu('Xóa món vừa thêm (chưa bán)',     @lenh);

-- =====================================================================
-- 4. TRIGGER NHÓM T1 + T2: GỌI MÓN
-- =====================================================================
-- Trước: ORD00010 có SubTotal = 208.000
SELECT OrderID, OrderStatus, SubTotal FROM ORDER_TICKET WHERE OrderID = 'ORD00010';

-- LineNo = 0 và UnitPrice = 0 nghĩa là "để trigger tự điền"
CALL kt_Thu('Gọi thêm 2 Bạc xỉu cho ORD00010',
            'INSERT INTO ORDER_LINE (OrderID, LineNo, Quantity, UnitPrice, ItemID) VALUES (''ORD00010'', 0, 2, 0, 7)');
-- Sau: dòng số 3, giá 32.000, SubTotal = 272.000
SELECT * FROM ORDER_LINE WHERE OrderID = 'ORD00010';
SELECT OrderID, SubTotal FROM ORDER_TICKET WHERE OrderID = 'ORD00010';

CALL kt_Thu('Gọi món đang tạm ngưng (Sinh tố bơ)',
            'INSERT INTO ORDER_LINE (OrderID, LineNo, Quantity, UnitPrice, ItemID) VALUES (''ORD00010'', 0, 1, 0, 11)');
CALL kt_Thu('Gọi món vào đơn đã thanh toán ORD00001',
            'INSERT INTO ORDER_LINE (OrderID, LineNo, Quantity, UnitPrice, ItemID) VALUES (''ORD00001'', 0, 1, 0, 6)');
CALL kt_Thu('Xóa món khỏi đơn đã thanh toán ORD00001',
            'DELETE FROM ORDER_LINE WHERE OrderID = ''ORD00001'' AND LineNo = 1');
CALL kt_Thu('Số lượng bằng 0 (CHECK chk_line_qty)',
            'INSERT INTO ORDER_LINE (OrderID, LineNo, Quantity, UnitPrice, ItemID) VALUES (''ORD00010'', 0, 0, 0, 6)');

CALL kt_Thu('Bỏ 2 Bạc xỉu vừa gọi',            'DELETE FROM ORDER_LINE WHERE OrderID = ''ORD00010'' AND LineNo = 3');
-- SubTotal về lại 208.000
SELECT OrderID, SubTotal FROM ORDER_TICKET WHERE OrderID = 'ORD00010';

-- =====================================================================
-- 5. TRIGGER NHÓM T4 + T3: KHUYẾN MÃI VÀ THANH TOÁN
-- =====================================================================
CALL kt_Thu('Áp khuyến mãi đã hết hạn (Khai trương 15-20/11)',
            'INSERT INTO APPLIES_PROMO (OrderID, PromoID) VALUES (''ORD00010'', 2)');
CALL kt_Thu('Áp khuyến mãi 10% cho ORD00010',
            'INSERT INTO APPLIES_PROMO (OrderID, PromoID) VALUES (''ORD00010'', 1)');
-- DiscountAmount = 20.800
SELECT * FROM APPLIES_PROMO WHERE OrderID = 'ORD00010';

CALL kt_Thu('Thanh toán ORD00010 (khách vãng lai, bàn 6)',
            'INSERT INTO INVOICE (PaymentMethod, OrderID, CashierID) VALUES (''Cash'', ''ORD00010'', ''EMP005'')');
CALL kt_Thu('Thanh toán ORD00009 (khách CUS002, bàn 1)',
            'INSERT INTO INVOICE (PaymentMethod, OrderID, CashierID) VALUES (''QR'', ''ORD00009'', ''EMP006'')');
-- FinalAmount: ORD00010 = 187.200 ; ORD00009 = 64.000
SELECT InvoiceID, OrderID, FinalAmount FROM INVOICE WHERE OrderID IN ('ORD00009', 'ORD00010');
-- Hai đơn chuyển Completed, bàn 1 và 6 trở về Empty
SELECT OrderID, OrderStatus FROM ORDER_TICKET WHERE OrderID IN ('ORD00009', 'ORD00010');
SELECT TableID, TableStatus FROM DINING_TABLE WHERE TableID IN (1, 6);
-- CUS002: 102.000 + 64.000 = 166.000đ -> 16 điểm
SELECT CustomerID, CustomerName, TotalPoints FROM CUSTOMER WHERE CustomerID = 'CUS002';

CALL kt_Thu('Lập hóa đơn cho đơn đã hủy ORD00006',
            'INSERT INTO INVOICE (PaymentMethod, OrderID, CashierID) VALUES (''Cash'', ''ORD00006'', ''EMP005'')');
CALL kt_Thu('Lập hóa đơn lần 2 cho ORD00001',
            'INSERT INTO INVOICE (PaymentMethod, OrderID, CashierID) VALUES (''Cash'', ''ORD00001'', ''EMP005'')');

-- =====================================================================
-- 6. TRIGGER NHÓM T5: ĐƠN HÀNG VÀ BÀN
-- =====================================================================
CALL kt_Thu('Mở đơn mới tại bàn 11 (đang Reserved)',
            'INSERT INTO ORDER_TICKET (OrderType, CustomerID, TableID, WaiterID) VALUES (''Dine-in'', ''CUS003'', 11, ''EMP012'')');
SELECT TableID, TableStatus FROM DINING_TABLE WHERE TableID = 11;   -- Occupied
CALL kt_Thu('Mở thêm đơn ở bàn 11 đang có khách',
            'INSERT INTO ORDER_TICKET (OrderType, TableID, WaiterID) VALUES (''Dine-in'', 11, ''EMP012'')');
CALL kt_Thu('Đơn mang đi nhưng lại chọn bàn (CHECK chk_order_table)',
            'INSERT INTO ORDER_TICKET (OrderType, TableID) VALUES (''Takeaway'', 2)');
SET @don_moi = (SELECT MAX(OrderID) FROM ORDER_TICKET);
SET @lenh = CONCAT('UPDATE ORDER_TICKET SET OrderStatus = ''Completed'' WHERE OrderID = ''', @don_moi, '''');
CALL kt_Thu('Tự đổi đơn sang Completed mà không thanh toán', @lenh);
SET @lenh = CONCAT('UPDATE ORDER_TICKET SET OrderStatus = ''Cancelled'' WHERE OrderID = ''', @don_moi, '''');
CALL kt_Thu('Hủy đơn vừa mở', @lenh);
SELECT TableID, TableStatus FROM DINING_TABLE WHERE TableID = 11;   -- Empty
CALL kt_Thu('Mở lại đơn đã hủy',
            'UPDATE ORDER_TICKET SET OrderStatus = ''Pending'' WHERE OrderID = ''ORD00006''');

-- =====================================================================
-- 7. TRIGGER NHÓM T6: RÀNG BUỘC NGỮ NGHĨA CÒN LẠI
-- =====================================================================
CALL kt_Thu('Nhân viên tự giám sát mình',
            'UPDATE EMPLOYEE SET SupervisorID = ''EMP005'' WHERE EmpID = ''EMP005''');
CALL kt_Thu('Danh mục Đồ uống làm con của Cà phê (vòng lặp)',
            'UPDATE CATEGORY SET ParentCategoryID = 5 WHERE CategoryID = 2');
CALL kt_Thu('Hạn sử dụng trước ngày nhập',
            'INSERT INTO CONTAINS_INGREDIENT VALUES (''PO0001'', 3, 5, 30000, ''2026-10-01'')');

-- =====================================================================
-- KẾT QUẢ: cột KetQua phải là "Thành công" cho thao tác hợp lệ
--          và "Bị chặn" kèm thông báo rõ ràng cho thao tác sai.
-- =====================================================================
SELECT * FROM kt_KetQua ORDER BY STT;

DROP PROCEDURE IF EXISTS kt_Thu;
