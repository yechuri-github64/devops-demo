# orders-dotnet (.NET 8 minimal API) - PRODUCTION image.
# Stage 1: full SDK (~800 MB) builds. Stage 2: "chiseled" ASP.NET runtime - Ubuntu with
# everything removed except what .NET needs: no shell, no package manager, non-root.

# ---------- Stage 1: build ----------
FROM mcr.microsoft.com/dotnet/sdk:8.0@sha256:1b955f179b02df4f0eb5fadedaa898cbe44d620a64aab52eec72c8e91d1355b5 AS build
WORKDIR /src
# Restore NuGet packages using only the project file -> cached until it changes.
COPY OrdersApi.csproj .
RUN dotnet restore
COPY . .
# publish = compile + collect everything needed to run into /out
# UseAppHost=false: skip the native launcher; we start it with "dotnet OrdersApi.dll"
RUN dotnet publish -c Release -o /out --no-restore /p:UseAppHost=false

# ---------- Stage 2: runtime ----------
FROM mcr.microsoft.com/dotnet/aspnet:8.0-noble-chiseled@sha256:d71357e76fc64ab5bd62a9d98ba335f746402e08004acad6561fd337ff83c0a4
WORKDIR /app
COPY --from=build /out .
ENV PORT=5000
# 1654 = the "app" user that Microsoft's images create (also in $APP_UID).
USER 1654
EXPOSE 5000
# The app has a built-in "--healthcheck" mode (see Program.cs) because there is no curl.
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD ["dotnet", "/app/OrdersApi.dll", "--healthcheck"]
ENTRYPOINT ["dotnet", "OrdersApi.dll"]
