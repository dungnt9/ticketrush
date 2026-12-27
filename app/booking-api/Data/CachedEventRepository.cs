using BookingApi.Models;
using Microsoft.Extensions.Caching.Memory;

namespace BookingApi.Data;

/// <summary>
/// Decorator that caches the event list for a few seconds.
///
/// During a flash sale every visitor loads /api/events, and each call runs an aggregate
/// query (COUNT of available seats). Load test M4 showed this endpoint dominating database
/// load. Showing an "available seats" number that is up to a couple of seconds old is fine
/// for a listing page; correctness is still guaranteed at reservation time, where the
/// atomic UPDATE in SeatRepository is never cached.
/// </summary>
public sealed class CachedEventRepository(
    EventRepository inner,
    IMemoryCache cache,
    IConfiguration configuration) : IEventRepository
{
    private const string CacheKey = "events:all";

    private readonly TimeSpan _ttl = TimeSpan.FromSeconds(
        configuration.GetValue("EVENTS_CACHE_SECONDS", 2));

    public async Task<IReadOnlyList<EventSummary>> GetAllAsync(CancellationToken cancellationToken)
    {
        if (_ttl <= TimeSpan.Zero)
        {
            return await inner.GetAllAsync(cancellationToken);
        }

        var events = await cache.GetOrCreateAsync(CacheKey, entry =>
        {
            entry.AbsoluteExpirationRelativeToNow = _ttl;
            return inner.GetAllAsync(cancellationToken);
        });

        return events ?? [];
    }
}
