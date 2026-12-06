-- =====================================================================
--  BTL2 - DEMO PHẦN 1: các ràng buộc hoạt động thế nào (dùng khi thuyết trình)
--
--  Chạy bằng sManager (hoặc root), SAU file 01 và 02.
--  Chạy TỪNG CÂU: bôi đen một câu rồi bấm nút tia sét. Câu ghi "SAI CỐ Ý" sẽ
--  báo lỗi đỏ: đó chính là điều muốn cho thầy thấy (MySQL tự chặn dữ liệu sai).
--  Bấm chạy cả file thì Workbench dừng ở câu lỗi đầu tiên (mục 5).
--
--  Từ mục 3 đến mục 13, mọi thay đổi nằm trong một giao dịch và bị hủy bằng
--  ROLLBACK ở cuối, nên dữ liệu trở về như cũ (trừ bộ đếm AUTO_INCREMENT, mục 14).
--  Các con số "Mong đợi" đúng khi chạy lần đầu sau khi dựng lại dữ liệu bằng 01 và 02.
-- =====================================================================
SET NAMES utf8mb4;
USE restaurant_cafe;

-- 1. Xem cấu trúc
SHOW TABLES;                       -- 25 bảng
DESCRIBE MENU_ITEM;                -- tên cột, kiểu, có được NULL, khóa, giá trị mặc định
SHOW CREATE TABLE ORDER_TICKET;    -- toàn bộ lệnh tạo bảng, kể cả các ràng buộc (cột thứ 2)

-- 2. Khóa ngoại nối các bảng: JOIN theo cặp khóa ngoại = khóa chính
SELECT o.OrderID, o.OrderType, cu.CustomerName, o.TableID, z.ZoneName,
       CONCAT(e.LastName, ' ', e.FirstName) AS PhucVu
FROM ORDER_TICKET o
LEFT JOIN CUSTOMER cu    ON cu.CustomerID = o.CustomerID
LEFT JOIN DINING_TABLE t ON t.TableID = o.TableID
LEFT JOIN ZONE z         ON z.ZoneID = t.ZoneID
LEFT JOIN EMPLOYEE e     ON e.EmpID = o.WaiterID
ORDER BY o.OrderID;
-- Mong đợi: 10 đơn. Đơn mang đi có TableID NULL; khách vãng lai có CustomerName NULL.

-- Bắt đầu giao dịch: từ đây mọi thay đổi chỉ là tạm, ROLLBACK ở cuối sẽ hủy hết
START TRANSACTION;

-- 3. Khóa chính tự tăng + DEFAULT: không ghi TableID và TableStatus
INSERT INTO DINING_TABLE (Capacity, ZoneID) VALUES (4, 1);
SELECT * FROM DINING_TABLE WHERE TableID = LAST_INSERT_ID();
-- Mong đợi: TableID = 13 (MySQL tự cấp), TableStatus = 'Empty' (giá trị mặc định)

-- 4. Khóa chính có tiền tố + DEFAULT: không ghi CustomerID, Tier, TotalPoints
INSERT INTO CUSTOMER (CustomerName, Phone) VALUES ('Khách Demo', '0901234567');
SELECT * FROM CUSTOMER WHERE Phone = '0901234567';
-- Mong đợi: CustomerID = 'CUS007' (trigger cấp), Tier = 'Member', TotalPoints = 0

-- 5. CHECK trên 1 cột: số ghế phải từ 1 đến 20 (SAI CỐ Ý)
INSERT INTO DINING_TABLE (Capacity, ZoneID) VALUES (25, 1);
-- Mong đợi: Error 3819: Check constraint 'chk_table_capacity' is violated.

-- 6. CHECK trên 2 cột: phải đủ 18 tuổi khi vào làm (SAI CỐ Ý)
INSERT INTO EMPLOYEE (LastName, FirstName, BirthDate, HireDate, BaseSalary, Role)
VALUES ('Nguyễn Văn', 'Nhỏ', '2012-05-01', '2026-12-01', 5000000, 'Waiter');
-- Mong đợi: Error 3819: Check constraint 'chk_emp_age' is violated.

-- 7. CHECK trên 2 cột: đơn mang đi thì không được có bàn (SAI CỐ Ý)
INSERT INTO ORDER_TICKET (OrderType, TableID) VALUES ('Takeaway', 2);
-- Mong đợi: Error 3819: Check constraint 'chk_order_table' is violated.

-- 8. UNIQUE: số điện thoại khách không được trùng (SAI CỐ Ý)
INSERT INTO CUSTOMER (CustomerName, Phone) VALUES ('Trùng số', '0905111222');
-- Mong đợi: Error 1062: Duplicate entry '0905111222' for key 'CUSTOMER.uq_customer_phone'

-- 9. NOT NULL: giá món không được để trống (SAI CỐ Ý)
INSERT INTO MENU_ITEM (ItemName, UnitPrice, CategoryID) VALUES ('Món thiếu giá', NULL, 5);
-- Mong đợi: Error 1048: Column 'UnitPrice' cannot be null

-- 10. Khóa ngoại khi thêm: khu số 99 không tồn tại (SAI CỐ Ý)
INSERT INTO DINING_TABLE (Capacity, ZoneID) VALUES (4, 99);
-- Mong đợi: Error 1452: Cannot add or update a child row: a foreign key constraint fails

-- 11. Khóa ngoại ON DELETE RESTRICT: không xóa được món đã bán (SAI CỐ Ý)
DELETE FROM MENU_ITEM WHERE ItemID = 6;
-- Mong đợi: Error 1451: Cannot delete or update a parent row: a foreign key constraint fails

-- 12. ON DELETE CASCADE và SET NULL: xóa nhân viên phục vụ EMP014
SELECT * FROM EMPLOYEE_PHONE WHERE EmpID = 'EMP014';                   -- 1 số điện thoại
SELECT OrderID, WaiterID FROM ORDER_TICKET WHERE OrderID = 'ORD00005';  -- WaiterID = EMP014
DELETE FROM EMPLOYEE WHERE EmpID = 'EMP014';
SELECT * FROM EMPLOYEE_PHONE WHERE EmpID = 'EMP014';                   -- 0 dòng: CASCADE xóa theo
SELECT * FROM WAITER WHERE EmpID = 'EMP014';                           -- 0 dòng: CASCADE xóa theo
SELECT OrderID, WaiterID FROM ORDER_TICKET WHERE OrderID = 'ORD00005';  -- WaiterID = NULL: SET NULL

-- 13. Cột sinh tự động: LineTotal = Quantity * UnitPrice
--     (LineNo = 0 và UnitPrice = 0 nghĩa là để trigger của Phần 2 tự điền)
INSERT INTO ORDER_LINE (OrderID, LineNo, Quantity, UnitPrice, ItemID) VALUES ('ORD00010', 0, 3, 0, 7);
SELECT LineNo, Quantity, UnitPrice, LineTotal FROM ORDER_LINE WHERE OrderID = 'ORD00010';
-- Mong đợi: dòng số 3: 3 x 32000 = 96000
UPDATE ORDER_LINE SET LineTotal = 1 WHERE OrderID = 'ORD00010' AND LineNo = 3;   -- (SAI CỐ Ý)
-- Mong đợi: Error 3105: The value specified for generated column 'LineTotal' ... is not allowed.

-- Hủy toàn bộ thay đổi từ mục 3
ROLLBACK;
SELECT COUNT(*) AS SoBan FROM DINING_TABLE;                        -- lại 12
SELECT EmpID, LastName, FirstName FROM EMPLOYEE WHERE EmpID = 'EMP014'; -- nhân viên đã quay lại

-- 14. AUTO_INCREMENT không lùi lại sau ROLLBACK
START TRANSACTION;
INSERT INTO DINING_TABLE (Capacity, ZoneID) VALUES (4, 1);
SELECT LAST_INSERT_ID() AS MaBanMoi;
-- Mong đợi: 15, không phải 13. Số 13 đã cấp cho bàn ở mục 3; số 14 bị câu lỗi khóa ngoại
-- ở mục 10 chiếm (câu lỗi CHECK ở mục 5 thì không làm mất số). ROLLBACK không trả lại các số này.
ROLLBACK;
-- Còn mã có tiền tố thì lùi theo, vì bộ đếm ID_SEQUENCE là dữ liệu bình thường nằm trong giao dịch:
-- thêm lại khách bây giờ vẫn nhận CUS007.
