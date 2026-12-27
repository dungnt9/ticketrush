namespace BookingApi.Models;

public sealed record Seat(
    int Id,
    string Label,
    string Status);

public static class SeatStatus
{
    public const string Available = "AVAILABLE";
    public const string Reserved = "RESERVED";
}
