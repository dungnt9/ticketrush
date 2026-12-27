using BookingApi.Models;
using Npgsql;

namespace BookingApi.Data;

public sealed class SeatRepository(NpgsqlDataSource dataSource) : ISeatRepository
{
    private const string SelectSeatsByEvent = """
        SELECT id, label, status
        FROM seats
        WHERE event_id = $1
        ORDER BY id
        """;

    // A seat must be sold only once, even under thousands of concurrent requests.
    // A single conditional UPDATE is atomic in PostgreSQL (row-level lock): only one
    // transaction can flip AVAILABLE -> RESERVED; every other one updates 0 rows.
    // "SELECT then UPDATE" would have a race condition between the two statements.
    private const string ReserveIfAvailable = """
        UPDATE seats
        SET status = 'RESERVED',
            customer = $1,
            reserved_at = now()
        WHERE id = $2
          AND status = 'AVAILABLE'
        """;

    public async Task<IReadOnlyList<Seat>> GetByEventAsync(int eventId, CancellationToken cancellationToken)
    {
        await using var command = dataSource.CreateCommand(SelectSeatsByEvent);
        command.Parameters.AddWithValue(eventId);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);

        var seats = new List<Seat>();
        while (await reader.ReadAsync(cancellationToken))
        {
            seats.Add(new Seat(
                Id: reader.GetInt32(0),
                Label: reader.GetString(1),
                Status: reader.GetString(2)));
        }

        return seats;
    }

    public async Task<bool> TryReserveAsync(int seatId, string customer, CancellationToken cancellationToken)
    {
        await using var command = dataSource.CreateCommand(ReserveIfAvailable);
        command.Parameters.AddWithValue(customer);
        command.Parameters.AddWithValue(seatId);

        var affectedRows = await command.ExecuteNonQueryAsync(cancellationToken);
        return affectedRows == 1;
    }
}
