using Prometheus;

namespace BookingApi.Observability;

/// <summary>
/// Business metrics exposed on /metrics. HTTP metrics (rate, latency, status codes)
/// are collected separately by UseHttpMetrics().
/// </summary>
public sealed class BookingMetrics
{
    private static readonly Counter Reservations = Metrics.CreateCounter(
        "ticketrush_reservations_total",
        "Seat reservation attempts, by result.",
        labelNames: ["result"]);

    public void RecordSuccess() => Reservations.WithLabels("success").Inc();

    public void RecordConflict() => Reservations.WithLabels("conflict").Inc();
}
