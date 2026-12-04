-- =====================================================================
--  BTL2 - HỆ CƠ SỞ DỮ LIỆU (CO2013) - NHÓM 3
--  Đề tài: Restaurant and Café Management (dựa trên BTL1)
--  PHẦN 1: TẠO BẢNG (4.1) + CHÈN DỮ LIỆU (4.2) + TẠO USER sManager (6.2)
--  Hệ quản trị: MySQL 8.0.16 trở lên (bản cũ hơn sẽ BỎ QUA ràng buộc CHECK)
--
--  Cách chạy: mở file trong MySQL Workbench bằng tài khoản root (DBA),
--  bấm biểu tượng tia sét (Execute all). Chạy lại bao nhiêu lần cũng được
--  vì đầu file xóa CSDL cũ rồi tạo lại từ đầu.
--
--  ⚠ KHÔNG chạy file này bằng sManager: sManager không có quyền tạo trigger
--  (lỗi 1419) và không được tạo user. Câu lệnh đầu tiên bên dưới chỉ root
--  chạy được, nên nếu lỡ mở bằng sManager thì file dừng ngay, chưa xóa gì.
-- =====================================================================

-- Kiểm tra quyền: câu này cần quyền CREATE USER (chỉ DBA có).
-- Chạy bằng sManager sẽ báo "Access denied ... CREATE USER" và dừng tại đây.
DROP USER IF EXISTS 'sManager'@'localhost';

-- Workbench mặc định bật "safe update mode", chặn các câu UPDATE không có
-- WHERE theo khóa chính. Cuối file có vài câu UPDATE tính cột dẫn xuất nên tắt nó.
SET SQL_SAFE_UPDATES = 0;

DROP DATABASE IF EXISTS restaurant_cafe;
SET NAMES utf8mb4;   -- gửi chữ tiếng Việt đúng bảng mã, kể cả khi chạy bằng dòng lệnh mysql
CREATE DATABASE restaurant_cafe CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;  -- utf8mb4: lưu được tiếng Việt có dấu
USE restaurant_cafe;


-- =====================================================================
--  A. BẢNG PHỤ ĐỂ SINH MÃ CÓ TIỀN TỐ (EMP001, CUS001, ORD00001, ...)
--  MySQL chỉ tự tăng được số (AUTO_INCREMENT), không tự tăng được chuỗi.
--  Vì vậy mỗi loại mã có một dòng "bộ đếm" ở đây; khi chèn một dòng mới,
--  trigger tăng bộ đếm lên 1 rồi ghép tiền tố + số (đệm số 0 bên trái).
--  Ưu điểm so với cách lấy MAX(mã)+1: mã đã xóa không bị cấp lại.
-- =====================================================================
CREATE TABLE ID_SEQUENCE (
    SeqName   VARCHAR(30) PRIMARY KEY,          -- tên bảng dùng bộ đếm
    Prefix    VARCHAR(5)  NOT NULL UNIQUE,      -- tiền tố: EMP, CUS, ...
    NumWidth  TINYINT     NOT NULL DEFAULT 3,   -- số chữ số: 3 -> 001
    LastNo    INT         NOT NULL DEFAULT 0,   -- số đã cấp gần nhất
    CONSTRAINT chk_seq_width  CHECK (NumWidth BETWEEN 3 AND 8),
    CONSTRAINT chk_seq_lastno CHECK (LastNo >= 0)
);


-- =====================================================================
--  B. PHÂN HỆ NHÂN SỰ - TÀI KHOẢN - CA LÀM VIỆC
-- =====================================================================

-- 1. EMPLOYEE: FullName và Address (thuộc tính phức hợp) đã tách thành các cột đơn.
--    YearsOfService (dẫn xuất) KHÔNG lưu vì nó đổi theo ngày hiện tại -> tính khi truy vấn.
CREATE TABLE EMPLOYEE (
    EmpID        VARCHAR(10)   NOT NULL DEFAULT '',     -- trigger tự sinh EMP001...
    LastName     VARCHAR(50)   NOT NULL,                -- họ và tên đệm: 'Nguyễn Văn'
    FirstName    VARCHAR(20)   NOT NULL,                -- tên: 'An'
    BirthDate    DATE          NOT NULL,
    HireDate     DATE          NOT NULL DEFAULT (CURRENT_DATE),
    BaseSalary   DECIMAL(12,0) NOT NULL,                -- đơn vị VNĐ
    Street       VARCHAR(100),
    Ward         VARCHAR(50),
    District     VARCHAR(50),
    Role         VARCHAR(10)   NOT NULL,
    SupervisorID VARCHAR(10)   NULL,                    -- quan hệ đệ quy SUPERVISES
    CONSTRAINT pk_employee PRIMARY KEY (EmpID),
    CONSTRAINT fk_employee_supervisor FOREIGN KEY (SupervisorID)
        REFERENCES EMPLOYEE(EmpID) ON DELETE SET NULL,
    CONSTRAINT chk_emp_salary CHECK (BaseSalary > 0),                               -- RB ngữ nghĩa 1
    CONSTRAINT chk_emp_role   CHECK (Role IN ('Manager', 'Cashier', 'Waiter')),
    CONSTRAINT chk_emp_age    CHECK (HireDate >= DATE_ADD(BirthDate, INTERVAL 18 YEAR)) -- RB 2 (2 cột)
);

-- 2. EMPLOYEE_PHONE: thuộc tính đa trị PhoneNumbers
CREATE TABLE EMPLOYEE_PHONE (
    EmpID       VARCHAR(10) NOT NULL,
    PhoneNumber VARCHAR(10) NOT NULL,
    CONSTRAINT pk_emp_phone PRIMARY KEY (EmpID, PhoneNumber),
    CONSTRAINT fk_emp_phone_emp FOREIGN KEY (EmpID)
        REFERENCES EMPLOYEE(EmpID) ON DELETE CASCADE,
    CONSTRAINT chk_emp_phone CHECK (PhoneNumber REGEXP '^0[0-9]{9}$')  -- 10 số, bắt đầu bằng 0
);

-- 3. USER_ACCOUNT: quan hệ 1:1 HAS_ACCOUNT -> EmpID là khóa ngoại UNIQUE + NOT NULL
CREATE TABLE USER_ACCOUNT (
    Username      VARCHAR(30)  NOT NULL,
    PasswordHash  VARCHAR(255) NOT NULL,
    AccountStatus VARCHAR(10)  NOT NULL DEFAULT 'Active',
    EmpID         VARCHAR(10)  NOT NULL,
    CONSTRAINT pk_user_account PRIMARY KEY (Username),
    CONSTRAINT uq_user_account_emp UNIQUE (EmpID),               -- mỗi nhân viên tối đa 1 tài khoản
    CONSTRAINT fk_user_account_emp FOREIGN KEY (EmpID)
        REFERENCES EMPLOYEE(EmpID) ON DELETE CASCADE,
    CONSTRAINT chk_account_status CHECK (AccountStatus IN ('Active', 'Locked'))
);

-- 4-6. Ba lớp con (ánh xạ theo option 8A: mỗi lớp con một bảng, khóa chính = EmpID)
CREATE TABLE MANAGER (
    EmpID     VARCHAR(10)   NOT NULL,
    Allowance DECIMAL(12,0) NOT NULL DEFAULT 0,             -- phụ cấp
    CONSTRAINT pk_manager PRIMARY KEY (EmpID),
    CONSTRAINT fk_manager_emp FOREIGN KEY (EmpID)
        REFERENCES EMPLOYEE(EmpID) ON DELETE CASCADE,
    CONSTRAINT chk_manager_allowance CHECK (Allowance >= 0)
);

CREATE TABLE CASHIER (
    EmpID     VARCHAR(10) NOT NULL,
    CounterNo TINYINT     NOT NULL,                         -- số quầy thu ngân
    CONSTRAINT pk_cashier PRIMARY KEY (EmpID),
    CONSTRAINT fk_cashier_emp FOREIGN KEY (EmpID)
        REFERENCES EMPLOYEE(EmpID) ON DELETE CASCADE,
    CONSTRAINT chk_cashier_counter CHECK (CounterNo BETWEEN 1 AND 10)
);

CREATE TABLE WAITER (
    EmpID        VARCHAR(10) NOT NULL,
    AssignedArea VARCHAR(50) NOT NULL,                      -- khu vực phụ trách
    CONSTRAINT pk_waiter PRIMARY KEY (EmpID),
    CONSTRAINT fk_waiter_emp FOREIGN KEY (EmpID)
        REFERENCES EMPLOYEE(EmpID) ON DELETE CASCADE
);

-- 7. WORK_SHIFT: khóa chính tự tăng kiểu số
CREATE TABLE WORK_SHIFT (
    ShiftID   INT         NOT NULL AUTO_INCREMENT,
    ShiftName VARCHAR(30) NOT NULL,
    StartTime TIME        NOT NULL,
    EndTime   TIME        NOT NULL,
    CONSTRAINT pk_work_shift PRIMARY KEY (ShiftID),
    CONSTRAINT uq_shift_name UNIQUE (ShiftName),
    CONSTRAINT chk_shift_time CHECK (EndTime > StartTime)                -- RB 3 (2 cột)
);

-- 8. WORKS_IN: quan hệ M:N, WorkDate nằm trong khóa chính
CREATE TABLE WORKS_IN (
    EmpID    VARCHAR(10) NOT NULL,
    ShiftID  INT         NOT NULL,
    WorkDate DATE        NOT NULL,
    CONSTRAINT pk_works_in PRIMARY KEY (EmpID, ShiftID, WorkDate),
    CONSTRAINT fk_works_in_emp FOREIGN KEY (EmpID)
        REFERENCES EMPLOYEE(EmpID) ON DELETE CASCADE,
    CONSTRAINT fk_works_in_shift FOREIGN KEY (ShiftID)
        REFERENCES WORK_SHIFT(ShiftID) ON DELETE RESTRICT
);


-- =====================================================================
--  C. PHÂN HỆ KHÔNG GIAN QUÁN - THỰC ĐƠN
-- =====================================================================

-- 9. ZONE
CREATE TABLE ZONE (
    ZoneID   INT         NOT NULL AUTO_INCREMENT,
    ZoneName VARCHAR(50) NOT NULL,
    CONSTRAINT pk_zone PRIMARY KEY (ZoneID),
    CONSTRAINT uq_zone_name UNIQUE (ZoneName)
);

-- 10. DINING_TABLE
CREATE TABLE DINING_TABLE (
    TableID     INT         NOT NULL AUTO_INCREMENT,
    Capacity    TINYINT     NOT NULL,
    TableStatus VARCHAR(10) NOT NULL DEFAULT 'Empty',
    ZoneID      INT         NOT NULL,
    CONSTRAINT pk_dining_table PRIMARY KEY (TableID),
    CONSTRAINT fk_table_zone FOREIGN KEY (ZoneID)
        REFERENCES ZONE(ZoneID) ON DELETE RESTRICT,
    CONSTRAINT chk_table_capacity CHECK (Capacity BETWEEN 1 AND 20),      -- giống ví dụ [1, 20] của đề
    CONSTRAINT chk_table_status   CHECK (TableStatus IN ('Empty', 'Occupied', 'Reserved'))
);

-- 11. CATEGORY: quan hệ đệ quy PARENT_CATEGORY qua ParentCategoryID
CREATE TABLE CATEGORY (
    CategoryID       INT         NOT NULL AUTO_INCREMENT,
    CategoryName     VARCHAR(50) NOT NULL,
    ParentCategoryID INT         NULL,
    CONSTRAINT pk_category PRIMARY KEY (CategoryID),
    CONSTRAINT uq_category_name UNIQUE (CategoryName),
    CONSTRAINT fk_category_parent FOREIGN KEY (ParentCategoryID)
        REFERENCES CATEGORY(CategoryID) ON DELETE SET NULL
);

-- 12. MENU_ITEM
CREATE TABLE MENU_ITEM (
    ItemID     INT           NOT NULL AUTO_INCREMENT,
    ItemName   VARCHAR(100)  NOT NULL,
    UnitPrice  DECIMAL(10,0) NOT NULL,
    Status     VARCHAR(12)   NOT NULL DEFAULT 'Available',
    CategoryID INT           NOT NULL,
    CONSTRAINT pk_menu_item PRIMARY KEY (ItemID),
    CONSTRAINT uq_menu_item_name UNIQUE (ItemName),
    CONSTRAINT fk_menu_item_category FOREIGN KEY (CategoryID)
        REFERENCES CATEGORY(CategoryID) ON DELETE RESTRICT,
    CONSTRAINT chk_item_price  CHECK (UnitPrice > 0),                                 -- RB 1
    CONSTRAINT chk_item_status CHECK (Status IN ('Available', 'Unavailable'))
);

-- 13. MENU_ITEM_TAG: thuộc tính đa trị ItemTags
CREATE TABLE MENU_ITEM_TAG (
    ItemID INT         NOT NULL,
    Tag    VARCHAR(30) NOT NULL,
    CONSTRAINT pk_menu_item_tag PRIMARY KEY (ItemID, Tag),
    CONSTRAINT fk_item_tag_item FOREIGN KEY (ItemID)
        REFERENCES MENU_ITEM(ItemID) ON DELETE CASCADE
);


-- =====================================================================
--  D. PHÂN HỆ BÁN HÀNG - KHUYẾN MÃI - THANH TOÁN
-- =====================================================================

-- 14. CUSTOMER
--     TotalPoints (dẫn xuất) được LƯU để màn hình khách hàng đọc nhanh;
--     quy ước: 1 điểm cho mỗi 10.000đ đã thanh toán.
CREATE TABLE CUSTOMER (
    CustomerID   VARCHAR(10)  NOT NULL DEFAULT '',     -- trigger tự sinh CUS001...
    CustomerName VARCHAR(100) NOT NULL,
    Phone        VARCHAR(10)  NOT NULL,
    Tier         VARCHAR(10)  NOT NULL DEFAULT 'Member',
    TotalPoints  INT          NOT NULL DEFAULT 0,
    CONSTRAINT pk_customer PRIMARY KEY (CustomerID),
    CONSTRAINT uq_customer_phone UNIQUE (Phone),                  -- tra cứu khách theo SĐT
    CONSTRAINT chk_customer_phone  CHECK (Phone REGEXP '^0[0-9]{9}$'),
    CONSTRAINT chk_customer_tier   CHECK (Tier IN ('Member', 'Silver', 'Gold', 'Diamond')),
    CONSTRAINT chk_customer_points CHECK (TotalPoints >= 0)                           -- RB 1
);

-- 15. ORDER_TICKET
--     SubTotal (dẫn xuất) được LƯU để trigger ở Phần 2 tự cập nhật khi thêm/sửa/xóa món.
--     TableID dùng ON DELETE RESTRICT (BTL1 ghi SET NULL), vì:
--       (1) MySQL không cho cột CHECK nằm trong khóa ngoại có SET NULL/CASCADE;
--       (2) đơn Dine-in mà bị set NULL bàn thì vi phạm chính ràng buộc 5.
CREATE TABLE ORDER_TICKET (
    OrderID     VARCHAR(12)   NOT NULL DEFAULT '',     -- trigger tự sinh ORD00001...
    OrderTime   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    OrderType   VARCHAR(10)   NOT NULL DEFAULT 'Dine-in',
    OrderStatus VARCHAR(10)   NOT NULL DEFAULT 'Pending',
    SubTotal    DECIMAL(12,0) NOT NULL DEFAULT 0,
    CustomerID  VARCHAR(10)   NULL,                    -- NULL = khách vãng lai
    TableID     INT           NULL,                    -- NULL = đơn mang đi
    WaiterID    VARCHAR(10)   NULL,
    CONSTRAINT pk_order_ticket PRIMARY KEY (OrderID),
    CONSTRAINT fk_order_customer FOREIGN KEY (CustomerID)
        REFERENCES CUSTOMER(CustomerID) ON DELETE SET NULL,
    CONSTRAINT fk_order_table FOREIGN KEY (TableID)
        REFERENCES DINING_TABLE(TableID) ON DELETE RESTRICT,
    CONSTRAINT fk_order_waiter FOREIGN KEY (WaiterID)
        REFERENCES WAITER(EmpID) ON DELETE SET NULL,
    CONSTRAINT chk_order_type     CHECK (OrderType IN ('Dine-in', 'Takeaway')),
    CONSTRAINT chk_order_status   CHECK (OrderStatus IN ('Pending', 'Serving', 'Completed', 'Cancelled')),
    CONSTRAINT chk_order_subtotal CHECK (SubTotal >= 0),
    -- RB 5 (2 cột): tại chỗ thì phải có bàn, mang đi thì không có bàn
    CONSTRAINT chk_order_table CHECK (
        (OrderType = 'Dine-in'  AND TableID IS NOT NULL) OR
        (OrderType = 'Takeaway' AND TableID IS NULL)
    )
);

-- 16. ORDER_LINE: thực thể yếu, khóa = (OrderID, LineNo)
--     Bổ sung UnitPrice = giá món TẠI THỜI ĐIỂM GỌI (BTL1 mô tả LineTotal tính theo giá lúc gọi,
--     nên phải lưu lại; nếu sau này quán đổi giá thì đơn cũ không bị sai).
--     LineTotal là cột sinh tự động (generated column) = Quantity * UnitPrice.
CREATE TABLE ORDER_LINE (
    OrderID   VARCHAR(12)   NOT NULL,
    LineNo    SMALLINT      NOT NULL,
    Quantity  SMALLINT      NOT NULL,
    UnitPrice DECIMAL(10,0) NOT NULL,
    LineTotal DECIMAL(12,0) GENERATED ALWAYS AS (Quantity * UnitPrice) STORED,
    Note      VARCHAR(200)  NULL,                       -- ghi chú chế biến: ít đá, không hành...
    ItemID    INT           NOT NULL,
    CONSTRAINT pk_order_line PRIMARY KEY (OrderID, LineNo),
    CONSTRAINT fk_line_order FOREIGN KEY (OrderID)
        REFERENCES ORDER_TICKET(OrderID) ON DELETE CASCADE,
    CONSTRAINT fk_line_item FOREIGN KEY (ItemID)
        REFERENCES MENU_ITEM(ItemID) ON DELETE RESTRICT,
    CONSTRAINT chk_line_no    CHECK (LineNo > 0),
    CONSTRAINT chk_line_qty   CHECK (Quantity > 0),                                   -- RB 6 (phần số lượng)
    CONSTRAINT chk_line_price CHECK (UnitPrice > 0)
);

-- 17. PROMOTION: khóa chính tự tăng kiểu số
CREATE TABLE PROMOTION (
    PromoID         INT           NOT NULL AUTO_INCREMENT,
    PromoName       VARCHAR(100)  NOT NULL,
    DiscountPercent DECIMAL(5,2)  NOT NULL,
    MinOrderValue   DECIMAL(12,0) NOT NULL DEFAULT 0,
    StartDate       DATE          NOT NULL,
    EndDate         DATE          NOT NULL,
    CONSTRAINT pk_promotion PRIMARY KEY (PromoID),
    CONSTRAINT uq_promo_name UNIQUE (PromoName),
    CONSTRAINT chk_promo_percent CHECK (DiscountPercent > 0 AND DiscountPercent <= 100),
    CONSTRAINT chk_promo_min     CHECK (MinOrderValue >= 0),
    CONSTRAINT chk_promo_date    CHECK (EndDate >= StartDate)                         -- RB 3 (2 cột)
);

-- 18. APPLIES_PROMO: quan hệ M:N giữa đơn hàng và khuyến mãi
CREATE TABLE APPLIES_PROMO (
    OrderID        VARCHAR(12)   NOT NULL,
    PromoID        INT           NOT NULL,
    DiscountAmount DECIMAL(12,0) NOT NULL DEFAULT 0,
    CONSTRAINT pk_applies_promo PRIMARY KEY (OrderID, PromoID),
    CONSTRAINT fk_applies_order FOREIGN KEY (OrderID)
        REFERENCES ORDER_TICKET(OrderID) ON DELETE CASCADE,
    CONSTRAINT fk_applies_promo FOREIGN KEY (PromoID)
        REFERENCES PROMOTION(PromoID) ON DELETE RESTRICT,
    CONSTRAINT chk_discount_amount CHECK (DiscountAmount >= 0)
);

-- 19. INVOICE: quan hệ 1:1 GENERATES_INVOICE -> OrderID là khóa ngoại UNIQUE + NOT NULL
--     FinalAmount (dẫn xuất) = SubTotal - tổng giảm giá; được LƯU vì hóa đơn đã xuất không được đổi.
CREATE TABLE INVOICE (
    InvoiceID     VARCHAR(12)   NOT NULL DEFAULT '',   -- trigger tự sinh INV00001...
    PaymentTime   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PaymentMethod VARCHAR(10)   NOT NULL DEFAULT 'Cash',
    FinalAmount   DECIMAL(12,0) NOT NULL DEFAULT 0,
    OrderID       VARCHAR(12)   NOT NULL,
    CashierID     VARCHAR(10)   NOT NULL,
    CONSTRAINT pk_invoice PRIMARY KEY (InvoiceID),
    CONSTRAINT uq_invoice_order UNIQUE (OrderID),                   -- mỗi đơn chỉ 1 hóa đơn
    CONSTRAINT fk_invoice_order FOREIGN KEY (OrderID)
        REFERENCES ORDER_TICKET(OrderID) ON DELETE RESTRICT,
    CONSTRAINT fk_invoice_cashier FOREIGN KEY (CashierID)
        REFERENCES CASHIER(EmpID) ON DELETE RESTRICT,
    CONSTRAINT chk_invoice_method CHECK (PaymentMethod IN ('Cash', 'QR', 'Card')),
    CONSTRAINT chk_invoice_amount CHECK (FinalAmount >= 0)
);


-- =====================================================================
--  E. PHÂN HỆ KHO NGUYÊN LIỆU - NHẬP HÀNG
-- =====================================================================

-- 20. INGREDIENT
CREATE TABLE INGREDIENT (
    IngredientID   INT           NOT NULL AUTO_INCREMENT,
    IngredientName VARCHAR(100)  NOT NULL,
    Unit           VARCHAR(10)   NOT NULL,             -- kg, lít
    StockQty       DECIMAL(10,2) NOT NULL DEFAULT 0,
    CONSTRAINT pk_ingredient PRIMARY KEY (IngredientID),
    CONSTRAINT uq_ingredient_name UNIQUE (IngredientName),
    CONSTRAINT chk_ingredient_stock CHECK (StockQty >= 0)                             -- RB 1
);

-- 21. REQUIRES_INGREDIENT: công thức món (định lượng cho 1 phần)
CREATE TABLE REQUIRES_INGREDIENT (
    ItemID       INT           NOT NULL,
    IngredientID INT           NOT NULL,
    RequiredQty  DECIMAL(10,3) NOT NULL,
    CONSTRAINT pk_requires PRIMARY KEY (ItemID, IngredientID),
    CONSTRAINT fk_requires_item FOREIGN KEY (ItemID)
        REFERENCES MENU_ITEM(ItemID) ON DELETE CASCADE,
    CONSTRAINT fk_requires_ingredient FOREIGN KEY (IngredientID)
        REFERENCES INGREDIENT(IngredientID) ON DELETE RESTRICT,
    CONSTRAINT chk_required_qty CHECK (RequiredQty > 0)
);

-- 22. SUPPLIER
CREATE TABLE SUPPLIER (
    SupplierID   VARCHAR(10)  NOT NULL DEFAULT '',     -- trigger tự sinh SUP001...
    SupplierName VARCHAR(100) NOT NULL,
    Phone        VARCHAR(10)  NOT NULL,
    CONSTRAINT pk_supplier PRIMARY KEY (SupplierID),
    CONSTRAINT uq_supplier_name  UNIQUE (SupplierName),
    CONSTRAINT uq_supplier_phone UNIQUE (Phone),
    CONSTRAINT chk_supplier_phone CHECK (Phone REGEXP '^0[0-9]{9}$')
);

-- 23. PURCHASE_ORDER: TotalCost (dẫn xuất) = tổng ImportQty * ImportPrice, được LƯU.
CREATE TABLE PURCHASE_ORDER (
    PurchaseOrderID VARCHAR(10)   NOT NULL DEFAULT '', -- trigger tự sinh PO0001...
    ImportDate      DATE          NOT NULL DEFAULT (CURRENT_DATE),
    TotalCost       DECIMAL(14,0) NOT NULL DEFAULT 0,
    SupplierID      VARCHAR(10)   NOT NULL,
    ManagerID       VARCHAR(10)   NOT NULL,            -- quản lý duyệt phiếu (APPROVES_IMPORT)
    CONSTRAINT pk_purchase_order PRIMARY KEY (PurchaseOrderID),
    CONSTRAINT fk_po_supplier FOREIGN KEY (SupplierID)
        REFERENCES SUPPLIER(SupplierID) ON DELETE RESTRICT,
    CONSTRAINT fk_po_manager FOREIGN KEY (ManagerID)
        REFERENCES MANAGER(EmpID) ON DELETE RESTRICT,
    CONSTRAINT chk_po_total CHECK (TotalCost >= 0)
);

-- 24. CONTAINS_INGREDIENT: chi tiết phiếu nhập (quan hệ M:N)
CREATE TABLE CONTAINS_INGREDIENT (
    PurchaseOrderID VARCHAR(10)   NOT NULL,
    IngredientID    INT           NOT NULL,
    ImportQty       DECIMAL(10,2) NOT NULL,
    ImportPrice     DECIMAL(12,0) NOT NULL,
    ExpiryDate      DATE          NOT NULL,
    CONSTRAINT pk_contains PRIMARY KEY (PurchaseOrderID, IngredientID),
    CONSTRAINT fk_contains_po FOREIGN KEY (PurchaseOrderID)
        REFERENCES PURCHASE_ORDER(PurchaseOrderID) ON DELETE CASCADE,
    CONSTRAINT fk_contains_ingredient FOREIGN KEY (IngredientID)
        REFERENCES INGREDIENT(IngredientID) ON DELETE RESTRICT,
    CONSTRAINT chk_import_qty   CHECK (ImportQty > 0),
    CONSTRAINT chk_import_price CHECK (ImportPrice > 0)                               -- RB 1
);


-- =====================================================================
--  F. CƠ CHẾ SINH MÃ CÓ TIỀN TỐ
--  sp_NextID: tăng bộ đếm của một bảng và trả về mã mới (vd 'EMP015').
--  Mỗi bảng dùng mã chuỗi có 1 trigger BEFORE INSERT gọi thủ tục này.
--  Mã LUÔN do hệ thống cấp: giá trị mã ghi trong câu INSERT (nếu có) bị bỏ qua.
--  (Phần này thuộc yêu cầu 4.1 "khóa chính có tiền tố tự tăng", không tính vào
--   2 thủ tục + 2 trigger của Phần 2.)
-- =====================================================================
DELIMITER $$

CREATE PROCEDURE sp_NextID(IN p_seq_name VARCHAR(30), OUT p_new_id VARCHAR(12))
BEGIN
    DECLARE v_prefix VARCHAR(5);
    DECLARE v_width  TINYINT;
    DECLARE v_no     INT;

    -- UPDATE khóa dòng bộ đếm lại -> hai người chèn cùng lúc không bị trùng số
    UPDATE ID_SEQUENCE SET LastNo = LastNo + 1 WHERE SeqName = p_seq_name;

    SELECT Prefix, NumWidth, LastNo INTO v_prefix, v_width, v_no
    FROM ID_SEQUENCE WHERE SeqName = p_seq_name;

    IF v_prefix IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chưa khai báo bộ đếm mã cho bảng này trong ID_SEQUENCE';
    END IF;

    SET p_new_id = CONCAT(v_prefix, LPAD(v_no, v_width, '0'));   -- 'EMP' + '015'
END$$

CREATE TRIGGER trg_EMPLOYEE_GenID BEFORE INSERT ON EMPLOYEE
FOR EACH ROW
BEGIN
    DECLARE v_id VARCHAR(12);
    CALL sp_NextID('EMPLOYEE', v_id);
    SET NEW.EmpID = v_id;
END$$

CREATE TRIGGER trg_CUSTOMER_GenID BEFORE INSERT ON CUSTOMER
FOR EACH ROW
BEGIN
    DECLARE v_id VARCHAR(12);
    CALL sp_NextID('CUSTOMER', v_id);
    SET NEW.CustomerID = v_id;
END$$

CREATE TRIGGER trg_SUPPLIER_GenID BEFORE INSERT ON SUPPLIER
FOR EACH ROW
BEGIN
    DECLARE v_id VARCHAR(12);
    CALL sp_NextID('SUPPLIER', v_id);
    SET NEW.SupplierID = v_id;
END$$

CREATE TRIGGER trg_ORDER_TICKET_GenID BEFORE INSERT ON ORDER_TICKET
FOR EACH ROW
BEGIN
    DECLARE v_id VARCHAR(12);
    CALL sp_NextID('ORDER_TICKET', v_id);
    SET NEW.OrderID = v_id;
END$$

CREATE TRIGGER trg_INVOICE_GenID BEFORE INSERT ON INVOICE
FOR EACH ROW
BEGIN
    DECLARE v_id VARCHAR(12);
    CALL sp_NextID('INVOICE', v_id);
    SET NEW.InvoiceID = v_id;
END$$

CREATE TRIGGER trg_PURCHASE_ORDER_GenID BEFORE INSERT ON PURCHASE_ORDER
FOR EACH ROW
BEGIN
    DECLARE v_id VARCHAR(12);
    CALL sp_NextID('PURCHASE_ORDER', v_id);
    SET NEW.PurchaseOrderID = v_id;
END$$

DELIMITER ;


-- =====================================================================
--  G. CHÈN DỮ LIỆU (4.2)
--  Thứ tự: bảng cha trước, bảng con sau. Các bảng dùng mã tiền tố KHÔNG ghi
--  cột mã trong INSERT; mã được cấp theo thứ tự chèn (EMP001, EMP002, ...),
--  nên các bảng con phía sau tham chiếu thẳng 'EMP001', 'ORD00001', ...
-- =====================================================================

INSERT INTO ID_SEQUENCE (SeqName, Prefix, NumWidth) VALUES
('EMPLOYEE',       'EMP', 3),
('CUSTOMER',       'CUS', 3),
('SUPPLIER',       'SUP', 3),
('ORDER_TICKET',   'ORD', 5),
('INVOICE',        'INV', 5),
('PURCHASE_ORDER', 'PO',  4);

-- ---------- Nhân viên: 4 quản lý, 4 thu ngân, 6 phục vụ ----------
-- Người giám sát phải được chèn TRƯỚC người được giám sát (khóa ngoại SupervisorID).
INSERT INTO EMPLOYEE (LastName, FirstName, BirthDate, HireDate, BaseSalary, Street, Ward, District, Role, SupervisorID) VALUES
('Trần Quốc',   'Bảo',    '1985-03-12', '2018-05-02', 25000000, '268 Lý Thường Kiệt', 'Phường 14',    'Quận 10',       'Manager', NULL),     -- EMP001 quản lý cửa hàng
('Lê Thị Thu',  'Hà',     '1990-07-21', '2019-08-15', 18000000, '45 Nguyễn Tri Phương','Phường 8',    'Quận 5',        'Manager', 'EMP001'), -- EMP002 quản lý ca sáng
('Phạm Minh',   'Khoa',   '1992-11-05', '2020-02-10', 17000000, '12 Trần Hưng Đạo',   'Phường Cầu Kho','Quận 1',       'Manager', 'EMP001'), -- EMP003 quản lý ca tối
('Võ Thanh',    'Tâm',    '1988-01-30', '2021-06-01', 16500000, '90 Âu Cơ',           'Phường 9',     'Quận Tân Bình', 'Manager', 'EMP001'), -- EMP004 quản lý kho
('Nguyễn Thị',  'Lan',    '1998-04-18', '2021-09-01',  9000000, '23 Sư Vạn Hạnh',     'Phường 12',    'Quận 10',       'Cashier', 'EMP002'), -- EMP005
('Đặng Hoàng',  'Nam',    '1999-09-09', '2022-03-15',  8800000, '7 Ba Tháng Hai',     'Phường 11',    'Quận 10',       'Cashier', 'EMP002'), -- EMP006
('Bùi Ngọc',    'Ánh',    '2000-12-01', '2023-01-05',  8500000, '150 Lê Hồng Phong',  'Phường 2',     'Quận 5',        'Cashier', 'EMP003'), -- EMP007
('Huỳnh Gia',   'Huy',    '2001-06-25', '2024-02-20',  8200000, '66 Cách Mạng Tháng Tám','Phường 6',  'Quận 3',        'Cashier', 'EMP003'), -- EMP008
('Phan Văn',    'Lộc',    '2002-02-14', '2022-07-01',  7000000, '19 Thành Thái',      'Phường 14',    'Quận 10',       'Waiter',  'EMP002'), -- EMP009
('Trương Mỹ',   'Linh',   '2003-05-30', '2023-06-12',  6800000, '201 Hòa Hảo',        'Phường 4',     'Quận 10',       'Waiter',  'EMP002'), -- EMP010
('Đỗ Đức',      'Thịnh',  '2001-10-10', '2023-10-02',  6800000, '88 Lạc Long Quân',   'Phường 3',     'Quận 11',       'Waiter',  'EMP003'), -- EMP011
('Lý Bảo',      'Ngọc',   '2004-08-08', '2024-09-01',  6500000, '34 Hùng Vương',      'Phường 9',     'Quận 5',        'Waiter',  'EMP003'), -- EMP012
('Mai Xuân',    'Trường', '2000-03-03', '2024-11-11',  6500000, '5 Cộng Hòa',         'Phường 4',     'Quận Tân Bình', 'Waiter',  'EMP004'), -- EMP013
('Hồ Thị Kim',  'Chi',    '2005-01-20', '2025-03-01',  6200000, '120 Nguyễn Kiệm',    'Phường 3',     'Quận Gò Vấp',   'Waiter',  'EMP004'); -- EMP014

INSERT INTO EMPLOYEE_PHONE (EmpID, PhoneNumber) VALUES
('EMP001', '0903123456'), ('EMP001', '0283865412'),
('EMP002', '0912345678'),
('EMP003', '0938765432'), ('EMP003', '0977001122'),
('EMP004', '0909888777'),
('EMP005', '0868112233'),
('EMP006', '0352456789'),
('EMP007', '0789123987'), ('EMP007', '0901555666'),
('EMP008', '0934222333'),
('EMP009', '0399876543'),
('EMP010', '0707334455'),
('EMP011', '0388665544'),
('EMP012', '0976543210'),
('EMP013', '0918000999'),
('EMP014', '0862777888');

-- Mật khẩu demo của mọi tài khoản: Matkhau@123 (lưu dạng băm SHA-256, không lưu mật khẩu gốc)
INSERT INTO USER_ACCOUNT (Username, PasswordHash, AccountStatus, EmpID) VALUES
('bao.tq',    SHA2('Matkhau@123', 256), 'Active', 'EMP001'),
('ha.ltt',    SHA2('Matkhau@123', 256), 'Active', 'EMP002'),
('khoa.pm',   SHA2('Matkhau@123', 256), 'Active', 'EMP003'),
('tam.vt',    SHA2('Matkhau@123', 256), 'Active', 'EMP004'),
('lan.nt',    SHA2('Matkhau@123', 256), 'Active', 'EMP005'),
('nam.dh',    SHA2('Matkhau@123', 256), 'Active', 'EMP006'),
('anh.bn',    SHA2('Matkhau@123', 256), 'Active', 'EMP007'),
('huy.hg',    SHA2('Matkhau@123', 256), 'Locked', 'EMP008'),   -- đang bị khóa
('loc.pv',    SHA2('Matkhau@123', 256), 'Active', 'EMP009'),
('linh.tm',   SHA2('Matkhau@123', 256), 'Active', 'EMP010');

INSERT INTO MANAGER (EmpID, Allowance) VALUES
('EMP001', 5000000), ('EMP002', 3000000), ('EMP003', 3000000), ('EMP004', 2500000);

INSERT INTO CASHIER (EmpID, CounterNo) VALUES
('EMP005', 1), ('EMP006', 2), ('EMP007', 1), ('EMP008', 2);

INSERT INTO WAITER (EmpID, AssignedArea) VALUES
('EMP009', 'Tầng 1'), ('EMP010', 'Tầng 1'), ('EMP011', 'Tầng 2'),
('EMP012', 'Sân vườn'), ('EMP013', 'Tầng 2'), ('EMP014', 'Phòng VIP');

-- ShiftID tự tăng: 1 = Ca sáng, 2 = Ca chiều, 3 = Ca tối, 4 = Ca hành chính
INSERT INTO WORK_SHIFT (ShiftName, StartTime, EndTime) VALUES
('Ca sáng',       '06:00:00', '12:00:00'),
('Ca chiều',      '12:00:00', '18:00:00'),
('Ca tối',        '18:00:00', '23:00:00'),
('Ca hành chính', '08:00:00', '17:00:00');

INSERT INTO WORKS_IN (EmpID, ShiftID, WorkDate) VALUES
('EMP001', 4, '2026-11-30'), ('EMP001', 4, '2026-12-01'),
('EMP002', 1, '2026-12-01'), ('EMP003', 3, '2026-12-01'),
('EMP005', 1, '2026-12-01'), ('EMP006', 1, '2026-12-01'), ('EMP010', 1, '2026-12-01'),
('EMP007', 2, '2026-12-02'), ('EMP011', 2, '2026-12-02'),
('EMP002', 1, '2026-12-03'), ('EMP005', 1, '2026-12-03'),
('EMP009', 1, '2026-12-03'), ('EMP013', 1, '2026-12-03'),
('EMP008', 3, '2026-12-03'), ('EMP012', 3, '2026-12-03'), ('EMP014', 3, '2026-12-03');

-- ---------- Không gian quán ----------
-- ZoneID tự tăng: 1 Tầng 1, 2 Tầng 2, 3 Sân vườn, 4 Phòng VIP
INSERT INTO ZONE (ZoneName) VALUES ('Tầng 1'), ('Tầng 2'), ('Sân vườn'), ('Phòng VIP');

-- TableID tự tăng 1..12
INSERT INTO DINING_TABLE (Capacity, TableStatus, ZoneID) VALUES
(2,  'Occupied', 1),   -- bàn 1: đang có đơn ORD00009
(4,  'Empty',    1),
(4,  'Empty',    1),
(6,  'Empty',    1),
(4,  'Empty',    2),
(4,  'Occupied', 2),   -- bàn 6: đang có đơn ORD00010
(6,  'Empty',    2),
(8,  'Empty',    2),
(4,  'Empty',    3),
(4,  'Empty',    3),
(10, 'Reserved', 3),   -- bàn 11: khách đặt trước
(12, 'Empty',    4);

-- ---------- Thực đơn ----------
-- Danh mục cha phải chèn trước danh mục con. CategoryID tự tăng 1..8
INSERT INTO CATEGORY (CategoryName, ParentCategoryID) VALUES
('Đồ ăn',              NULL),  -- 1
('Đồ uống',            NULL),  -- 2
('Món chính',          1),     -- 3
('Món khai vị',        1),     -- 4
('Cà phê',             2),     -- 5
('Trà & Trà sữa',      2),     -- 6
('Nước ép & Sinh tố',  2),     -- 7
('Topping',            2);     -- 8

-- ItemID tự tăng 1..14
INSERT INTO MENU_ITEM (ItemName, UnitPrice, Status, CategoryID) VALUES
('Cơm tấm sườn bì chả',       65000, 'Available',   3),  -- 1
('Bò lúc lắc khoai tây',     120000, 'Available',   3),  -- 2
('Mì Ý sốt bò bằm',           85000, 'Available',   3),  -- 3
('Gỏi cuốn tôm thịt',         45000, 'Available',   4),  -- 4
('Khoai tây chiên',           40000, 'Available',   4),  -- 5
('Cà phê sữa đá',             29000, 'Available',   5),  -- 6
('Bạc xỉu',                   32000, 'Available',   5),  -- 7
('Cà phê muối',               35000, 'Available',   5),  -- 8
('Trà đào cam sả',            45000, 'Available',   6),  -- 9
('Trà sữa trân châu',         42000, 'Available',   6),  -- 10
('Sinh tố bơ',                49000, 'Unavailable', 7),  -- 11 tạm ngưng: hết mùa bơ
('Nước ép cam',               39000, 'Available',   7),  -- 12
('Trân châu đen',             10000, 'Available',   8),  -- 13
('Kem cheese',                12000, 'Available',   8);  -- 14

INSERT INTO MENU_ITEM_TAG (ItemID, Tag) VALUES
(1, 'Best-seller'), (1, 'Món Việt'),
(2, 'Món Việt'),
(3, 'Món Âu'),
(4, 'Healthy'),
(6, 'Best-seller'),
(8, 'Món mới'),
(9, 'Best-seller'),
(11, 'Healthy'),
(12, 'Healthy');

-- ---------- Kho nguyên liệu ----------
-- IngredientID tự tăng 1..18; StockQty = tồn kho hiện tại
INSERT INTO INGREDIENT (IngredientName, Unit, StockQty) VALUES
('Cà phê hạt Robusta',  'kg',   12.50),  -- 1
('Sữa đặc',             'kg',    6.20),  -- 2
('Sữa tươi không đường','lít',  18.00),  -- 3
('Đường cát trắng',     'kg',   20.00),  -- 4
('Trà đen',             'kg',    3.40),  -- 5
('Đào ngâm',            'kg',    7.50),  -- 6
('Thịt bò thăn',        'kg',    8.00),  -- 7
('Sườn heo',            'kg',   11.00),  -- 8
('Gạo tấm',             'kg',   35.00),  -- 9
('Khoai tây',           'kg',   16.00),  -- 10
('Mì Ý',                'kg',    6.00),  -- 11
('Tôm sú',              'kg',    3.00),  -- 12
('Bánh tráng',          'kg',    2.00),  -- 13
('Bơ sáp',              'kg',    0.00),  -- 14 hết hàng -> món Sinh tố bơ tạm ngưng
('Cam sành',            'kg',   22.00),  -- 15
('Trân châu đen',       'kg',    6.50),  -- 16
('Kem cheese',          'kg',    3.20),  -- 17
('Muối hồng',           'kg',    1.80);  -- 18

-- Công thức: mọi món đều có ít nhất 1 nguyên liệu (MENU_ITEM tham gia toàn phần)
INSERT INTO REQUIRES_INGREDIENT (ItemID, IngredientID, RequiredQty) VALUES
(1, 9, 0.200), (1, 8, 0.150),                                -- Cơm tấm: gạo, sườn
(2, 7, 0.200), (2, 10, 0.100),                               -- Bò lúc lắc: bò, khoai
(3, 11, 0.150), (3, 7, 0.080),                               -- Mì Ý: mì, bò
(4, 12, 0.060), (4, 13, 0.030),                              -- Gỏi cuốn: tôm, bánh tráng
(5, 10, 0.200),                                              -- Khoai tây chiên
(6, 1, 0.025), (6, 2, 0.030),                                -- Cà phê sữa đá
(7, 1, 0.015), (7, 2, 0.030), (7, 3, 0.080),                 -- Bạc xỉu
(8, 1, 0.025), (8, 3, 0.050), (8, 18, 0.002),                -- Cà phê muối
(9, 5, 0.010), (9, 6, 0.050), (9, 4, 0.020),                 -- Trà đào
(10, 5, 0.010), (10, 3, 0.100), (10, 16, 0.050), (10, 4, 0.020), -- Trà sữa
(11, 14, 0.200), (11, 2, 0.030),                             -- Sinh tố bơ
(12, 15, 0.400),                                             -- Nước ép cam
(13, 16, 0.050),                                             -- Topping trân châu
(14, 17, 0.030);                                             -- Topping kem cheese

-- SUP001..SUP005 (tên nhà cung cấp là tên giả định)
INSERT INTO SUPPLIER (SupplierName, Phone) VALUES
('Công ty TNHH Cà phê Hạt Vàng',           '0283456789'),  -- SUP001 cà phê, sữa đặc
('Công ty CP Thực phẩm Sài Gòn Xanh',      '0287654321'),  -- SUP002 thịt, hải sản
('HTX Nông sản Đà Lạt Tươi',               '0263382233'),  -- SUP003 rau củ quả
('Công ty TNHH Sữa tươi Đồng Xanh',        '0251388899'),  -- SUP004 sữa, kem
('Đại lý Nguyên liệu Pha chế Minh Phát',   '0909345678');  -- SUP005 hàng khô

-- PO0001..PO0005; TotalCost để 0, cuối file sẽ tính
INSERT INTO PURCHASE_ORDER (ImportDate, SupplierID, ManagerID) VALUES
('2026-11-02', 'SUP001', 'EMP004'),
('2026-11-05', 'SUP002', 'EMP004'),
('2026-11-06', 'SUP003', 'EMP001'),
('2026-11-10', 'SUP004', 'EMP004'),
('2026-11-15', 'SUP005', 'EMP001');

-- Hạn sử dụng luôn sau ngày nhập (RB 8)
INSERT INTO CONTAINS_INGREDIENT (PurchaseOrderID, IngredientID, ImportQty, ImportPrice, ExpiryDate) VALUES
('PO0001', 1,  20.00, 180000, '2027-05-02'),
('PO0001', 2,  10.00,  60000, '2027-03-01'),
('PO0002', 7,  15.00, 320000, '2026-11-12'),
('PO0002', 8,  20.00, 140000, '2026-11-12'),
('PO0002', 12,  8.00, 250000, '2026-11-09'),
('PO0003', 10, 30.00,  25000, '2026-11-20'),
('PO0003', 14, 10.00,  60000, '2026-11-13'),
('PO0003', 15, 40.00,  30000, '2026-11-20'),
('PO0004', 3,  50.00,  32000, '2026-11-24'),
('PO0004', 17,  5.00, 150000, '2026-12-10'),
('PO0005', 4,  25.00,  22000, '2027-11-15'),
('PO0005', 5,   5.00, 200000, '2027-11-15'),
('PO0005', 6,  10.00,  90000, '2027-05-15'),
('PO0005', 9,  50.00,  18000, '2027-05-15'),
('PO0005', 11, 10.00,  70000, '2027-11-15'),
('PO0005', 13,  3.00,  60000, '2027-05-15'),
('PO0005', 16, 10.00,  55000, '2027-02-15'),
('PO0005', 18,  2.00,  15000, '2028-11-15');

-- ---------- Khách hàng, khuyến mãi ----------
-- CUS001..CUS006; TotalPoints để 0, cuối file sẽ tính từ hóa đơn
INSERT INTO CUSTOMER (CustomerName, Phone, Tier) VALUES
('Nguyễn Hoàng Minh', '0905111222', 'Silver'),   -- CUS001
('Trần Thị Mai',      '0913222333', 'Member'),   -- CUS002
('Lê Văn Phúc',       '0936333444', 'Gold'),     -- CUS003
('Phạm Ngọc Hân',     '0987444555', 'Gold'),     -- CUS004
('Võ Quang Huy',      '0372555666', 'Member'),   -- CUS005
('Đinh Thùy Dương',   '0858666777', 'Member');   -- CUS006

-- PromoID tự tăng 1..5
INSERT INTO PROMOTION (PromoName, DiscountPercent, MinOrderValue, StartDate, EndDate) VALUES
('Giảm 10% hóa đơn từ 200K',          10.00, 200000, '2026-11-01', '2026-12-31'),  -- 1
('Khai trương chi nhánh - giảm 15%',  15.00, 300000, '2026-11-15', '2026-11-20'),  -- 2
('Ưu đãi thành viên Gold 5%',          5.00,      0, '2026-01-01', '2026-12-31'),  -- 3
('Black Friday giảm 20%',             20.00, 500000, '2026-11-27', '2026-11-29'),  -- 4
('Mừng năm mới 2027',                 10.00, 150000, '2026-12-28', '2027-01-03');  -- 5

-- ---------- Đơn hàng ----------
-- ORD00001..ORD00010. Đơn mang đi: TableID và WaiterID = NULL. CustomerID NULL = khách vãng lai.
INSERT INTO ORDER_TICKET (OrderTime, OrderType, OrderStatus, CustomerID, TableID, WaiterID) VALUES
('2026-11-20 11:45:00', 'Dine-in',  'Completed', 'CUS001', 2,    'EMP009'),  -- ORD00001
('2026-11-21 08:15:00', 'Takeaway', 'Completed', 'CUS002', NULL, NULL),      -- ORD00002
('2026-11-22 19:00:00', 'Dine-in',  'Completed', NULL,     5,    'EMP011'),  -- ORD00003 khách vãng lai
('2026-11-25 12:10:00', 'Dine-in',  'Completed', 'CUS003', 9,    'EMP012'),  -- ORD00004
('2026-11-28 18:30:00', 'Dine-in',  'Completed', 'CUS004', 12,   'EMP014'),  -- ORD00005 phòng VIP
('2026-11-29 09:00:00', 'Takeaway', 'Cancelled', 'CUS005', NULL, NULL),      -- ORD00006 khách hủy
('2026-12-01 10:30:00', 'Dine-in',  'Completed', 'CUS001', 3,    'EMP010'),  -- ORD00007
('2026-12-02 14:00:00', 'Takeaway', 'Completed', 'CUS006', NULL, NULL),      -- ORD00008
('2026-12-03 09:20:00', 'Dine-in',  'Serving',   'CUS002', 1,    'EMP009'),  -- ORD00009 đang phục vụ
('2026-12-03 09:40:00', 'Dine-in',  'Pending',   NULL,     6,    'EMP013');  -- ORD00010 vừa gọi món

-- UnitPrice = giá món lúc gọi; LineTotal tự tính, không ghi trong INSERT
INSERT INTO ORDER_LINE (OrderID, LineNo, Quantity, UnitPrice, Note, ItemID) VALUES
('ORD00001', 1, 2,  65000, NULL,               1),
('ORD00001', 2, 2,  29000, 'Ít đá',            6),
('ORD00001', 3, 1,  45000, NULL,               4),
('ORD00002', 1, 2,  35000, NULL,               8),
('ORD00002', 2, 1,  32000, 'Ít ngọt',          7),
('ORD00003', 1, 2, 120000, 'Bò chín vừa',      2),
('ORD00003', 2, 1,  40000, NULL,               5),
('ORD00003', 3, 2,  39000, 'Không đường',      12),
('ORD00003', 4, 1,  45000, NULL,               9),
('ORD00004', 1, 2,  85000, NULL,               3),
('ORD00004', 2, 2,  42000, '50% đường',        10),
('ORD00004', 3, 2,  10000, NULL,               13),
('ORD00005', 1, 4, 120000, NULL,               2),
('ORD00005', 2, 3,  65000, 'Thêm mỡ hành',     1),
('ORD00005', 3, 3,  45000, NULL,               4),
('ORD00005', 4, 4,  45000, NULL,               9),
('ORD00005', 5, 3,  29000, NULL,               6),
('ORD00006', 1, 1,  42000, NULL,               10),
('ORD00006', 2, 1,  12000, NULL,               14),
('ORD00007', 1, 1,  29000, NULL,               6),
('ORD00007', 2, 1,  32000, NULL,               7),
('ORD00007', 3, 1,  40000, 'Thêm tương ớt',    5),
('ORD00008', 1, 3,  39000, NULL,               12),
('ORD00008', 2, 2,  45000, 'Ít đá',            9),
('ORD00009', 1, 1,  35000, NULL,               8),
('ORD00009', 2, 1,  29000, NULL,               6),
('ORD00010', 1, 2,  65000, 'Không lấy bì',     1),
('ORD00010', 2, 2,  39000, NULL,               12);

-- Khuyến mãi đều thỏa thời hạn và giá trị đơn tối thiểu (RB 7).
-- DiscountAmount để 0, cuối file tính = SubTotal * DiscountPercent / 100.
INSERT INTO APPLIES_PROMO (OrderID, PromoID) VALUES
('ORD00001', 1),
('ORD00003', 1),
('ORD00004', 1), ('ORD00004', 3),   -- 1 đơn áp 2 khuyến mãi (khách Gold)
('ORD00005', 4),
('ORD00008', 1);

-- INV00001..INV00007: chỉ đơn Completed mới có hóa đơn; PaymentTime sau OrderTime (RB 8)
INSERT INTO INVOICE (PaymentTime, PaymentMethod, OrderID, CashierID) VALUES
('2026-11-20 12:40:00', 'Cash', 'ORD00001', 'EMP005'),
('2026-11-21 08:20:00', 'QR',   'ORD00002', 'EMP006'),
('2026-11-22 20:30:00', 'Card', 'ORD00003', 'EMP007'),
('2026-11-25 13:00:00', 'QR',   'ORD00004', 'EMP005'),
('2026-11-28 20:45:00', 'Card', 'ORD00005', 'EMP008'),
('2026-12-01 11:15:00', 'Cash', 'ORD00007', 'EMP006'),
('2026-12-02 14:05:00', 'QR',   'ORD00008', 'EMP007');


-- =====================================================================
--  H. TÍNH CÁC CỘT DẪN XUẤT CHO DỮ LIỆU MẪU
--  Phần 2 sẽ có trigger tự cập nhật các cột này mỗi khi dữ liệu thay đổi.
--  Ở đây tính một lần cho dữ liệu vừa chèn; nếu trigger đã có thì các câu
--  này cho ra đúng kết quả cũ, chạy lại không sao.
-- =====================================================================

-- SubTotal của đơn = tổng thành tiền các dòng
UPDATE ORDER_TICKET o
SET o.SubTotal = (SELECT IFNULL(SUM(l.LineTotal), 0) FROM ORDER_LINE l WHERE l.OrderID = o.OrderID);

-- Số tiền giảm của từng khuyến mãi trên từng đơn
UPDATE APPLIES_PROMO a
JOIN ORDER_TICKET o ON o.OrderID = a.OrderID
JOIN PROMOTION    p ON p.PromoID = a.PromoID
SET a.DiscountAmount = ROUND(o.SubTotal * p.DiscountPercent / 100, 0);

-- Số tiền khách trả = SubTotal - tổng giảm giá
UPDATE INVOICE i
JOIN ORDER_TICKET o ON o.OrderID = i.OrderID
SET i.FinalAmount = o.SubTotal
    - (SELECT IFNULL(SUM(a.DiscountAmount), 0) FROM APPLIES_PROMO a WHERE a.OrderID = i.OrderID);

-- Điểm tích lũy = tổng tiền đã thanh toán / 10.000 (làm tròn xuống)
UPDATE CUSTOMER c
SET c.TotalPoints = (
    SELECT FLOOR(IFNULL(SUM(i.FinalAmount), 0) / 10000)
    FROM INVOICE i JOIN ORDER_TICKET o ON o.OrderID = i.OrderID
    WHERE o.CustomerID = c.CustomerID
);

-- Tổng tiền phiếu nhập = tổng (số lượng * đơn giá nhập)
UPDATE PURCHASE_ORDER po
SET po.TotalCost = (
    SELECT IFNULL(SUM(ci.ImportQty * ci.ImportPrice), 0)
    FROM CONTAINS_INGREDIENT ci WHERE ci.PurchaseOrderID = po.PurchaseOrderID
);


-- =====================================================================
--  I. TẠO NGƯỜI DÙNG sManager (6.2) - phải chạy bằng tài khoản DBA (root)
--  Mật khẩu đủ mạnh để qua plugin validate_password (nếu máy có bật).
-- =====================================================================
-- (Lệnh DROP USER cũ đã chuyển lên đầu file để làm bước kiểm tra quyền.)
CREATE USER 'sManager'@'localhost' IDENTIFIED BY 'sManager@2026';
GRANT ALL PRIVILEGES ON restaurant_cafe.* TO 'sManager'@'localhost';
FLUSH PRIVILEGES;

SET SQL_SAFE_UPDATES = 1;
-- ============================== HẾT ==================================
