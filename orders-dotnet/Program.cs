// orders-dotnet: places and lists orders. Owns the "orders" table in Postgres.
//
//   GET  /api/orders   list orders (newest first)
//   POST /api/orders   {"bookId": 1, "customer": "asha", "quantity": 1}
//        1. asks catalog-java to reserve the stock   (HTTP call to another container)
//        2. saves the order in Postgres
//        3. tells stats-go "order_placed"             (HTTP call, best effort)
//   GET  /health       {"status":"ok"} if Postgres answers
using System.Net.Http.Json;
using Npgsql;

string Env(string key, string def) => Environment.GetEnvironmentVariable(key) ?? def;
var port = Env("PORT", "5000");

// "--healthcheck" mode: call our own /health and exit 0 (healthy) or 1.
// Useful in images that have no shell and no curl.
if (args.Contains("--healthcheck"))
{
    try
    {
        using var probe = new HttpClient { Timeout = TimeSpan.FromSeconds(2) };
        var res = await probe.GetAsync($"http://127.0.0.1:{port}/health");
        return res.IsSuccessStatusCode ? 0 : 1;
    }
    catch { return 1; }
}

// Password: from a secret file if DB_PASSWORD_FILE is set, else from DB_PASSWORD.
var pwFile = Environment.GetEnvironmentVariable("DB_PASSWORD_FILE");
var password = pwFile is not null ? File.ReadAllText(pwFile).Trim() : Env("DB_PASSWORD", "");

var connString = new NpgsqlConnectionStringBuilder
{
    Host = Env("DB_HOST", "localhost"),
    Port = int.Parse(Env("DB_PORT", "5432")),
    Database = Env("DB_NAME", "booknook"),
    Username = Env("DB_USER", "booknook"),
    Password = password,
    MaxPoolSize = 5,
}.ConnectionString;

var builder = WebApplication.CreateBuilder(args);
builder.WebHost.UseUrls($"http://0.0.0.0:{port}");
builder.Services.AddSingleton(NpgsqlDataSource.Create(connString));
builder.Services.AddHttpClient("catalog", c =>
{
    c.BaseAddress = new Uri(Env("CATALOG_URL", "http://localhost:8080"));
    c.Timeout = TimeSpan.FromSeconds(3);
});
builder.Services.AddHttpClient("stats", c =>
{
    c.BaseAddress = new Uri(Env("STATS_URL", "http://localhost:8081"));
    c.Timeout = TimeSpan.FromSeconds(2);
});
var app = builder.Build();

app.MapGet("/", () => new { service = "orders-dotnet", hello = ".NET 8 + Postgres" });

app.MapGet("/health", async (NpgsqlDataSource db) =>
{
    try
    {
        await using var cmd = db.CreateCommand("SELECT 1");
        await cmd.ExecuteScalarAsync();
        return Results.Ok(new { status = "ok", service = "orders-dotnet" });
    }
    catch (Exception e)
    {
        return Results.Json(new { status = "down", db = e.Message }, statusCode: 503);
    }
});

app.MapGet("/api/orders", async (NpgsqlDataSource db) =>
{
    var list = new List<Order>();
    await using var cmd = db.CreateCommand(
        "SELECT id, book_id, customer, quantity, unit_price, created_at FROM orders ORDER BY id DESC");
    await using var r = await cmd.ExecuteReaderAsync();
    while (await r.ReadAsync())
        list.Add(new Order(r.GetInt64(0), r.GetInt64(1), r.GetString(2), r.GetInt32(3),
                           r.GetDecimal(4), r.GetDateTime(5)));
    return list;
});

app.MapPost("/api/orders", async (NewOrder req, NpgsqlDataSource db, IHttpClientFactory http) =>
{
    if (req.Quantity <= 0 || string.IsNullOrWhiteSpace(req.Customer))
        return Results.BadRequest(new { error = "customer and quantity > 0 are required" });

    // 1. Reserve stock in the catalog service (it also tells us the price).
    var catalog = http.CreateClient("catalog");
    HttpResponseMessage res;
    try
    {
        res = await catalog.PostAsJsonAsync($"/api/books/{req.BookId}/reserve", new { quantity = req.Quantity });
    }
    catch (Exception e)
    {
        return Results.Json(new { error = $"catalog service unreachable: {e.Message}" }, statusCode: 502);
    }
    if (!res.IsSuccessStatusCode)
        return Results.Json(new { error = "could not reserve stock", catalogStatus = (int)res.StatusCode },
                            statusCode: 409);
    var book = await res.Content.ReadFromJsonAsync<Book>();

    // 2. Save the order.
    await using var cmd = db.CreateCommand(
        "INSERT INTO orders (book_id, customer, quantity, unit_price) VALUES ($1, $2, $3, $4) " +
        "RETURNING id, created_at");
    cmd.Parameters.AddWithValue(req.BookId);
    cmd.Parameters.AddWithValue(req.Customer.Trim());
    cmd.Parameters.AddWithValue(req.Quantity);
    cmd.Parameters.AddWithValue(book!.Price);
    await using var r = await cmd.ExecuteReaderAsync();
    await r.ReadAsync();
    var order = new Order(r.GetInt64(0), req.BookId, req.Customer.Trim(), req.Quantity, book.Price, r.GetDateTime(1));

    // 3. Count the event. If stats-go is down, the order still succeeds.
    try { await http.CreateClient("stats").PostAsync("/api/events/order_placed", null); } catch { }

    return Results.Created($"/api/orders/{order.Id}", order);
});

app.Run();
return 0;

record NewOrder(long BookId, string Customer, int Quantity);
record Book(long Id, string Title, decimal Price, int Stock);
record Order(long Id, long BookId, string Customer, int Quantity, decimal UnitPrice, DateTime CreatedAt);
