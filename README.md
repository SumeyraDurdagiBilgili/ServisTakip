# Teknik Servis ve Tamir Takip Sistemi

SE 342 Yazılım Testi ve Doğrulama dersi projesi. ASP.NET Core (C#) web uygulaması ve SQL Server veritabanı.

**Hazırlayan:** SÜMEYRA DURDAĞI BİLGİLİ\_220706901
**Jira:** https://bilgilidurdagisumeyra.atlassian.net/jira/software/projects/TSVTTS/boards/68/timeline

## Proje özeti

Müşteri arızalı cihazı için servis talebi açar, servis görevlisi talebi teknisyene atar, teknisyen inceleyip fiyat teklifi hazırlar. Müşteri teklifi kabul ederse onarım başlar, reddederse talep kapanır. Teklif kabul edilmeden onarım başlayamaz. Onarım bitince cihaz teslim edilir.

## Teknolojiler

* C# / ASP.NET Core minimal API (`Program.cs`), tek sayfalık arayüz (`wwwroot/index.html`)
* Microsoft SQL Server (T-SQL), ADO.NET (`Microsoft.Data.SqlClient`)

## Tasarım kararı

İş kuralları (geçerli durum geçişleri, "kabul olmadan onarım olmaz" kuralı, aktif teknisyen kontrolü) veritabanında CHECK kısıtları ve tetikleyicilerle zorunlu kılınmıştır. Uygulama bu kuralları tekrar yazmaz, tetikleyicilerin hata mesajını kullanıcıya gösterir.

## Kurulum ve çalıştırma

1. SQL Server Management Studio'da `database/` klasöründeki dosyaları sırayla çalıştırdım.
`schema.sql` → `seed.sql` (isteğe bağlı: `queries.sql`, `tests\\\_invalid.sql`)
2. `appsettings.json` içindeki bağlantı cümlesini kendi SQL Server sunucuma göre ayarladım.
3. Terminalde C:\\ServisFinal\\ServisTakip klasörüne geçip dotnet run ile başlattım
4. Terminalde çıkan adresi (örneğin http://localhost:5284) tarayıcıda açtım.

## Gereksinimler

FR-01 … FR-08 ve NFR-01 … NFR-03 gereksinim belgesinde tanımlıdır. Açık talep: durumu `TESLIM\\\_EDILDI` ve `REDDEDILDI` dışındaki her talep.

## Klasör yapısı

* `Program.cs`, `wwwroot/`: uygulama
* `database/`: SQL dosyaları
* `docs/`: gereksinim belgesi, UML/ERD diyagramları, test raporu

