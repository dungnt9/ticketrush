using BookingApi.Data;

namespace BookingApi.Endpoints;

public static class EventEndpoints
{
    public static IEndpointRouteBuilder MapEventEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/events");

        group.MapGet("/", GetEvents);
        group.MapGet("/{eventId:int}/seats", GetSeats);

        return app;
    }

    private static async Task<IResult> GetEvents(
        IEventRepository events,
        CancellationToken cancellationToken)
    {
        var result = await events.GetAllAsync(cancellationToken);
        return Results.Ok(result);
    }

    private static async Task<IResult> GetSeats(
        int eventId,
        ISeatRepository seats,
        CancellationToken cancellationToken)
    {
        var result = await seats.GetByEventAsync(eventId, cancellationToken);
        return Results.Ok(result);
    }
}
