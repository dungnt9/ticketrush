using System.Collections.Concurrent;
using BookingApi.Data;
using BookingApi.Models;

namespace BookingApi.Tests.Fakes;

/// <summary>
/// In-memory stand-in for SeatRepository. Same contract: a seat can be reserved once.
/// The real atomic SQL UPDATE is covered by scripts/smoke-test.sh against PostgreSQL.
/// </summary>
public sealed class FakeSeatRepository : ISeatRepository
{
    private readonly ConcurrentDictionary<int, string> _reserved = new();

    public Task<IReadOnlyList<Seat>> GetByEventAsync(int eventId, CancellationToken cancellationToken)
    {
        IReadOnlyList<Seat> seats =
        [
            new Seat(1, "A1", _reserved.ContainsKey(1) ? SeatStatus.Reserved : SeatStatus.Available),
        ];
        return Task.FromResult(seats);
    }

    public Task<bool> TryReserveAsync(int seatId, string customer, CancellationToken cancellationToken)
        => Task.FromResult(_reserved.TryAdd(seatId, customer));
}
