-- =====================================================================
--  FILE 1: TẠO BẢNG & INSERT DỮ LIỆU MẪU
--  Thứ tự chạy: 01 -> 02 -> 03
-- =====================================================================

-- Xóa bảng cũ (nếu có) để chạy lại từ đầu
-- Xóa theo thứ tự ngược khóa ngoại: lenh -> khach_hang -> danh_muc_hmgd
DROP TABLE IF EXISTS lenh CASCADE;
DROP TABLE IF EXISTS khach_hang CASCADE;
DROP TABLE IF EXISTS danh_muc_hmgd CASCADE;


-- =====================================================================
-- 1. DANH MỤC HẠN MỨC GIAO DỊCH
--    Lưu hạn mức (giá trị tối đa) và thời hạn được phép giao dịch
-- =====================================================================
CREATE TABLE danh_muc_hmgd (
    id        SERIAL PRIMARY KEY,
    gia_tri   NUMERIC(18,2) NOT NULL,   -- Hạn mức giao dịch
    thoi_han  DATE          NOT NULL,   -- Ngày hết hạn được giao dịch

    CONSTRAINT chk_hmgd_gia_tri
        CHECK (gia_tri >= 0)            -- Hạn mức không được âm
);


-- =====================================================================
-- 2. KHÁCH HÀNG
--    Mỗi khách hàng gắn với 1 danh mục HMGD
-- =====================================================================
CREATE TABLE khach_hang (
    id                SERIAL PRIMARY KEY,
    ma_khach_hang     VARCHAR(50)   NOT NULL UNIQUE,
    cif               VARCHAR(50)   NOT NULL UNIQUE,     -- Mã định danh duy nhất
    tgd               NUMERIC(18,2) NOT NULL DEFAULT 0,  -- Tổng giao dịch đã thực hiện
    danh_muc_hmgd_id  INT           NOT NULL,

    CONSTRAINT chk_khach_hang_tgd
        CHECK (tgd >= 0),                                -- TGD không được âm

    CONSTRAINT fk_khach_hang_hmgd
        FOREIGN KEY (danh_muc_hmgd_id)
        REFERENCES danh_muc_hmgd(id)
);


-- =====================================================================
-- 3. LỆNH GIAO DỊCH
--    Chỉ lưu các lệnh được tạo thành công (lệnh bị hủy không lưu)
-- =====================================================================
CREATE TABLE lenh (
    id                 SERIAL PRIMARY KEY,
    ma_lenh            VARCHAR(50)   NOT NULL,
    cif                VARCHAR(50)   NOT NULL,
    gia_tri_giao_dich  NUMERIC(18,2) NOT NULL,
    ngay_dat_lenh      DATE          NOT NULL,

    created_at         TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,  -- Thời điểm tạo lệnh

    CONSTRAINT uq_lenh_ma_lenh
        UNIQUE (ma_lenh),                                -- Mã lệnh không trùng

    CONSTRAINT chk_lenh_gia_tri
        CHECK (gia_tri_giao_dich > 0),                   -- Giá trị giao dịch phải > 0

    CONSTRAINT fk_lenh_khach_hang
        FOREIGN KEY (cif)
        REFERENCES khach_hang(cif)
);


-- =====================================================================
-- 4. DỮ LIỆU MẪU
-- =====================================================================
INSERT INTO danh_muc_hmgd (gia_tri, thoi_han) VALUES
    (1000000, '2026-12-31'),   -- id = 1: hạn mức 1 triệu, còn hạn
    (500000,  '2026-06-30');   -- id = 2: hạn mức 500 nghìn, đã hết hạn

INSERT INTO khach_hang (ma_khach_hang, cif, tgd, danh_muc_hmgd_id) VALUES
    ('KH01', 'CIF001', 200000, 1),   -- Còn hạn, còn 800 nghìn hạn mức
    ('KH02', 'CIF002', 100000, 2);   -- Hết hạn
