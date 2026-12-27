using BookingApi.Health;
using Microsoft.AspNetCore.Diagnostics.HealthChecks;

namespace BookingApi.Endpoints;

public static class HealthEndpoints
{
    public static IEndpointRouteBuilder MapHealthEndpoints(this IEndpointRouteBuilder app)
    {
        // Liveness: is the process alive? Runs NO dependency checks on purpose —
        // if the database is down, restarting the API would not help (Kubernetes livenessProbe).
        app.MapHealthChecks("/healthz", new HealthCheckOptions
        {
            Predicate = _ => false
        });

        // Readiness: can this instance serve traffic right now? Checks the database
        // (Kubernetes readinessProbe removes the pod from the Service while this fails).
        app.MapHealthChecks("/readyz", new HealthCheckOptions
        {
            Predicate = check => check.Tags.Contains(HealthTags.Readiness)
        });

        return app;
    }
}
