namespace BookingApi.Models;

public sealed record EventSummary(
    int Id,
    string Name,
    DateTime StartsAt,
    long Available);
