using BookingApi.Models;
using Npgsql;

namespace BookingApi.Data;

public sealed class EventRepository(NpgsqlDataSource dataSource) : IEventRepository
{
    private const string SelectEventsWithAvailability = """
        SELECT e.id,
               e.name,
               e.starts_at,
               COUNT(s.id) FILTER (WHERE s.status = 'AVAILABLE') AS available
        FROM events e
        LEFT JOIN seats s ON s.event_id = e.id
        GROUP BY e.id
        ORDER BY e.starts_at
        """;

    public async Task<IReadOnlyList<EventSummary>> GetAllAsync(CancellationToken cancellationToken)
    {
        await using var command = dataSource.CreateCommand(SelectEventsWithAvailability);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);

        var events = new List<EventSummary>();
        while (await reader.ReadAsync(cancellationToken))
        {
            events.Add(new EventSummary(
                Id: reader.GetInt32(0),
                Name: reader.GetString(1),
                StartsAt: reader.GetDateTime(2),
                Available: reader.GetInt64(3)));
        }

        return events;
    }
}
