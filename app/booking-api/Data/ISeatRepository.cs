using BookingApi.Models;

namespace BookingApi.Data;

public interface ISeatRepository
{
    Task<IReadOnlyList<Seat>> GetByEventAsync(int eventId, CancellationToken cancellationToken);

    /// <summary>
    /// Atomically reserves a seat. Returns false if the seat does not exist or is already taken.
    /// </summary>
    Task<bool> TryReserveAsync(int seatId, string customer, CancellationToken cancellationToken);
}
