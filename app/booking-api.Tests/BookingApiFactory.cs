using BookingApi.Data;
using BookingApi.Tests.Fakes;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;

namespace BookingApi.Tests;

/// <summary>
/// Runs the real Program (routing, validation, health checks, metrics) in memory,
/// with the seat repository swapped for a fake and a database that is never reachable.
/// </summary>
public sealed class BookingApiFactory : WebApplicationFactory<Program>
{
    // Port 1 on localhost: nothing listens there, so database calls fail fast.
    private const string UnreachableDatabase =
        "Host=127.0.0.1;Port=1;Database=none;Username=none;Password=none;Timeout=2";

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseSetting("DB_CONNECTION", UnreachableDatabase);
        builder.ConfigureServices(services =>
        {
            services.RemoveAll<ISeatRepository>();
            services.AddSingleton<ISeatRepository, FakeSeatRepository>();
        });
    }
}
