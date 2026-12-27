using BookingApi.Data;
using BookingApi.Endpoints;
using BookingApi.Health;
using BookingApi.Observability;
using Npgsql;
using Prometheus;

var builder = WebApplication.CreateBuilder(args);

// Configuration comes only from environment variables (12-factor), so the same image
// runs unchanged in docker-compose, Kubernetes (ConfigMap/Secret) and EKS.
var connectionString = builder.Configuration["DB_CONNECTION"]
    ?? throw new InvalidOperationException("Environment variable DB_CONNECTION is required.");

builder.Services.AddSingleton(_ => NpgsqlDataSource.Create(connectionString));
builder.Services.AddMemoryCache();
builder.Services.AddScoped<EventRepository>();
builder.Services.AddScoped<IEventRepository, CachedEventRepository>();
builder.Services.AddScoped<ISeatRepository, SeatRepository>();
builder.Services.AddSingleton<BookingMetrics>();

builder.Services
    .AddHealthChecks()
    .AddCheck<DatabaseHealthCheck>("database", tags: [HealthTags.Readiness]);

var app = builder.Build();

app.UseHttpMetrics();

app.MapHealthEndpoints();
app.MapEventEndpoints();
app.MapSeatEndpoints();
app.MapMetrics();

app.Run();

// Lets the test project start the real app with WebApplicationFactory<Program>.
public partial class Program;
