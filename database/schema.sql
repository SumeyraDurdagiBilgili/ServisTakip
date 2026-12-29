-- schema.sql : Teknik Servis ve Tamir Takip Sistemi (Microsoft SQL Server / T-SQL)
-- SSMS'te tamamini calistirin (F5). Veritabani sifirdan olusturulur; tekrar calistirilabilir.
USE master;
GO
IF DB_ID('ServisDB') IS NOT NULL
BEGIN
    ALTER DATABASE ServisDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE ServisDB;
END
GO
CREATE DATABASE ServisDB;
GO
USE ServisDB;
GO

-- ---------- Tablolar ----------
CREATE TABLE customer (
    customer_id INT IDENTITY(1,1) PRIMARY KEY,
    full_name   NVARCHAR(100) NOT NULL CHECK (LEN(LTRIM(RTRIM(full_name))) > 0),
    phone       NVARCHAR(30)  NOT NULL,
    email       NVARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE staff (                      -- Servis gorevlisi ve teknisyenler
    staff_id  INT IDENTITY(1,1) PRIMARY KEY,
    full_name NVARCHAR(100) NOT NULL CHECK (LEN(LTRIM(RTRIM(full_name))) > 0),
    role      NVARCHAR(20)  NOT NULL CHECK (role IN ('SERVIS_GOREVLISI','TEKNISYEN')),
    is_active BIT NOT NULL DEFAULT 1
);

CREATE TABLE device (
    device_id   INT IDENTITY(1,1) PRIMARY KEY,
    customer_id INT NOT NULL REFERENCES customer(customer_id),
    device_type NVARCHAR(50)  NOT NULL,
    brand_model NVARCHAR(100) NOT NULL,
    serial_no   NVARCHAR(50)  NOT NULL UNIQUE
);

CREATE TABLE service_request (
    request_id      INT IDENTITY(1,1) PRIMARY KEY,
    customer_id     INT NOT NULL REFERENCES customer(customer_id),
    device_id       INT NOT NULL REFERENCES device(device_id),
    technician_id   INT NULL REFERENCES staff(staff_id),
    fault_desc      NVARCHAR(500) NOT NULL CHECK (LEN(LTRIM(RTRIM(fault_desc))) > 0),   -- FR-01
    status          NVARCHAR(20) NOT NULL DEFAULT 'ACILDI' CHECK (status IN
                    ('ACILDI','ATANDI','INCELEMEDE','TEKLIF_BEKLIYOR','TEKLIF_KABUL',
                     'ONARIMDA','TAMAMLANDI','TESLIM_EDILDI','REDDEDILDI')),
    inspection_note NVARCHAR(500) NULL,
    inspected_at    DATETIME2 NULL,
    created_at      DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CHECK (status = 'ACILDI' OR technician_id IS NOT NULL),                              -- FR-02
    CHECK (status IN ('ACILDI','ATANDI') OR LEN(LTRIM(RTRIM(ISNULL(inspection_note,'')))) > 0)  -- FR-03
);

CREATE TABLE quote (                      -- Fiyat teklifi
    quote_id      INT IDENTITY(1,1) PRIMARY KEY,
    request_id    INT NOT NULL UNIQUE REFERENCES service_request(request_id),          -- A-02
    technician_id INT NOT NULL REFERENCES staff(staff_id),
    amount_tl     DECIMAL(10,2) NOT NULL CHECK (amount_tl > 0),                        -- FR-04
    description   NVARCHAR(500) NOT NULL,
    created_at    DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    valid_until   DATE NOT NULL,
    status        NVARCHAR(20) NOT NULL DEFAULT 'BEKLEMEDE' CHECK (status IN ('BEKLEMEDE','KABUL','RET')),
    decided_at    DATETIME2 NULL,
    CHECK (valid_until >= CAST(created_at AS DATE)),
    CHECK ((status = 'BEKLEMEDE' AND decided_at IS NULL) OR
           (status <> 'BEKLEMEDE' AND decided_at IS NOT NULL))                         -- FR-05
);

CREATE TABLE repair (                     -- Onarim kaydi
    repair_id    INT IDENTITY(1,1) PRIMARY KEY,
    request_id   INT NOT NULL UNIQUE REFERENCES service_request(request_id),
    started_at   DATETIME2 NOT NULL,
    completed_at DATETIME2 NULL,
    delivered_at DATETIME2 NULL,
    delivered_by INT NULL REFERENCES staff(staff_id),
    CHECK (completed_at IS NULL OR completed_at >= started_at),
    CHECK (delivered_at IS NULL OR (completed_at IS NOT NULL AND delivered_at >= completed_at
                                    AND delivered_by IS NOT NULL))                     -- FR-07
);
GO

-- ---------- Indeksler (FR-08 sorgulari icin) ----------
CREATE INDEX idx_sr_tech_status ON service_request(technician_id, status);
CREATE INDEX idx_quote_status   ON quote(status);
GO

-- ---------- Is kurallari: tetikleyiciler (AFTER; kural bozulursa islem geri alinir) ----------
-- Yeni talep ACILDI baslar (FR-01); cihaz talebi acan musteriye ait olmalidir
CREATE TRIGGER trg_sr_insert ON service_request AFTER INSERT AS
BEGIN
    IF EXISTS (SELECT 1 FROM inserted WHERE status <> 'ACILDI')
    BEGIN ROLLBACK TRANSACTION; THROW 50001, N'Yeni talep ACILDI durumunda olusturulmalidir', 1; END
    IF EXISTS (SELECT 1 FROM inserted i JOIN device d ON d.device_id = i.device_id
               WHERE d.customer_id <> i.customer_id)
    BEGIN ROLLBACK TRANSACTION; THROW 50002, N'Cihaz bu musteriye ait degil', 1; END
END
GO

-- Atanan kisi aktif bir teknisyen olmalidir (FR-02)
CREATE TRIGGER trg_sr_assign_tech ON service_request AFTER UPDATE AS
BEGIN
    IF UPDATE(technician_id) AND EXISTS (SELECT 1 FROM inserted i WHERE i.technician_id IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM staff s WHERE s.staff_id = i.technician_id
                        AND s.role = 'TEKNISYEN' AND s.is_active = 1))
    BEGIN ROLLBACK TRANSACTION; THROW 50003, N'Atanan kisi aktif bir teknisyen degil', 1; END
END
GO

-- Inceleme basladiktan sonra teknisyen degistirilemez (statik inceleme bulgusu B-02)
CREATE TRIGGER trg_sr_tech_locked ON service_request AFTER UPDATE AS
BEGIN
    IF UPDATE(technician_id) AND EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.request_id = i.request_id
        WHERE d.technician_id IS NOT NULL AND ISNULL(i.technician_id,-1) <> d.technician_id
          AND d.status NOT IN ('ACILDI','ATANDI'))
    BEGIN ROLLBACK TRANSACTION; THROW 50004, N'Inceleme basladiktan sonra teknisyen degistirilemez', 1; END
END
GO

-- Yalnizca izin verilen durum gecisleri (A-03) ve teklif durumuyla tutarlilik (FR-05, FR-06)
CREATE TRIGGER trg_sr_transition ON service_request AFTER UPDATE AS
BEGIN
    IF UPDATE(status)
    BEGIN
        IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.request_id = i.request_id
            WHERE i.status <> d.status AND NOT (
               (d.status='ACILDI'          AND i.status='ATANDI') OR
               (d.status='ATANDI'          AND i.status='INCELEMEDE') OR
               (d.status='INCELEMEDE'      AND i.status='TEKLIF_BEKLIYOR') OR
               (d.status='TEKLIF_BEKLIYOR' AND i.status IN ('TEKLIF_KABUL','REDDEDILDI')) OR
               (d.status='TEKLIF_KABUL'    AND i.status='ONARIMDA') OR
               (d.status='ONARIMDA'        AND i.status='TAMAMLANDI') OR
               (d.status='TAMAMLANDI'      AND i.status='TESLIM_EDILDI')))
        BEGIN ROLLBACK TRANSACTION; THROW 50005, N'Gecersiz durum gecisi', 1; END

        IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.request_id = i.request_id
            WHERE i.status <> d.status AND i.status = 'TEKLIF_BEKLIYOR'
              AND NOT EXISTS (SELECT 1 FROM quote q WHERE q.request_id = i.request_id AND q.status='BEKLEMEDE'))
        BEGIN ROLLBACK TRANSACTION; THROW 50006, N'Beklemede teklif yok', 1; END

        IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.request_id = i.request_id
            WHERE i.status <> d.status AND i.status IN ('TEKLIF_KABUL','ONARIMDA')
              AND NOT EXISTS (SELECT 1 FROM quote q WHERE q.request_id = i.request_id AND q.status='KABUL'))
        BEGIN ROLLBACK TRANSACTION; THROW 50007, N'Kabul edilmis teklif olmadan onarim baslayamaz', 1; END

        IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.request_id = i.request_id
            WHERE i.status <> d.status AND i.status = 'REDDEDILDI'
              AND NOT EXISTS (SELECT 1 FROM quote q WHERE q.request_id = i.request_id AND q.status='RET'))
        BEGIN ROLLBACK TRANSACTION; THROW 50008, N'Reddedilmis teklif yok', 1; END
    END
END
GO

-- Teklif yalnizca incelemedeki talep icin, talebin teknisyeni tarafindan hazirlanir (FR-04)
CREATE TRIGGER trg_quote_insert ON quote AFTER INSERT AS
BEGIN
    IF EXISTS (SELECT 1 FROM inserted q WHERE NOT EXISTS
        (SELECT 1 FROM service_request r WHERE r.request_id = q.request_id
           AND r.status = 'INCELEMEDE' AND r.technician_id = q.technician_id))
    BEGIN ROLLBACK TRANSACTION; THROW 50009, N'Teklif yalnizca incelemedeki talebin teknisyeni tarafindan hazirlanir', 1; END
END
GO

-- Karar verilmis teklif degistirilemez (FR-05)
CREATE TRIGGER trg_quote_final ON quote AFTER UPDATE AS
BEGIN
    IF UPDATE(status) AND EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.quote_id = i.quote_id
                                  WHERE d.status <> 'BEKLEMEDE' AND i.status <> d.status)
    BEGIN ROLLBACK TRANSACTION; THROW 50010, N'Karar verilmis teklif degistirilemez', 1; END
END
GO

-- Onarim kaydi yalnizca kabul edilmis teklifi olan talep icin acilir (FR-06)
CREATE TRIGGER trg_repair_insert ON repair AFTER INSERT AS
BEGIN
    IF EXISTS (SELECT 1 FROM inserted r WHERE NOT EXISTS
        (SELECT 1 FROM quote q WHERE q.request_id = r.request_id AND q.status = 'KABUL'))
    BEGIN ROLLBACK TRANSACTION; THROW 50011, N'Kabul edilmis teklif olmadan onarim baslayamaz', 1; END
END
GO

-- Teslimi yapan kisi servis gorevlisi olmalidir (FR-07)
CREATE TRIGGER trg_repair_deliver ON repair AFTER UPDATE AS
BEGIN
    IF UPDATE(delivered_by) AND EXISTS (SELECT 1 FROM inserted r WHERE r.delivered_by IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM staff s WHERE s.staff_id = r.delivered_by AND s.role = 'SERVIS_GOREVLISI'))
    BEGIN ROLLBACK TRANSACTION; THROW 50012, N'Teslimi servis gorevlisi yapmalidir', 1; END
END
GO
