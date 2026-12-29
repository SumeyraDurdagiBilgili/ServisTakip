-- queries.sql : Acik talep = durumu TESLIM_EDILDI ve REDDEDILDI disindaki tum durumlar (A-04)
USE ServisDB;
GO
-- Sorgu 1: Secilen teknisyene (burada staff_id = 2, Ahmet Yilmaz) atanmis acik servis talepleri
-- Baska teknisyen icin asagidaki 2'yi degistirin.
SELECT sr.request_id, c.full_name AS musteri, d.brand_model AS cihaz,
       sr.fault_desc AS ariza, sr.status AS durum, sr.created_at AS acilis
FROM service_request sr
JOIN customer c ON c.customer_id = sr.customer_id
JOIN device   d ON d.device_id   = sr.device_id
WHERE sr.technician_id = 2
  AND sr.status NOT IN ('TESLIM_EDILDI','REDDEDILDI')
ORDER BY sr.created_at;
GO
-- Sorgu 2: Musteri karari bekleyen fiyat teklifleri
-- (A-07: suresi dolan teklif de 'bekleyen' sayilir, suresi_doldu sutunu ile isaretlenir)
SELECT q.quote_id, sr.request_id, c.full_name AS musteri, d.brand_model AS cihaz,
       q.amount_tl AS tutar_tl, q.valid_until AS gecerlilik,
       CASE WHEN q.valid_until < CAST(GETDATE() AS DATE) THEN 'EVET' ELSE 'HAYIR' END AS suresi_doldu,
       s.full_name AS teknisyen
FROM quote q
JOIN service_request sr ON sr.request_id = q.request_id
JOIN customer c ON c.customer_id = sr.customer_id
JOIN device   d ON d.device_id   = sr.device_id
JOIN staff    s ON s.staff_id    = q.technician_id
WHERE q.status = 'BEKLEMEDE'
ORDER BY q.valid_until, q.quote_id;
GO
