using BookingApi.Models;

namespace BookingApi.Data;

public interface IEventRepository
{
    Task<IReadOnlyList<EventSummary>> GetAllAsync(CancellationToken cancellationToken);
}
