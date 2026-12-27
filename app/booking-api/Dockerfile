# ---- Stage 1: build (SDK image ~800MB, never shipped) ----
FROM mcr.microsoft.com/dotnet/sdk:10.0-alpine AS build
WORKDIR /src
# Copy csproj first => `dotnet restore` layer is cached until dependencies change
COPY BookingApi.csproj .
RUN dotnet restore
COPY . .
RUN dotnet publish -c Release -o /out --no-restore

# ---- Stage 2: runtime (aspnet alpine ~110MB) ----
FROM mcr.microsoft.com/dotnet/aspnet:10.0-alpine AS runtime
# Base images lag behind Alpine security fixes; pull them in at build time (Trivy, M7).
RUN apk upgrade --no-cache
WORKDIR /app
COPY --from=build /out .
ENV ASPNETCORE_URLS=http://+:8080 \
    DOTNET_RUNNING_IN_CONTAINER=true
EXPOSE 8080
# Built-in non-root user of the official .NET images. Numeric UID (not "app") so that
# Kubernetes runAsNonRoot can verify it is not root.
USER 1654
ENTRYPOINT ["dotnet", "BookingApi.dll"]
