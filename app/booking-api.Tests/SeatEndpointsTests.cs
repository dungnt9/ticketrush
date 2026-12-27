using System.Net;
using System.Net.Http.Json;

namespace BookingApi.Tests;

public sealed class SeatEndpointsTests : IDisposable
{
    private readonly BookingApiFactory _factory = new();
    private readonly HttpClient _client;

    public SeatEndpointsTests() => _client = _factory.CreateClient();

    public void Dispose() => _factory.Dispose();

    [Fact]
    public async Task Reserve_free_seat_returns_200()
    {
        var response = await _client.PostAsJsonAsync("/api/seats/1/reserve", new { customer = "alice" },
            TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Reserve_taken_seat_returns_409()
    {
        await _client.PostAsJsonAsync("/api/seats/1/reserve", new { customer = "alice" },
            TestContext.Current.CancellationToken);

        var second = await _client.PostAsJsonAsync("/api/seats/1/reserve", new { customer = "bob" },
            TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public async Task Reserve_without_customer_returns_400(string customer)
    {
        var response = await _client.PostAsJsonAsync("/api/seats/1/reserve", new { customer },
            TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Fact]
    public async Task Concurrent_requests_for_one_seat_have_exactly_one_winner()
    {
        var requests = Enumerable.Range(0, 50).Select(i =>
            _client.PostAsJsonAsync("/api/seats/7/reserve", new { customer = $"buyer{i}" },
                TestContext.Current.CancellationToken));

        var responses = await Task.WhenAll(requests);

        Assert.Equal(1, responses.Count(r => r.StatusCode == HttpStatusCode.OK));
        Assert.Equal(49, responses.Count(r => r.StatusCode == HttpStatusCode.Conflict));
    }
}
