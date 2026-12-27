using System.Net;

namespace BookingApi.Tests;

/// <summary>
/// Liveness must not depend on the database (a DB outage must not restart every pod),
/// readiness must (pods without a database leave the Service). See docs/learn/M2.
/// </summary>
public sealed class HealthEndpointsTests : IClassFixture<BookingApiFactory>
{
    private readonly HttpClient _client;

    public HealthEndpointsTests(BookingApiFactory factory) => _client = factory.CreateClient();

    [Fact]
    public async Task Liveness_is_healthy_without_database()
    {
        var response = await _client.GetAsync("/healthz", TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Readiness_fails_without_database()
    {
        var response = await _client.GetAsync("/readyz", TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }

    [Fact]
    public async Task Metrics_endpoint_is_exposed()
    {
        var body = await _client.GetStringAsync("/metrics", TestContext.Current.CancellationToken);

        Assert.Contains("http_requests_received_total", body);
    }
}
