-- tests_invalid.sql : NFR-02. Her deneme REDDEDILDI yazmali. seed.sql'den sonra calistirin.
USE ServisDB;
GO
BEGIN TRY INSERT INTO service_request(customer_id,device_id,fault_desc) VALUES (1,1,N'  '); PRINT 'KABUL EDILDI (HATA): bos ariza'; END TRY
BEGIN CATCH PRINT 'REDDEDILDI [FR-01 bos ariza]: ' + ERROR_MESSAGE(); END CATCH
GO
BEGIN TRY UPDATE service_request SET technician_id=4, status='ATANDI' WHERE request_id=1; PRINT 'KABUL EDILDI (HATA): pasif teknisyen'; END TRY
BEGIN CATCH PRINT 'REDDEDILDI [FR-02 pasif teknisyen]: ' + ERROR_MESSAGE(); END CATCH
GO
BEGIN TRY INSERT INTO quote(request_id,technician_id,amount_tl,description,valid_until) VALUES (3,2,0,N'x','2026-12-31'); PRINT 'KABUL EDILDI (HATA): sifir tutar'; END TRY
BEGIN CATCH PRINT 'REDDEDILDI [FR-04 sifir tutar]: ' + ERROR_MESSAGE(); END CATCH
GO
BEGIN TRY INSERT INTO repair(request_id,started_at) VALUES (3,'2026-11-20'); PRINT 'KABUL EDILDI (HATA): teklifsiz onarim'; END TRY
BEGIN CATCH PRINT 'REDDEDILDI [FR-06 teklifsiz onarim]: ' + ERROR_MESSAGE(); END CATCH
GO
BEGIN TRY UPDATE service_request SET status='ONARIMDA' WHERE request_id=3; PRINT 'KABUL EDILDI (HATA): teklifsiz ONARIMDA'; END TRY
BEGIN CATCH PRINT 'REDDEDILDI [FR-06 teklifsiz ONARIMDA]: ' + ERROR_MESSAGE(); END CATCH
GO
BEGIN TRY UPDATE service_request SET status='TESLIM_EDILDI' WHERE request_id=1; PRINT 'KABUL EDILDI (HATA): sira disi gecis'; END TRY
BEGIN CATCH PRINT 'REDDEDILDI [FR-07 sira disi gecis]: ' + ERROR_MESSAGE(); END CATCH
GO
BEGIN TRY UPDATE service_request SET technician_id=3 WHERE request_id=4; PRINT 'KABUL EDILDI (HATA): teknisyen degisimi'; END TRY
BEGIN CATCH PRINT 'REDDEDILDI [B-02 teknisyen degisimi]: ' + ERROR_MESSAGE(); END CATCH
GO
BEGIN TRY INSERT INTO device(customer_id,device_type,brand_model,serial_no) VALUES (99,N'a',N'b',N'ZZ-1'); PRINT 'KABUL EDILDI (HATA): olmayan musteri'; END TRY
BEGIN CATCH PRINT 'REDDEDILDI [yabanci anahtar]: ' + ERROR_MESSAGE(); END CATCH
GO
