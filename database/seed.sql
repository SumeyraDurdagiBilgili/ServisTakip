-- seed.sql : demo verisi. schema.sql'den SONRA calistirin (SSMS'te tamamini secip F5).
USE ServisDB;
GO
INSERT INTO customer (full_name, phone, email) VALUES
 (N'Ayse Demir',  N'0532 111 11 11', N'ayse.demir@example.com'),
 (N'Mehmet Kaya', N'0533 222 22 22', N'mehmet.kaya@example.com'),
 (N'Elif Sahin',  N'0534 333 33 33', N'elif.sahin@example.com'),
 (N'Can Ozturk',  N'0535 444 44 44', N'can.ozturk@example.com');

INSERT INTO staff (full_name, role, is_active) VALUES
 (N'Selin Aydin',  'SERVIS_GOREVLISI', 1),   -- 1
 (N'Ahmet Yilmaz', 'TEKNISYEN',        1),   -- 2
 (N'Burak Celik',  'TEKNISYEN',        1),   -- 3
 (N'Zeynep Arslan','TEKNISYEN',        0);   -- 4 (pasif)

INSERT INTO device (customer_id, device_type, brand_model, serial_no) VALUES
 (1,N'Dizustu bilgisayar',N'Lenovo ThinkPad E14',N'LNV-1001'),
 (1,N'Telefon',N'Samsung Galaxy S21',N'SAM-2001'),
 (2,N'Camasir makinesi',N'Arcelik 9120',N'ARC-3001'),
 (2,N'Televizyon',N'Samsung 55Q60',N'SAM-4001'),
 (3,N'Telefon',N'iPhone 12',N'APL-5001'),
 (3,N'Tablet',N'iPad Air 4',N'APL-6001'),
 (4,N'Buzdolabi',N'Bosch KGN36',N'BSH-7001'),
 (4,N'Dizustu bilgisayar',N'HP Pavilion 15',N'HP-8001'),
 (1,N'Yazici',N'Canon G3420',N'CAN-9001'),
 (2,N'Kulaklik',N'Sony WH-1000XM4',N'SNY-1101'),
 (3,N'Oyun konsolu',N'PlayStation 5',N'SNY-1201');

-- Talepler hep ACILDI olarak acilir; sonra durumlar kurallara uygun ilerletilir.
INSERT INTO service_request (customer_id, device_id, fault_desc, created_at) VALUES
 (1,1,N'Ekran aciliyor ama goruntu gelmiyor','2026-11-02 09:00:00'),
 (1,2,N'Sarj girisi calismiyor',              '2026-11-03 10:00:00'),
 (2,3,N'Su bosaltmiyor',                      '2026-11-04 11:00:00'),
 (2,4,N'Ekranda dikey cizgiler var',          '2026-11-05 12:00:00'),
 (3,5,N'Batarya hizli bitiyor',               '2026-11-06 09:30:00'),
 (3,6,N'Dokunmatik yanit vermiyor',           '2026-11-07 14:00:00'),
 (4,7,N'Sogutmuyor',                          '2026-11-08 15:00:00'),
 (4,8,N'Acilmiyor',                           '2026-11-09 16:00:00'),
 (1,9,N'Kagit sikistiriyor',                  '2026-11-10 08:30:00'),
 (2,10,N'Bluetooth baglanmiyor',              '2026-11-11 13:00:00'),
 (3,11,N'Disk surucusu hata veriyor',         '2026-11-12 10:30:00');

-- Atamalar (Servis gorevlisi)
UPDATE service_request SET technician_id=2, status='ATANDI' WHERE request_id IN (2,3,4,6,8,9);
UPDATE service_request SET technician_id=3, status='ATANDI' WHERE request_id IN (5,7,10,11);

-- Incelemeler (Teknisyen)
UPDATE service_request SET status='INCELEMEDE', inspected_at='2026-11-13 09:00:00',
       inspection_note=N'Ilk inceleme yapildi' WHERE request_id IN (3,4,5,6,7,8,9,10,11);

-- Teklifler
INSERT INTO quote (request_id, technician_id, amount_tl, description, created_at, valid_until) VALUES
 (4,2, 3200,N'Ekran paneli degisimi',       '2026-11-14 10:00:00','2026-11-21'),
 (5,3,  900,N'Batarya degisimi',            '2026-11-14 11:00:00','2026-11-21'),
 (6,2, 1500,N'Dokunmatik panel degisimi',   '2026-11-14 12:00:00','2026-11-21'),
 (7,3, 2400,N'Kompresor tamiri',            '2026-11-15 09:00:00','2026-11-22'),
 (8,2, 1100,N'Ana kart temizligi ve tamiri','2026-11-15 10:00:00','2026-11-22'),
 (9,2,  650,N'Besleme silindiri degisimi',  '2026-11-15 11:00:00','2026-11-22'),
 (10,3, 400,N'Bluetooth modulu degisimi',   '2026-11-15 12:00:00','2026-11-22');
UPDATE service_request SET status='TEKLIF_BEKLIYOR' WHERE request_id IN (4,5,6,7,8,9,10);

-- Musteri kararlari
UPDATE quote SET status='KABUL', decided_at='2026-11-16 09:00:00' WHERE request_id IN (6,7,8,9);
UPDATE quote SET status='RET',   decided_at='2026-11-16 10:00:00' WHERE request_id = 10;
UPDATE service_request SET status='TEKLIF_KABUL' WHERE request_id IN (6,7,8,9);
UPDATE service_request SET status='REDDEDILDI'   WHERE request_id = 10;

-- Onarimlar
INSERT INTO repair (request_id, started_at) VALUES
 (7,'2026-11-17 09:00:00'),(8,'2026-11-17 10:00:00'),(9,'2026-11-17 11:00:00');
UPDATE service_request SET status='ONARIMDA' WHERE request_id IN (7,8,9);

UPDATE repair SET completed_at='2026-11-19 15:00:00' WHERE request_id IN (8,9);
UPDATE service_request SET status='TAMAMLANDI' WHERE request_id IN (8,9);

UPDATE repair SET delivered_at='2026-11-20 10:00:00', delivered_by=1 WHERE request_id = 9;
UPDATE service_request SET status='TESLIM_EDILDI' WHERE request_id = 9;
GO
