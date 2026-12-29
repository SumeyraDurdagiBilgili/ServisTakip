using System.Data;
using Microsoft.Data.SqlClient;

var builder = WebApplication.CreateBuilder(args);
var app = builder.Build();
var cs = app.Configuration.GetConnectionString("ServisDB")!;

app.UseDefaultFiles();
app.UseStaticFiles();

// ---------- Yardimcilar ----------
SqlParameter P(string name, object? value) => new SqlParameter(name, value ?? DBNull.Value);

async Task<List<Dictionary<string, object?>>> Query(string sql, params SqlParameter[] ps)
{
    var rows = new List<Dictionary<string, object?>>();
    await using var con = new SqlConnection(cs);
    await con.OpenAsync();
    await using var cmd = new SqlCommand(sql, con);
    cmd.Parameters.AddRange(ps);
    await using var r = await cmd.ExecuteReaderAsync();
    while (await r.ReadAsync())
    {
        var row = new Dictionary<string, object?>();
        for (int i = 0; i < r.FieldCount; i++) row[r.GetName(i)] = r.IsDBNull(i) ? null : r.GetValue(i);
        rows.Add(row);
    }
    return rows;
}

async Task<int> Exec(SqlConnection con, SqlTransaction tx, string sql, params SqlParameter[] ps)
{
    await using var cmd = new SqlCommand(sql, con, tx);
    cmd.Parameters.AddRange(ps);
    return await cmd.ExecuteNonQueryAsync();
}

async Task<object?> Scalar(SqlConnection con, SqlTransaction tx, string sql, params SqlParameter[] ps)
{
    await using var cmd = new SqlCommand(sql, con, tx);
    cmd.Parameters.AddRange(ps);
    return await cmd.ExecuteScalarAsync();
}

// Veritabani tetikleyicilerinin mesajlari (50000+) kullaniciya aynen gosterilir.
string Friendly(SqlException ex)
{
    foreach (SqlError e in ex.Errors) if (e.Number >= 50000) return e.Message;
    if (ex.Number is 2627 or 2601) return "Bu kayit zaten var (ornegin talep icin teklif veya onarim daha once olusturuldu).";
    if (ex.Number == 547) return "Gecersiz veri: bos alan, sifir tutar veya kural ihlali.";
    return ex.Message;
}

// work: hata mesaji dondurursa 400, null dondurursa islem onaylanir.
async Task<IResult> Run(Func<SqlConnection, SqlTransaction, Task<string?>> work)
{
    await using var con = new SqlConnection(cs);
    await con.OpenAsync();
    var tx = (SqlTransaction)await con.BeginTransactionAsync();
    try
    {
        var error = await work(con, tx);
        if (error != null) { try { await tx.RollbackAsync(); } catch { } return Results.BadRequest(new { error }); }
        await tx.CommitAsync();
        return Results.Ok(new { ok = true });
    }
    catch (SqlException ex)
    {
        try { await tx.RollbackAsync(); } catch { }
        return Results.BadRequest(new { error = Friendly(ex) });
    }
}

// ---------- Listeleme ----------
app.MapGet("/api/lookup", async () => Results.Ok(new
{
    customers = await Query("SELECT customer_id, full_name FROM customer ORDER BY full_name"),
    devices = await Query("SELECT device_id, customer_id, brand_model FROM device ORDER BY brand_model"),
    staff = await Query("SELECT staff_id, full_name, role, is_active FROM staff ORDER BY role, full_name")
}));

app.MapGet("/api/requests", async () => Results.Ok(await Query(@"
    SELECT sr.request_id, c.full_name AS customer, d.brand_model AS device, sr.fault_desc,
           sr.status, t.full_name AS technician, q.amount_tl, q.status AS quote_status
    FROM service_request sr
    JOIN customer c ON c.customer_id = sr.customer_id
    JOIN device d ON d.device_id = sr.device_id
    LEFT JOIN staff t ON t.staff_id = sr.technician_id
    LEFT JOIN quote q ON q.request_id = sr.request_id
    ORDER BY sr.request_id DESC")));

// FR-08: teknisyenin acik talepleri
app.MapGet("/api/technicians/{id:int}/open-requests", async (int id) => Results.Ok(await Query(@"
    SELECT sr.request_id, c.full_name AS musteri, d.brand_model AS cihaz,
           sr.fault_desc AS ariza, sr.status AS durum
    FROM service_request sr
    JOIN customer c ON c.customer_id = sr.customer_id
    JOIN device d ON d.device_id = sr.device_id
    WHERE sr.technician_id = @id AND sr.status NOT IN ('TESLIM_EDILDI','REDDEDILDI')
    ORDER BY sr.created_at", P("@id", id))));

// FR-08: karar bekleyen teklifler
app.MapGet("/api/quotes/pending", async () => Results.Ok(await Query(@"
    SELECT q.quote_id, sr.request_id, c.full_name AS musteri, d.brand_model AS cihaz,
           q.amount_tl AS tutar_tl, q.valid_until AS gecerlilik,
           CASE WHEN q.valid_until < CAST(GETDATE() AS DATE) THEN 'EVET' ELSE 'HAYIR' END AS suresi_doldu
    FROM quote q
    JOIN service_request sr ON sr.request_id = q.request_id
    JOIN customer c ON c.customer_id = sr.customer_id
    JOIN device d ON d.device_id = sr.device_id
    WHERE q.status = 'BEKLEMEDE'
    ORDER BY q.valid_until, q.quote_id")));

// ---------- Islemler ----------
// FR-01
app.MapPost("/api/requests", (NewReq b) => Run(async (c, t) =>
{
    await Exec(c, t, "INSERT INTO service_request(customer_id, device_id, fault_desc) VALUES (@c, @d, @f)",
        P("@c", b.CustomerId), P("@d", b.DeviceId), P("@f", b.FaultDesc ?? ""));
    return null;
}));

// FR-02
app.MapPost("/api/requests/{id:int}/assign", (int id, TechReq b) => Run(async (c, t) =>
{
    var n = await Exec(c, t, "UPDATE service_request SET technician_id=@t, status='ATANDI' WHERE request_id=@id",
        P("@t", b.TechnicianId), P("@id", id));
    return n == 0 ? "Talep bulunamadi." : null;
}));

// FR-03
app.MapPost("/api/requests/{id:int}/inspect", (int id, InspectReq b) => Run(async (c, t) =>
{
    var n = await Exec(c, t, @"UPDATE service_request SET status='INCELEMEDE', inspection_note=@n, inspected_at=SYSDATETIME()
                               WHERE request_id=@id AND technician_id=@t",
        P("@n", b.Note ?? ""), P("@id", id), P("@t", b.TechnicianId));
    return n == 0 ? "Bu talep size atanmamis veya bulunamadi." : null;
}));

// FR-04
app.MapPost("/api/requests/{id:int}/quote", (int id, QuoteReq b) => Run(async (c, t) =>
{
    if (!DateTime.TryParse(b.ValidUntil, out var valid)) return "Gecerlilik tarihi okunamadi (YYYY-AA-GG).";
    await Exec(c, t, @"INSERT INTO quote(request_id, technician_id, amount_tl, description, valid_until)
                       VALUES (@id, @t, @a, @d, @v)",
        P("@id", id), P("@t", b.TechnicianId), P("@a", b.Amount), P("@d", b.Description ?? ""), P("@v", valid.Date));
    await Exec(c, t, "UPDATE service_request SET status='TEKLIF_BEKLIYOR' WHERE request_id=@id", P("@id", id));
    return null;
}));

// FR-05
app.MapPost("/api/requests/{id:int}/decision", (int id, DecisionReq b) => Run(async (c, t) =>
{
    var q = await Scalar(c, t, "SELECT quote_id FROM quote WHERE request_id=@id AND status='BEKLEMEDE'", P("@id", id));
    if (q is null) return "Bu talepte karar bekleyen teklif yok.";
    await Exec(c, t, "UPDATE quote SET status=@s, decided_at=SYSDATETIME() WHERE quote_id=@q",
        P("@s", b.Accept ? "KABUL" : "RET"), P("@q", q));
    await Exec(c, t, "UPDATE service_request SET status=@r WHERE request_id=@id",
        P("@r", b.Accept ? "TEKLIF_KABUL" : "REDDEDILDI"), P("@id", id));
    return null;
}));

// FR-06: kabul edilmis teklif yoksa veritabani tetikleyicisi reddeder
app.MapPost("/api/requests/{id:int}/repair/start", (int id) => Run(async (c, t) =>
{
    await Exec(c, t, "INSERT INTO repair(request_id, started_at) VALUES (@id, SYSDATETIME())", P("@id", id));
    await Exec(c, t, "UPDATE service_request SET status='ONARIMDA' WHERE request_id=@id", P("@id", id));
    return null;
}));

// FR-07
app.MapPost("/api/requests/{id:int}/repair/complete", (int id) => Run(async (c, t) =>
{
    var n = await Exec(c, t, "UPDATE repair SET completed_at=SYSDATETIME() WHERE request_id=@id AND completed_at IS NULL", P("@id", id));
    if (n == 0) return "Bu talepte tamamlanacak onarim yok.";
    await Exec(c, t, "UPDATE service_request SET status='TAMAMLANDI' WHERE request_id=@id", P("@id", id));
    return null;
}));

app.MapPost("/api/requests/{id:int}/repair/deliver", (int id, StaffReq b) => Run(async (c, t) =>
{
    var n = await Exec(c, t, @"UPDATE repair SET delivered_at=SYSDATETIME(), delivered_by=@s
                               WHERE request_id=@id AND completed_at IS NOT NULL AND delivered_at IS NULL",
        P("@s", b.StaffId), P("@id", id));
    if (n == 0) return "Teslim edilecek tamamlanmis onarim yok.";
    await Exec(c, t, "UPDATE service_request SET status='TESLIM_EDILDI' WHERE request_id=@id", P("@id", id));
    return null;
}));

// ---------- Yeni modul: filtreli raporlama (FR-09, FR-10) ----------
app.MapGet("/api/reports/requests", async Task<IResult> (string? status, int? technicianId, string? from, string? to) =>
{
    DateTime? dFrom = null, dTo = null;
    if (!string.IsNullOrWhiteSpace(from))
    {
        if (!DateTime.TryParse(from, out var f)) return Results.BadRequest(new { error = "Baslangic tarihi okunamadi (YYYY-AA-GG)." });
        dFrom = f.Date;
    }
    if (!string.IsNullOrWhiteSpace(to))
    {
        if (!DateTime.TryParse(to, out var t)) return Results.BadRequest(new { error = "Bitis tarihi okunamadi (YYYY-AA-GG)." });
        dTo = t.Date;
    }
    if (dFrom != null && dTo != null && dFrom > dTo)
        return Results.BadRequest(new { error = "Baslangic tarihi bitis tarihinden sonra olamaz." });

    var rows = await Query(@"
        SELECT sr.request_id, c.full_name AS musteri, d.brand_model AS cihaz, sr.status AS durum,
               t.full_name AS teknisyen, sr.created_at AS olusturma
        FROM service_request sr
        JOIN customer c ON c.customer_id = sr.customer_id
        JOIN device d ON d.device_id = sr.device_id
        LEFT JOIN staff t ON t.staff_id = sr.technician_id
        WHERE (@status IS NULL OR sr.status = @status)
          AND (@tech IS NULL OR sr.technician_id = @tech)
          AND (@from IS NULL OR sr.created_at >= @from)
          AND (@to IS NULL OR sr.created_at < DATEADD(day, 1, @to))
        ORDER BY sr.created_at, sr.request_id",
        new SqlParameter("@status", SqlDbType.NVarChar, 20) { Value = string.IsNullOrWhiteSpace(status) ? DBNull.Value : status },
        new SqlParameter("@tech", SqlDbType.Int) { Value = (object?)technicianId ?? DBNull.Value },
        new SqlParameter("@from", SqlDbType.DateTime2) { Value = (object?)dFrom ?? DBNull.Value },
        new SqlParameter("@to", SqlDbType.DateTime2) { Value = (object?)dTo ?? DBNull.Value });
    return Results.Ok(new { count = rows.Count, items = rows });
});

app.Run();

record NewReq(int CustomerId, int DeviceId, string? FaultDesc);
record TechReq(int TechnicianId);
record InspectReq(int TechnicianId, string? Note);
record QuoteReq(int TechnicianId, decimal Amount, string? Description, string ValidUntil);
record DecisionReq(bool Accept);
record StaffReq(int StaffId);
