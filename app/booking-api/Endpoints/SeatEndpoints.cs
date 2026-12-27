using BookingApi.Data;
using BookingApi.Models;
using BookingApi.Observability;

namespace BookingApi.Endpoints;

public static class SeatEndpoints
{
    public static IEndpointRouteBuilder MapSeatEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/api/seats/{seatId:int}/reserve", ReserveSeat);
        return app;
    }

    private static async Task<IResult> ReserveSeat(
        int seatId,
        ReserveSeatRequest request,
        ISeatRepository seats,
        BookingMetrics metrics,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(request.Customer))
        {
            return Results.BadRequest(new { error = "customer is required" });
        }

        var reserved = await seats.TryReserveAsync(seatId, request.Customer, cancellationToken);
        if (!reserved)
        {
            metrics.RecordConflict();
            return Results.Conflict(new { seatId, error = "seat not available" });
        }

        metrics.RecordSuccess();
        return Results.Ok(new { seatId, status = SeatStatus.Reserved, customer = request.Customer });
    }
}
