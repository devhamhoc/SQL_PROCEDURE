-- =====================================================================
--  FILE 2: CÁC PROCEDURE KIỂM TRA & ĐẶT LỆNH - PostgreSQL (>= 11)
--  Chạy sau file 01_tao_bang_va_du_lieu.sql
-- =====================================================================


-- =====================================================================
-- 1. PROCEDURE CHECK THỜI HẠN GIAO DỊCH
--    Input : p_cif, p_ngay_dat_lenh
--    Output: p_ket_qua = 'PASS' nếu Thời hạn HMGD >= Ngày đặt lệnh
--                        'FAIL' nếu Thời hạn HMGD <  Ngày đặt lệnh
--                        (hoặc không tìm thấy khách hàng)
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_check_thoi_han(
    p_cif           VARCHAR,
    p_ngay_dat_lenh DATE,
    INOUT p_ket_qua VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_thoi_han DATE;
BEGIN
    -- Lấy "Thời hạn" trong Danh mục HMGD của khách hàng theo CIF
    SELECT dm.thoi_han
      INTO v_thoi_han
      FROM khach_hang kh
      JOIN danh_muc_hmgd dm ON dm.id = kh.danh_muc_hmgd_id
     WHERE kh.cif = p_cif;

    -- So sánh thời hạn với ngày đặt lệnh
    -- (không tìm thấy khách hàng => v_thoi_han = NULL => FAIL)
    IF v_thoi_han IS NOT NULL AND v_thoi_han >= p_ngay_dat_lenh THEN
        p_ket_qua := 'PASS';
    ELSE
        p_ket_qua := 'FAIL';
    END IF;
END;
$$;


-- =====================================================================
-- 2. PROCEDURE CHECK HẠN MỨC GIAO DỊCH
--    Input : p_cif, p_gia_tri_giao_dich
--    Output: p_ket_qua = 'PASS' nếu TGD + Giá trị giao dịch <= Hạn mức
--                        'FAIL' nếu TGD + Giá trị giao dịch >  Hạn mức
--                        (hoặc không tìm thấy khách hàng)
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_check_han_muc(
    p_cif               VARCHAR,
    p_gia_tri_giao_dich NUMERIC,
    INOUT p_ket_qua     VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_tgd     NUMERIC;  -- Tổng giao dịch hiện tại của khách hàng
    v_han_muc NUMERIC;  -- Hạn mức ("Giá trị" trong Danh mục HMGD)
BEGIN
    -- Lấy TGD của khách hàng và Hạn mức trong Danh mục HMGD
    SELECT kh.tgd, dm.gia_tri
      INTO v_tgd, v_han_muc
      FROM khach_hang kh
      JOIN danh_muc_hmgd dm ON dm.id = kh.danh_muc_hmgd_id
     WHERE kh.cif = p_cif;

    -- So sánh (TGD + giá trị giao dịch mới) với hạn mức
    -- (không tìm thấy khách hàng => v_han_muc = NULL => FAIL)
    IF v_han_muc IS NOT NULL AND v_tgd + p_gia_tri_giao_dich <= v_han_muc THEN
        p_ket_qua := 'PASS';
    ELSE
        p_ket_qua := 'FAIL';
    END IF;
END;
$$;


-- =====================================================================
-- 3. PROCEDURE CHECK THỜI HẠN + HMGD => QUYẾT ĐỊNH TẠO / HỦY LỆNH
--    TH1: Thời hạn PASS và Hạn mức PASS => 'YES - Tạo lệnh'
--         (insert vào bảng lenh + cộng giá trị vào TGD của khách hàng)
--    TH2: Có ít nhất 1 điều kiện FAIL   => 'NO - Hủy lệnh'
--         (không lưu gì vào DB)
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_dat_lenh(
    p_ma_lenh           VARCHAR,
    p_cif               VARCHAR,
    p_gia_tri_giao_dich NUMERIC,
    p_ngay_dat_lenh     DATE,
    INOUT p_ket_qua     VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_kq_thoi_han VARCHAR;  -- Kết quả check thời hạn
    v_kq_han_muc  VARCHAR;  -- Kết quả check hạn mức
BEGIN
    -- Chặn giá trị giao dịch không hợp lệ (NULL, 0, số âm làm giảm TGD)
    IF p_gia_tri_giao_dich IS NULL OR p_gia_tri_giao_dich <= 0 THEN
        RAISE EXCEPTION 'Gia tri giao dich phai lon hon 0';
    END IF;

    -- Khóa dòng khách hàng đến hết transaction để tránh 2 lệnh
    -- đồng thời cùng đọc TGD cũ rồi cùng PASS => vượt hạn mức
    PERFORM 1 FROM khach_hang WHERE cif = p_cif FOR UPDATE;
    IF NOT FOUND THEN
        p_ket_qua := 'NO - Hủy lệnh (Không tìm thấy CIF)';
        RETURN;
    END IF;

    -- Gọi 2 procedure kiểm tra ở trên (tái sử dụng, không lặp logic)
    CALL sp_check_thoi_han(p_cif, p_ngay_dat_lenh, v_kq_thoi_han);
    CALL sp_check_han_muc(p_cif, p_gia_tri_giao_dich, v_kq_han_muc);

    IF v_kq_thoi_han = 'PASS' AND v_kq_han_muc = 'PASS' THEN
        -- TH1: Cả 2 PASS => tạo lệnh
        INSERT INTO lenh (ma_lenh, cif, gia_tri_giao_dich, ngay_dat_lenh)
        VALUES (p_ma_lenh, p_cif, p_gia_tri_giao_dich, p_ngay_dat_lenh);

        -- Cập nhật Tổng giao dịch của khách hàng sau khi tạo lệnh
        UPDATE khach_hang
           SET tgd = tgd + p_gia_tri_giao_dich
         WHERE cif = p_cif;

        p_ket_qua := 'YES - Tạo lệnh';
    ELSE
        -- TH2: Có điều kiện FAIL => hủy lệnh (không insert gì)
        p_ket_qua := 'NO - Hủy lệnh (Thời hạn: ' || v_kq_thoi_han
                     || ', Hạn mức: ' || v_kq_han_muc || ')';
    END IF;
END;
$$;
